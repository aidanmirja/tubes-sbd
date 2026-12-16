const mysql = require('mysql2/promise');

// Pool koneksi. Ukuran pool dicatat sebagai bagian dari lingkungan uji (Tahap 4).
module.exports = mysql.createPool({
  host: process.env.DB_HOST || '127.0.0.1',
  port: Number(process.env.DB_PORT) || 3306,
  user: process.env.DB_USER,
  password: process.env.DB_PASS,
  database: process.env.DB_NAME || 'olist_sbd',
  waitForConnections: true,
  connectionLimit: Number(process.env.POOL_SIZE) || 20,
  queueLimit: 0,
  dateStrings: true,
  decimalNumbers: true,
  allowPublicKeyRetrieval: true,
});
