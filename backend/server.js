require('dotenv').config();
const path = require('path');
const crypto = require('crypto');
const express = require('express');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const pool = require('./db');

// ---------- konfigurasi wajib ----------
const JWT_SECRET = process.env.JWT_SECRET;
const KEY = Buffer.from(process.env.ENC_KEY || '', 'hex');
if (!JWT_SECRET) { console.error('JWT_SECRET belum diisi di .env'); process.exit(1); }
if (KEY.length !== 32) { console.error('ENC_KEY harus 64 karakter hex (32 byte). Lihat .env.example'); process.exit(1); }

// ---------- util ----------
class HttpError extends Error {
  constructor(status, message) { super(message); this.status = status; }
}
const wrap = (fn) => (req, res, next) => fn(req, res, next).catch(next);
const newId = () => crypto.randomUUID().replace(/-/g, ''); // 32 karakter, sesuai char(32)

function encrypt(text) { // AES-256-GCM -> iv(12) + tag(16) + ciphertext
  const iv = crypto.randomBytes(12);
  const c = crypto.createCipheriv('aes-256-gcm', KEY, iv);
  const ct = Buffer.concat([c.update(text, 'utf8'), c.final()]);
  return Buffer.concat([iv, c.getAuthTag(), ct]);
}
function decrypt(buf) {
  const d = crypto.createDecipheriv('aes-256-gcm', KEY, buf.subarray(0, 12));
  d.setAuthTag(buf.subarray(12, 28));
  return Buffer.concat([d.update(buf.subarray(28)), d.final()]).toString('utf8');
}

function pageParams(q) {
  const page = Math.max(1, parseInt(q.page, 10) || 1);
  const limit = Math.min(50, Math.max(1, parseInt(q.limit, 10) || 20));
  return { page, limit, offset: (page - 1) * limit };
}
const likePrefix = (s) => String(s).replace(/[\\%_]/g, '\\$&') + '%';
// Jumlah baris total, hanya dihitung bila klien minta (?count=1), mis. untuk tombol "Terakhir".
async function countIf(req, table, where, params) {
  if (!req.query.count) return {};
  const [[c]] = await pool.execute(`SELECT COUNT(*) AS n FROM ${table} ${where}`, params);
  return { total: Number(c.n) };
}
const isId = (s) => typeof s === 'string' && /^[0-9a-f]{32}$/i.test(s);

async function audit(conn, table, action, pk, oldV, newV, user) {
  await conn.execute(
    'INSERT INTO audit_log (table_name, action, record_pk, old_value, new_value, changed_by) VALUES (?,?,?,?,?,?)',
    [table, action, String(pk), oldV ? JSON.stringify(oldV) : null, newV ? JSON.stringify(newV) : null, user]
  );
}

// ---------- autentikasi & role ----------
function auth(req, res, next) {
  const h = req.headers.authorization || '';
  try {
    req.user = jwt.verify(h.startsWith('Bearer ') ? h.slice(7) : '', JWT_SECRET);
    next();
  } catch { res.status(401).json({ error: 'Belum login atau token tidak valid' }); }
}
const allow = (...roles) => (req, res, next) =>
  roles.includes(req.user.role) ? next() : res.status(403).json({ error: 'Akses ditolak untuk role ' + req.user.role });

const app = express();
app.use(express.json({ limit: '100kb' }));
app.use(express.static(path.join(__dirname, '..', 'frontend')));

app.get('/api/health', wrap(async (req, res) => {
  await pool.query('SELECT 1');
  res.json({ ok: true });
}));

app.post('/api/login', wrap(async (req, res) => {
  const { username, password } = req.body || {};
  if (typeof username !== 'string' || typeof password !== 'string') throw new HttpError(400, 'username dan password wajib');
  const [rows] = await pool.execute('SELECT user_id, username, password_hash, role FROM users WHERE username = ?', [username]);
  const u = rows[0];
  const ok = await bcrypt.compare(password, u ? u.password_hash : '$2a$10$invalidinvalidinvalidinvalidinvalidinvalidinvalidinvali');
  if (!u || !ok) throw new HttpError(401, 'Username atau password salah');
  const token = jwt.sign({ sub: u.user_id, username: u.username, role: u.role }, JWT_SECRET, { expiresIn: '8h' });
  res.json({ token, username: u.username, role: u.role });
}));

