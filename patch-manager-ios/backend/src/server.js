import crypto from 'node:crypto';
import path from 'node:path';
import { isSafeRelativeRoute } from './route.js';
import express from 'express';
import cors from 'cors';
import helmet from 'helmet';
import multer from 'multer';
import pg from 'pg';
import { S3Client, PutObjectCommand, GetObjectCommand, DeleteObjectCommand } from '@aws-sdk/client-s3';
import { getSignedUrl } from '@aws-sdk/s3-request-presigner';
import { z } from 'zod';

const { Pool } = pg;
const app = express();
const port = Number(process.env.PORT || 3000);
const bucket = process.env.S3_BUCKET || 'patch-files';
const pool = new Pool({ connectionString: process.env.DATABASE_URL, ssl: process.env.PGSSLMODE === 'disable' ? false : { rejectUnauthorized: false } });
const s3 = new S3Client({
  region: process.env.S3_REGION || process.env.AWS_REGION || 'iad',
  endpoint: process.env.S3_ENDPOINT,
  forcePathStyle: false,
  credentials: process.env.S3_ACCESS_KEY_ID ? { accessKeyId: process.env.S3_ACCESS_KEY_ID, secretAccessKey: process.env.S3_SECRET_ACCESS_KEY } : undefined
});
const upload = multer({ storage: multer.memoryStorage(), limits: { fileSize: 100 * 1024 * 1024, files: 1 } });
const relativeRouteSchema = z.string().trim().min(1).max(1024)
  .refine(isSafeRelativeRoute, 'route_must_be_a_safe_relative_path');

const metadataSchema = z.object({
  name: z.string().trim().min(1).max(100),
  description: z.string().max(1000).optional().default(''),
  category: z.enum(['Free Fire', 'Free Fire Max']).default('Free Fire'),
  route: relativeRouteSchema
});

const keyValidationAttempts = new Map();
function limitKeyValidation(req, res, next) {
  const now = Date.now();
  const clientIP = req.ip || req.socket.remoteAddress || 'unknown';
  const windowMs = 15 * 60 * 1000;
  const maxAttempts = 20;
  const current = keyValidationAttempts.get(clientIP);
  if (!current || current.resetAt <= now) {
    keyValidationAttempts.set(clientIP, { count: 1, resetAt: now + windowMs });
    return next();
  }
  if (current.count >= maxAttempts) {
    res.set('Retry-After', String(Math.ceil((current.resetAt - now) / 1000)));
    return res.status(429).json({ error: 'too_many_key_attempts' });
  }
  current.count += 1;
  if (keyValidationAttempts.size > 5000) {
    for (const [ip, entry] of keyValidationAttempts) {
      if (entry.resetAt <= now) keyValidationAttempts.delete(ip);
    }
  }
  next();
}

app.disable('x-powered-by');
app.set('trust proxy', 1);
app.use(helmet());
const allowedOrigins = process.env.CORS_ORIGIN?.split(',').map((value) => value.trim()).filter(Boolean);
app.use(cors({ origin: allowedOrigins?.length ? allowedOrigins : true }));
app.use(express.json({ limit: '1mb' }));

function requireAdmin(req, res, next) {
  const expected = process.env.PATCH_ADMIN_TOKEN;
  const supplied = (req.headers.authorization || '').replace(/^Bearer\s+/i, '');
  if (!expected) return res.status(503).json({ error: 'admin_not_configured' });
  const a = Buffer.from(supplied); const b = Buffer.from(expected);
  if (a.length !== b.length || !crypto.timingSafeEqual(a, b)) return res.status(401).json({ error: 'unauthorized' });
  next();
}

function hashAccessKey(value) { return crypto.createHash('sha256').update(value).digest('hex'); }

async function requireAccessKey(req, res, next) {
  try {
    const supplied = String(req.get('X-Access-Key') || '');
    if (!supplied) return res.status(401).json({ error: 'key_required' });
    const { rows } = await pool.query(
      'SELECT id, label, expires_at FROM access_keys WHERE key_hash=$1 AND revoked=FALSE AND expires_at>NOW()',
      [hashAccessKey(supplied)]
    );
    if (!rows[0]) return res.status(403).json({ error: 'invalid_or_expired_key' });
    req.accessKey = rows[0];
    next();
  } catch (e) { next(e); }
}

