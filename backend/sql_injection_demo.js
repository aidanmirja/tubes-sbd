const mysql = require('mysql2/promise');

async function main() {
  const db = await mysql.createConnection({
    host: 'localhost',
    user: 'root',
    database: 'sql_injection_lab'
  });

  try {
    console.log('=== UJI QUERY MYSQL ===');

    // Uji query dengan prepared statement
    const username = 'admin';
    const password = 'admin123';

    const [rows] = await db.execute(
      'SELECT id, username FROM users WHERE username = ? AND password = ?',
      [username, password]
    );

    console.log('\n[PREPARED STATEMENT]');
    console.log('Jumlah hasil:', rows.length);
    console.log('Data:', rows);

    // Uji input yang menyerupai pola SQL Injection
    const testInput = "' OR '1'='1";

    const [safeRows] = await db.execute(
      'SELECT id, username FROM users WHERE username = ?',
      [testInput]
    );

    console.log('\n[UJI INPUT TIDAK VALID]');
    console.log('Jumlah hasil:', safeRows.length);
    console.log('Input diperlakukan sebagai nilai, bukan perintah SQL.');
  } finally {
    await db.end();
  }
}

main().catch(error => {
  console.error('Pengujian gagal:', error.message);
  process.exitCode = 1;
});