// ---------- customers (CRUD) ----------
app.get('/api/customers', auth, wrap(async (req, res) => {
  const { limit, offset } = pageParams(req.query);
  const w = [], p = [];
  if (req.query.q) { w.push('customer_city LIKE ?'); p.push(likePrefix(req.query.q)); }
  if (req.query.state) { w.push('customer_state = ?'); p.push(String(req.query.state).toUpperCase()); }
  const where = w.length ? 'WHERE ' + w.join(' AND ') : '';
  const [rows] = await pool.execute(
    `SELECT customer_id, customer_unique_id, customer_zip_code_prefix, customer_city, customer_state
     FROM customers ${where} ORDER BY customer_city, customer_id LIMIT ${limit + 1} OFFSET ${offset}`,
    p);
  res.json({ rows: rows.slice(0, limit), hasNext: rows.length > limit, ...(await countIf(req, 'customers', where, p)) });
}));

app.get('/api/customers/:id', auth, wrap(async (req, res) => {
  if (!isId(req.params.id)) throw new HttpError(400, 'customer_id tidak valid');

  const [rows] = await pool.execute('SELECT * FROM customers WHERE customer_id = ?', [req.params.id]);
  if (!rows.length) throw new HttpError(404, 'Customer tidak ditemukan');
  const c = rows[0];
  const phone = c.customer_phone_enc && req.user.role === 'admin' ? decrypt(c.customer_phone_enc) : null;
  delete c.customer_phone_enc;
  res.json({ ...c, customer_phone: phone });
}));

function customerInput(b, partial) {
  const o = {};
  if (b.customer_city !== undefined || !partial) {
    if (typeof b.customer_city !== 'string' || !b.customer_city.trim() || b.customer_city.length > 100) throw new HttpError(400, 'customer_city wajib (maks 100 karakter)');
    o.customer_city = b.customer_city.trim();
  }
  if (b.customer_state !== undefined || !partial) {
    if (typeof b.customer_state !== 'string' || !/^[A-Za-z]{2}$/.test(b.customer_state)) throw new HttpError(400, 'customer_state harus 2 huruf');
    o.customer_state = b.customer_state.toUpperCase();
  }
  if (b.customer_zip_code_prefix !== undefined && b.customer_zip_code_prefix !== '') {
    const z = Number(b.customer_zip_code_prefix);
    if (!Number.isInteger(z) || z < 0 || z > 99999) throw new HttpError(400, 'zip prefix harus angka 0-99999');
    o.customer_zip_code_prefix = z;
  }
  if (b.customer_phone) {
    if (!/^[0-9+\-\s]{6,20}$/.test(b.customer_phone)) throw new HttpError(400, 'Format telepon tidak valid');
    o.customer_phone_enc = encrypt(b.customer_phone);
  }
  return o;
}

app.post('/api/customers', auth, allow('admin', 'operator'), wrap(async (req, res) => {
  const o = customerInput(req.body || {}, false);
  const id = newId();
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    await conn.execute(
      'INSERT INTO customers (customer_id, customer_unique_id, customer_zip_code_prefix, customer_city, customer_state, customer_phone_enc) VALUES (?,?,?,?,?,?)',
      [id, newId(), o.customer_zip_code_prefix ?? null, o.customer_city, o.customer_state, o.customer_phone_enc ?? null]);
    await audit(conn, 'customers', 'INSERT', id, null, { customer_city: o.customer_city, customer_state: o.customer_state }, req.user.username);
    await conn.commit();
  } catch (e) { await conn.rollback(); throw e; } finally { conn.release(); }
  res.status(201).json({ customer_id: id });
}));

app.put('/api/customers/:id', auth, allow('admin', 'operator'), wrap(async (req, res) => {
  const o = customerInput(req.body || {}, true);
  const keys = Object.keys(o);
  if (!keys.length) throw new HttpError(400, 'Tidak ada data yang diubah');
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const [old] = await conn.execute('SELECT customer_city, customer_state, customer_zip_code_prefix FROM customers WHERE customer_id = ? FOR UPDATE', [req.params.id]);
    if (!old.length) throw new HttpError(404, 'Customer tidak ditemukan');
    await conn.execute(`UPDATE customers SET ${keys.map((k) => k + ' = ?').join(', ')} WHERE customer_id = ?`, [...keys.map((k) => o[k]), req.params.id]);
    const { customer_phone_enc, ...shown } = o;
    await audit(conn, 'customers', 'UPDATE', req.params.id, old[0], shown, req.user.username);
    await conn.commit();
  } catch (e) { await conn.rollback(); throw e; } finally { conn.release(); }
  res.json({ ok: true });
}));

