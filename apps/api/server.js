const express = require('express');
const { Pool } = require('pg');

const app = express();
app.use(express.json({ limit: '100kb' }));

const port = Number(process.env.PORT || 3000);
const version = process.env.APP_VERSION || 'v1.0.0';

const pool = new Pool({
  host: process.env.PGHOST || 'db',
  port: Number(process.env.PGPORT || 5432),
  user: process.env.PGUSER || 'andes',
  password: process.env.PGPASSWORD || 'andes',
  database: process.env.PGDATABASE || 'andes',
  max: 10,
  idleTimeoutMillis: 30000,
  connectionTimeoutMillis: 5000,
});

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function initDb() {
  for (let attempt = 1; attempt <= 20; attempt += 1) {
    try {
      await pool.query(`
        CREATE TABLE IF NOT EXISTS products (
          id SERIAL PRIMARY KEY,
          name TEXT NOT NULL,
          price NUMERIC(10,2) NOT NULL CHECK (price >= 0),
          created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
        );
      `);
      console.log('Database ready');
      return;
    } catch (err) {
      console.error(`DB init attempt ${attempt} failed: ${err.message}`);
      await sleep(5000);
    }
  }
  throw new Error('Could not initialize database');
}

app.get('/health', (_req, res) => {
  res.status(200).json({ status: 'ok', version });
});

app.get('/api/version', (_req, res) => {
  res.json({ version });
});

app.get('/api/products', async (_req, res) => {
  try {
    const { rows } = await pool.query(
      'SELECT id, name, price, created_at FROM products ORDER BY id DESC'
    );
    res.json(rows);
  } catch (err) {
    console.error(err);
    res.status(500).json({ error: 'database_error' });
  }
});

app.get('/api/products/:id', async (req, res) => {
  try {
    const { rows } = await pool.query(
      'SELECT id, name, price, created_at FROM products WHERE id = $1',
      [req.params.id]
    );
    if (rows.length === 0) {
      return res.status(404).json({ error: 'not_found' });
    }
    return res.json(rows[0]);
  } catch (err) {
    console.error(err);
    return res.status(500).json({ error: 'database_error' });
  }
});

app.post('/api/products', async (req, res) => {
  const { name, price } = req.body || {};

  if (!name || typeof name !== 'string' || name.trim().length === 0) {
    return res.status(400).json({ error: 'name_required' });
  }

  const numericPrice = Number(price);
  if (!Number.isFinite(numericPrice) || numericPrice < 0) {
    return res.status(400).json({ error: 'invalid_price' });
  }

  try {
    const { rows } = await pool.query(
      'INSERT INTO products (name, price) VALUES ($1, $2) RETURNING id, name, price, created_at',
      [name.trim(), numericPrice]
    );
    return res.status(201).json(rows[0]);
  } catch (err) {
    console.error(err);
    return res.status(500).json({ error: 'database_error' });
  }
});

if (process.env.FORCE_CRASH === 'true') {
  console.error('FORCE_CRASH=true: simulando la version rota v1.2.0');
  process.exit(1);
}

initDb()
  .then(() => {
    app.listen(port, '0.0.0.0', () => {
      console.log(`Andes API ${version} listening on ${port}`);
    });
  })
  .catch((err) => {
    console.error(err);
    process.exit(1);
  });

process.on('SIGTERM', async () => {
  console.log('SIGTERM received, closing pool...');
  await pool.end();
  process.exit(0);
});