async function ensureSchema() {
  const fs = await import('node:fs/promises');
  const sql = await fs.readFile(new URL('../sql/schema.sql', import.meta.url), 'utf8');
  await pool.query(sql);
}

app.get('/health', async (_req, res) => {
  try { await pool.query('SELECT 1'); res.json({ ok: true, service: 'patch-api' }); }
  catch { res.status(503).json({ ok: false, service: 'patch-api' }); }
});

app.post('/v1/keys/validate', limitKeyValidation, async (req, res, next) => {
  try {
    const key = String(req.body?.key || '');
    if (!key) return res.status(400).json({ error: 'key_required' });
    const { rows } = await pool.query('SELECT label, expires_at FROM access_keys WHERE key_hash=$1 AND revoked=FALSE AND expires_at>NOW()', [hashAccessKey(key)]);
    if (!rows[0]) return res.status(403).json({ valid: false, error: 'invalid_or_expired_key' });
    res.set('Cache-Control', 'no-store').json({ valid: true, label: rows[0].label, expires_at: rows[0].expires_at });
  } catch (e) { next(e); }
});

app.get('/v1/patches', requireAccessKey, async (req, res, next) => {
  try {
    const { rows } = await pool.query(
      `SELECT id, name, description, category, route, original_filename, content_type, size_bytes::integer AS size_bytes, sha256, version, created_at, updated_at
       FROM patches WHERE enabled = TRUE AND ($1::text IS NULL OR category = $1) ORDER BY created_at DESC`,
      [req.query.category || null]
    );
    res.set('Cache-Control', 'no-store').json({ patches: rows });
  } catch (e) { next(e); }
});