app.delete('/api/customers/:id', auth, allow('admin'), wrap(async (req, res) => {
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const [old] = await conn.execute('SELECT customer_city, customer_state FROM customers WHERE customer_id = ? FOR UPDATE', [req.params.id]);
    if (!old.length) throw new HttpError(404, 'Customer tidak ditemukan');
    await conn.execute('DELETE FROM customers WHERE customer_id = ?', [req.params.id]);
    await audit(conn, 'customers', 'DELETE', req.params.id, old[0], null, req.user.username);
    await conn.commit();
  } catch (e) { await conn.rollback(); throw e; } finally { conn.release(); }
  res.json({ ok: true });
}));

// ---------- products (CRUD) ----------
app.get('/api/products', auth, wrap(async (req, res) => {
  const { limit, offset } = pageParams(req.query);
  const w = [], p = [];
  if (req.query.q) { w.push('product_category_name LIKE ?'); p.push(likePrefix(req.query.q)); }
  const where = w.length ? 'WHERE ' + w.join(' AND ') : '';
  const [rows] = await pool.execute(
    `SELECT product_id, product_category_name, product_weight_g, stock_qty FROM products
     ${where} ORDER BY product_category_name, product_id LIMIT ${limit + 1} OFFSET ${offset}`,
    p);
  res.json({ rows: rows.slice(0, limit), hasNext: rows.length > limit, ...(await countIf(req, 'products', where, p)) });
}));

function productInput(b, partial) {
  const o = {};
  if (b.product_category_name !== undefined && b.product_category_name !== '') {
    if (typeof b.product_category_name !== 'string' || b.product_category_name.length > 100) throw new HttpError(400, 'Kategori tidak valid');
    o.product_category_name = b.product_category_name;
  }
  if (b.product_weight_g !== undefined && b.product_weight_g !== '') {
    const w = Number(b.product_weight_g);
    if (!Number.isInteger(w) || w < 0) throw new HttpError(400, 'Berat harus bilangan bulat >= 0');
    o.product_weight_g = w;
  }
  if (b.stock_qty !== undefined || !partial) {
    const s = Number(b.stock_qty);
    if (!Number.isInteger(s) || s < 0 || s > 1000000) throw new HttpError(400, 'stock_qty harus bilangan bulat >= 0');
    o.stock_qty = s;
  }
  return o;
}

app.post('/api/products', auth, allow('admin', 'operator'), wrap(async (req, res) => {
  const o = productInput(req.body || {}, false);
  const id = newId();
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    await conn.execute('INSERT INTO products (product_id, product_category_name, product_weight_g, stock_qty) VALUES (?,?,?,?)',
      [id, o.product_category_name ?? null, o.product_weight_g ?? null, o.stock_qty]);
    await audit(conn, 'products', 'INSERT', id, null, o, req.user.username);
    await conn.commit();
  } catch (e) { await conn.rollback(); throw e; } finally { conn.release(); }
  res.status(201).json({ product_id: id });
}));

app.put('/api/products/:id', auth, allow('admin', 'operator'), wrap(async (req, res) => {
  const o = productInput(req.body || {}, true);
  const keys = Object.keys(o);
  if (!keys.length) throw new HttpError(400, 'Tidak ada data yang diubah');
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const [old] = await conn.execute('SELECT product_category_name, product_weight_g, stock_qty FROM products WHERE product_id = ? FOR UPDATE', [req.params.id]);
    if (!old.length) throw new HttpError(404, 'Produk tidak ditemukan');
    await conn.execute(`UPDATE products SET ${keys.map((k) => k + ' = ?').join(', ')} WHERE product_id = ?`, [...keys.map((k) => o[k]), req.params.id]);
    await audit(conn, 'products', 'UPDATE', req.params.id, old[0], o, req.user.username);
    await conn.commit();
  } catch (e) { await conn.rollback(); throw e; } finally { conn.release(); }
  res.json({ ok: true });
}));

app.delete('/api/products/:id', auth, allow('admin'), wrap(async (req, res) => {
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const [old] = await conn.execute('SELECT product_category_name, stock_qty FROM products WHERE product_id = ? FOR UPDATE', [req.params.id]);
    if (!old.length) throw new HttpError(404, 'Produk tidak ditemukan');
    await conn.execute('DELETE FROM products WHERE product_id = ?', [req.params.id]);
    await audit(conn, 'products', 'DELETE', req.params.id, old[0], null, req.user.username);
    await conn.commit();
  } catch (e) { await conn.rollback(); throw e; } finally { conn.release(); }
  res.json({ ok: true });
}));

