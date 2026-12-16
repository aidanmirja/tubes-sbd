// Membuat 3 akun awal (admin, operator, manajer) dengan password bcrypt.
// Jalankan sekali: node seed.js
require('dotenv').config();
const mysql = require('mysql2/promise');
const bcrypt = require('bcryptjs');

(async () => {
  const password = process.env.SEED_PASSWORD || 'Ganti123!';
  const conn = await mysql.createConnection({
    host: process.env.DB_HOST || '127.0.0.1',
    port: Number(process.env.DB_PORT) || 3306,
    user: process.env.SEED_DB_USER || 'root',
    password: process.env.SEED_DB_PASS || '',
    database: process.env.DB_NAME || 'olist_sbd',
  });
  const hash = await bcrypt.hash(password, 10);
  const users = [['admin', 'admin'], ['operator1', 'operator'], ['manajer1', 'manajer']];
  for (const [username, role] of users) {
    await conn.execute(
      'INSERT INTO users (username, password_hash, role) VALUES (?, ?, ?) ' +
      'ON DUPLICATE KEY UPDATE password_hash = VALUES(password_hash), role = VALUES(role)',
      [username, hash, role]
    );
    console.log(`OK  ${username} (${role})`);
  }
  console.log('Password awal semua akun diambil dari SEED_PASSWORD. Segera ganti untuk produksi.');
  await conn.end();
})().catch((e) => { console.error('Gagal seed:', e.message); process.exit(1); });