app.get('/v1/patches/:id/download', requireAccessKey, async (req, res, next) => {
  try {
    const { rows } = await pool.query('SELECT storage_key, original_filename FROM patches WHERE id=$1 AND enabled=TRUE', [req.params.id]);
    if (!rows[0]) return res.status(404).json({ error: 'patch_not_found' });
    const baseName = path.basename(String(rows[0].original_filename || 'package.bin'));
    const safeName = baseName.replace(/[^A-Za-z0-9._ -]/g, '_').replace(/[\r\n";]/g, '_').slice(0, 120) || 'package.bin';
    const url = await getSignedUrl(s3, new GetObjectCommand({ Bucket: bucket, Key: rows[0].storage_key, ResponseContentDisposition: `attachment; filename="${safeName}"` }), { expiresIn: 300 });
    res.set('Cache-Control', 'no-store').json({ url, expiresIn: 300 });
  } catch (e) { next(e); }
});

app.get('/v1/admin/keys', requireAdmin, async (_req, res, next) => {
  try {
    const { rows } = await pool.query('SELECT id, key_preview AS key, label, expires_at, revoked, created_at FROM access_keys ORDER BY created_at DESC');
    res.set('Cache-Control', 'no-store').json({ keys: rows });
  } catch (e) { next(e); }
});

app.post('/v1/admin/keys', requireAdmin, async (req, res, next) => {
  try {
    const input = z.object({ label: z.string().trim().max(100).default(''), days: z.number().int().min(1).max(3650).optional(), hours: z.number().int().min(1).max(87600).optional() }).refine(v => (v.days ?? 0) > 0 || (v.hours ?? 0) > 0, 'duration_required').parse(req.body);
    const raw = 'PATCH-' + crypto.randomBytes(18).toString('base64url').toUpperCase();
    const { rows } = await pool.query(
      'INSERT INTO access_keys (key_hash,key_preview,label,expires_at) VALUES ($1,$2,$3,NOW()+($4::int * INTERVAL \'1 day\')) RETURNING id,key_preview AS key,label,expires_at,revoked,created_at',
      [hashAccessKey(raw), raw.slice(0, 10) + '…' + raw.slice(-4), input.label, input.hours ? input.hours / 24 : input.days]
    );
    res.set('Cache-Control', 'no-store').status(201).json({ key: { ...rows[0], key: raw } });
  } catch (e) { next(e); }
});

app.post('/v1/admin/keys/:id/reset', requireAdmin, async (req, res, next) => {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const current = await client.query('SELECT id,label,expires_at FROM access_keys WHERE id=$1 FOR UPDATE', [req.params.id]);
    if (!current.rows[0]) { await client.query('ROLLBACK'); return res.status(404).json({ error: 'key_not_found' }); }
    if (new Date(current.rows[0].expires_at).getTime() <= Date.now()) { await client.query('ROLLBACK'); return res.status(409).json({ error: 'key_expired' }); }
    const raw = 'PATCH-' + crypto.randomBytes(18).toString('base64url').toUpperCase();
    const preview = raw.slice(0, 10) + '…' + raw.slice(-4);
    const { rows } = await client.query(
      'UPDATE access_keys SET key_hash=$2,key_preview=$3,revoked=FALSE WHERE id=$1 RETURNING id,key_preview AS key,label,expires_at,revoked,created_at',
      [req.params.id, hashAccessKey(raw), preview]
    );
    await client.query('COMMIT');
    res.set('Cache-Control', 'no-store').json({ key: { ...rows[0], key: raw } });
  } catch (e) { await client.query('ROLLBACK').catch(() => {}); next(e); }
  finally { client.release(); }
});

app.patch('/v1/admin/keys/:id', requireAdmin, async (req, res, next) => {
  try {
    const input = z.object({ revoked: z.boolean() }).strict().parse(req.body);
    const { rows } = await pool.query('UPDATE access_keys SET revoked=$2 WHERE id=$1 RETURNING id,revoked', [req.params.id, input.revoked]);
    if (!rows[0]) return res.status(404).json({ error: 'key_not_found' });
    res.json({ key: rows[0] });
  } catch (e) { next(e); }
});

app.delete('/v1/admin/keys/:id', requireAdmin, async (req, res, next) => {
  try {
    const { rows } = await pool.query('DELETE FROM access_keys WHERE id=$1 RETURNING id', [req.params.id]);
    if (!rows[0]) return res.status(404).json({ error: 'key_not_found' });
    res.status(204).end();
  } catch (e) { next(e); }
});

app.get('/v1/admin/patches', requireAdmin, async (_req, res, next) => {
  try {
    const { rows } = await pool.query(
      `SELECT id, name, description, category, route, original_filename, content_type, size_bytes::integer AS size_bytes, sha256, version, enabled, created_at, updated_at
       FROM patches ORDER BY created_at DESC`
    );
    res.set('Cache-Control', 'no-store').json({ patches: rows });
  } catch (e) { next(e); }
});

app.post('/v1/admin/patches', requireAdmin, upload.single('file'), async (req, res, next) => {
  let uploadedKey;
  try {
    if (!req.file) return res.status(400).json({ error: 'file_required' });
    const meta = metadataSchema.parse(req.body);
    const id = crypto.randomUUID();
    const sha256 = crypto.createHash('sha256').update(req.file.buffer).digest('hex');
    uploadedKey = `patches/${id}/v1/${crypto.randomUUID()}`;
    await s3.send(new PutObjectCommand({ Bucket: bucket, Key: uploadedKey, Body: req.file.buffer, ContentType: req.file.mimetype || 'application/octet-stream' }));
    const client = await pool.connect();
    try {
      await client.query('BEGIN');
      const { rows } = await client.query(
        `INSERT INTO patches (id,name,description,category,route,storage_key,original_filename,content_type,size_bytes,sha256)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10)
         RETURNING id,name,description,category,route,original_filename,size_bytes,sha256,version,enabled,created_at,updated_at`,
        [id, meta.name, meta.description, meta.category, meta.route, uploadedKey, req.file.originalname, req.file.mimetype || 'application/octet-stream', req.file.size, sha256]
      );
      await client.query('INSERT INTO patch_versions (patch_id,version,storage_key,original_filename,size_bytes,sha256) VALUES ($1,1,$2,$3,$4,$5)', [id, uploadedKey, req.file.originalname, req.file.size, sha256]);
      await client.query('COMMIT');
      res.status(201).json({ patch: rows[0] });
    } catch (e) {
      await client.query('ROLLBACK').catch(() => {});
      throw e;
    } finally { client.release(); }
  } catch (e) {
    if (uploadedKey) await s3.send(new DeleteObjectCommand({ Bucket: bucket, Key: uploadedKey })).catch(() => {});
    next(e);
  }
});

app.patch('/v1/admin/patches/:id', requireAdmin, async (req, res, next) => {
  const client = await pool.connect();
  try {
    const allowed = z.object({ name: z.string().trim().min(1).max(100).optional(), description: z.string().max(1000).optional(), category: z.enum(['Free Fire','Free Fire Max']).optional(), route: relativeRouteSchema.optional(), enabled: z.boolean().optional() }).strict().parse(req.body);
    const keys = Object.keys(allowed);
    if (!keys.length) return res.status(400).json({ error: 'no_changes' });
    await client.query('BEGIN');
    const current = await client.query('SELECT id, route FROM patches WHERE id=$1 FOR UPDATE', [req.params.id]);
    if (!current.rows[0]) { await client.query('ROLLBACK'); return res.status(404).json({ error: 'patch_not_found' }); }
    const targetRoute = allowed.route ?? current.rows[0].route;
    if (allowed.enabled === true || (allowed.route && targetRoute !== current.rows[0].route && (await client.query('SELECT enabled FROM patches WHERE id=$1', [req.params.id])).rows[0]?.enabled)) {
      await client.query('SELECT pg_advisory_xact_lock(hashtext($1))', [targetRoute]);
      await client.query('UPDATE patches SET enabled=FALSE, updated_at=NOW() WHERE route=$1 AND id<>$2 AND enabled=TRUE', [targetRoute, req.params.id]);
    }
    const sets = keys.map((key, i) => `${key}=${i+2}`);
    const values = keys.map(k => allowed[k]);
    const { rows } = await client.query(`UPDATE patches SET ${sets.join(',')}, updated_at=NOW() WHERE id=$1 RETURNING *`, [req.params.id, ...values]);
    await client.query('COMMIT');
    res.json({ patch: rows[0] });
  } catch (e) {
    await client.query('ROLLBACK').catch(() => {});
    next(e);
  } finally { client.release(); }
});

app.put('/v1/admin/patches/:id/file', requireAdmin, upload.single('file'), async (req, res, next) => {
  try {
    if (!req.file) return res.status(400).json({ error: 'file_required' });
    const client = await pool.connect();
    let newKey;
    try {
      await client.query('BEGIN');
      const current = await client.query('SELECT * FROM patches WHERE id=$1 FOR UPDATE', [req.params.id]);
      if (!current.rows[0]) { await client.query('ROLLBACK'); return res.status(404).json({ error: 'patch_not_found' }); }
      const patch = current.rows[0]; const version = patch.version + 1;
      const sha256 = crypto.createHash('sha256').update(req.file.buffer).digest('hex');
      newKey = `patches/${patch.id}/v${version}/${crypto.randomUUID()}`;
      await s3.send(new PutObjectCommand({ Bucket: bucket, Key: newKey, Body: req.file.buffer, ContentType: req.file.mimetype || 'application/octet-stream' }));
      await client.query('INSERT INTO patch_versions (patch_id,version,storage_key,original_filename,size_bytes,sha256) VALUES ($1,$2,$3,$4,$5,$6)', [patch.id, version, newKey, req.file.originalname, req.file.size, sha256]);
      const updated = await client.query('UPDATE patches SET storage_key=$2,original_filename=$3,content_type=$4,size_bytes=$5,sha256=$6,version=$7,updated_at=NOW() WHERE id=$1 RETURNING *', [patch.id,newKey,req.file.originalname,req.file.mimetype || 'application/octet-stream',req.file.size,sha256,version]);
      await client.query('COMMIT');
      res.json({ patch: updated.rows[0] });
    } catch (e) { await client.query('ROLLBACK'); if (newKey) await s3.send(new DeleteObjectCommand({Bucket:bucket,Key:newKey})).catch(()=>{}); throw e; }
    finally { client.release(); }
  } catch (e) { next(e); }
});

app.delete('/v1/admin/patches/:id', requireAdmin, async (req, res, next) => {
  try {
    const { rows } = await pool.query('UPDATE patches SET enabled=FALSE,updated_at=NOW() WHERE id=$1 RETURNING id', [req.params.id]);
    if (!rows[0]) return res.status(404).json({ error: 'patch_not_found' });
    res.status(204).end();
  } catch (e) { next(e); }
});

app.use((err, _req, res, _next) => {
  if (err instanceof z.ZodError) return res.status(400).json({ error: 'invalid_input', details: err.issues });
  if (err instanceof multer.MulterError) return res.status(413).json({ error: 'upload_too_large' });
  console.error(err);
  res.status(500).json({ error: 'internal_error' });
});

ensureSchema().then(() => app.listen(port, '0.0.0.0', () => console.log(`patch-api listening on ${port}`))).catch(err => { console.error('Database initialization failed', err); process.exit(1); });