// ---------- orders: pencarian + paginasi pada tabel besar ----------
// COUNT(*) total TIDAK dihitung di setiap halaman (mahal di 1 juta baris); cukup ambil limit+1 untuk tahu ada halaman berikutnya.
// Total hanya dihitung bila klien mengirim ?count=1 (dipakai tombol "Terakhir").
// Subquery hanya membaca indeks (order_purchase_timestamp + PK) lalu JOIN ke baris penuh, supaya OFFSET besar tidak membaca 1 juta baris utuh.
app.get('/api/orders', auth, wrap(async (req, res) => {
  const { limit, offset } = pageParams(req.query);
  const w = [], p = [];
  if (req.query.status) { w.push('order_status = ?'); p.push(String(req.query.status)); }
  if (req.query.customer_id) { w.push('customer_id = ?'); p.push(String(req.query.customer_id)); }
  if (req.query.q) { w.push('order_id LIKE ?'); p.push(likePrefix(req.query.q)); }
  if (req.query.from) { w.push('order_purchase_timestamp >= ?'); p.push(String(req.query.from) + ' 00:00:00'); }
  if (req.query.to) { w.push('order_purchase_timestamp <= ?'); p.push(String(req.query.to) + ' 23:59:59'); }
  const where = w.length ? 'WHERE ' + w.join(' AND ') : '';
  const [rows] = await pool.execute(
    `SELECT o.order_id, o.customer_id, o.order_status, o.order_purchase_timestamp
     FROM (SELECT order_id FROM orders ${where}
           ORDER BY order_purchase_timestamp DESC, order_id LIMIT ${limit + 1} OFFSET ${offset}) t
     JOIN orders o ON o.order_id = t.order_id
     ORDER BY o.order_purchase_timestamp DESC, o.order_id`,
    p);
  res.json({ rows: rows.slice(0, limit), hasNext: rows.length > limit, ...(await countIf(req, 'orders', where, p)) });
}));

app.get('/api/orders/:id', auth, wrap(async (req, res) => {
  const [o] = await pool.execute('SELECT * FROM orders WHERE order_id = ?', [req.params.id]);
  if (!o.length) throw new HttpError(404, 'Order tidak ditemukan');
  const [items] = await pool.execute('SELECT order_item_id, product_id, seller_id, price, freight_value FROM order_items WHERE order_id = ?', [req.params.id]);
  const [pays] = await pool.execute('SELECT payment_sequential, payment_type, payment_installments, payment_value FROM order_payments WHERE order_id = ?', [req.params.id]);
  res.json({ order: o[0], items, payments: pays });
}));

// ---------- transaksi checkout (mengubah 5 tabel dalam satu transaksi) ----------
// orders, order_items, order_payments (INSERT), products (UPDATE stok), audit_log (INSERT)
const PAY_TYPES = ['credit_card', 'boleto', 'voucher', 'debit_card'];
const FREIGHT = 10;

