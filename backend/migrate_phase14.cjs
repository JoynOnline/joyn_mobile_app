// Photo and document attachments for sales and purchases. Only adds tables and columns, and is
// safe to run twice. Run before deploying the matching backend code.
const pg = require('pg');
require('dotenv').config();

const { DB_HOST, DB_PORT, DB_USER, DB_PASSWORD, DB_NAME } = process.env;
if (!DB_HOST || !DB_USER || !DB_NAME) {
  console.error('Set DB_HOST, DB_USER and DB_NAME first.');
  process.exit(1);
}

async function run() {
  const client = new pg.Client({
    host: DB_HOST,
    port: parseInt(DB_PORT || '5432', 10),
    user: DB_USER,
    password: DB_PASSWORD,
    database: DB_NAME,
  });
  await client.connect();
  try {
    await client.query('BEGIN');
    await client.query(`
      CREATE TABLE IF NOT EXISTS sale_attachments (
        sale_order_id UUID NOT NULL REFERENCES sales_orders(id) ON DELETE CASCADE,
        kind VARCHAR(20) NOT NULL CHECK (kind IN ('photo', 'document')),
        business_id UUID NOT NULL REFERENCES business_profile(id) ON DELETE CASCADE,
        file_name VARCHAR(255) NOT NULL,
        mime_type VARCHAR(100) NOT NULL,
        file_size INTEGER NOT NULL,
        original_size INTEGER,
        encoding VARCHAR(10) NOT NULL DEFAULT '',
        file_data BYTEA NOT NULL,
        updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (sale_order_id, kind)
      )`);
    await client.query(`
      CREATE TABLE IF NOT EXISTS purchase_attachments (
        purchase_order_id UUID NOT NULL REFERENCES purchase_orders(id) ON DELETE CASCADE,
        kind VARCHAR(20) NOT NULL CHECK (kind IN ('photo', 'document')),
        business_id UUID NOT NULL REFERENCES business_profile(id) ON DELETE CASCADE,
        file_name VARCHAR(255) NOT NULL,
        mime_type VARCHAR(100) NOT NULL,
        file_size INTEGER NOT NULL,
        original_size INTEGER,
        encoding VARCHAR(10) NOT NULL DEFAULT '',
        file_data BYTEA NOT NULL,
        updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (purchase_order_id, kind)
      )`);
    // For databases where an earlier version of this script already ran.
    for (const table of ['sale_attachments', 'purchase_attachments']) {
      await client.query(`
        ALTER TABLE ${table}
          ADD COLUMN IF NOT EXISTS original_size INTEGER,
          ADD COLUMN IF NOT EXISTS encoding VARCHAR(10) NOT NULL DEFAULT ''`);
    }
    await client.query('COMMIT');
    console.log('Attachment tables are ready.');
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    await client.end();
  }
}

run().catch((error) => {
  console.error('Migration failed:', error.message);
  process.exit(1);
});