async function doCheckout(body, user) {
  const { customer_id, items, payment_type = 'credit_card', installments = 1 } = body || {};
  if (!isId(customer_id)) throw new HttpError(400, 'customer_id tidak valid');
  if (!Array.isArray(items) || items.length < 1 || items.length > 20) throw new HttpError(400, 'items harus 1-20 baris');
  if (!PAY_TYPES.includes(payment_type)) throw new HttpError(400, 'payment_type tidak valid');
  const inst = Number(installments);
  if (!Number.isInteger(inst) || inst < 1 || inst > 24) throw new HttpError(400, 'installments 1-24');
  const lines = items.map((it) => {
    const qty = Number(it && it.qty);
    if (!it || !isId(it.product_id) || !Number.isInteger(qty) || qty < 1 || qty > 100) throw new HttpError(400, 'Setiap item butuh product_id valid dan qty 1-100');
    return { product_id: it.product_id, qty };
  }).sort((a, b) => (a.product_id < b.product_id ? -1 : 1)); // urutan tetap -> mengurangi deadlock

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const [c] = await conn.execute('SELECT customer_id FROM customers WHERE customer_id = ?', [customer_id]);
    if (!c.length) throw new HttpError(404, 'Customer tidak ditemukan');
    const orderId = newId();
    await conn.execute('INSERT INTO orders (order_id, customer_id, order_status, order_purchase_timestamp) VALUES (?,?,?,NOW())', [orderId, customer_id, 'processing']);
    let total = 0, n = 0;
    for (const it of lines) {
      // Pengurangan stok atomik: gagal bila stok kurang, sehingga stok tidak pernah negatif.
      const [r] = await conn.execute('UPDATE products SET stock_qty = stock_qty - ? WHERE product_id = ? AND stock_qty >= ?', [it.qty, it.product_id, it.qty]);
      if (r.affectedRows !== 1) throw new HttpError(409, 'Stok tidak cukup atau produk tidak ada: ' + it.product_id);
      // Harga dan penjual diambil dari server, bukan dari klien.
      const [ref] = await conn.execute('SELECT seller_id, price FROM order_items WHERE product_id = ? LIMIT 1', [it.product_id]);
      if (!ref.length) throw new HttpError(422, 'Produk belum punya data penjual/harga: ' + it.product_id);
      for (let k = 0; k < it.qty; k++) {
        n += 1;
        await conn.execute(
          'INSERT INTO order_items (order_id, order_item_id, product_id, seller_id, shipping_limit_date, price, freight_value) VALUES (?,?,?,?,DATE_ADD(NOW(), INTERVAL 7 DAY),?,?)',
          [orderId, n, it.product_id, ref[0].seller_id, ref[0].price, FREIGHT]);
        total += ref[0].price + FREIGHT;
      }
    }
    total = Math.round(total * 100) / 100;
    await conn.execute('INSERT INTO order_payments (order_id, payment_sequential, payment_type, payment_installments, payment_value) VALUES (?,?,?,?,?)', [orderId, 1, payment_type, inst, total]);
    await audit(conn, 'orders', 'INSERT', orderId, null, { customer_id, jumlah_unit: n, total }, user.username);
    await conn.commit();
    return { order_id: orderId, jumlah_unit: n, total };
  } catch (e) { await conn.rollback(); throw e; } finally { conn.release(); }
}

app.post('/api/checkout', auth, allow('admin', 'operator'), wrap(async (req, res) => {
  for (let attempt = 0; ; attempt++) {
    try { return res.status(201).json(await doCheckout(req.body, req.user)); }
    catch (e) { if ((e.errno === 1213 || e.errno === 1205) && attempt < 2) continue; throw e; } // deadlock/lock timeout: coba ulang
  }
}));

// ---------- laporan agregasi ----------
app.get('/api/reports/monthly', auth, wrap(async (req, res) => {
  const year = parseInt(req.query.year, 10) || 2017;
  if (year < 2000 || year > 2100) throw new HttpError(400, 'year tidak valid');
  const [rows] = await pool.execute(
    `SELECT DATE_FORMAT(o.order_purchase_timestamp, '%Y-%m') AS bulan,
            COUNT(DISTINCT o.order_id) AS jumlah_order,
            COALESCE(SUM(p.payment_value), 0) AS pendapatan
     FROM orders o LEFT JOIN order_payments p ON p.order_id = o.order_id
     WHERE o.order_purchase_timestamp >= ? AND o.order_purchase_timestamp < ?
     GROUP BY bulan ORDER BY bulan`,
    [`${year}-01-01`, `${year + 1}-01-01`]);
  res.json({ year, rows });
}));

app.get('/api/reports/top-products', auth, wrap(async (req, res) => {
  const [rows] = await pool.execute(
    `SELECT p.product_id, p.product_category_name, COUNT(*) AS terjual, SUM(i.price) AS pendapatan
     FROM order_items i JOIN products p ON p.product_id = i.product_id
     GROUP BY p.product_id, p.product_category_name ORDER BY pendapatan DESC LIMIT 10`);
  res.json({ rows });
}));

// ---------- penanganan error ----------
app.use('/api', (req, res) => res.status(404).json({ error: 'Endpoint tidak ada' }));
app.use((err, req, res, next) => {
  if (err instanceof HttpError) return res.status(err.status).json({ error: err.message });
  if (err.errno === 1451) return res.status(409).json({ error: 'Data masih dipakai tabel lain, tidak bisa dihapus' });
  if (err.errno === 1452) return res.status(400).json({ error: 'Referensi data tidak valid (foreign key)' });
  if (err.errno === 1062) return res.status(409).json({ error: 'Data duplikat' });
  if (err.type === 'entity.parse.failed') return res.status(400).json({ error: 'JSON tidak valid' });
  console.error(err);
  const body = { error: 'Kesalahan server' };
  if (process.env.DEBUG_ERRORS === '1') body.detail = err.code + ': ' + err.message; // hanya untuk debugging lokal
  res.status(500).json(body);
});

const port = Number(process.env.PORT) || 3000;
app.listen(port, () => console.log(`Server jalan di http://localhost:${port}`));
