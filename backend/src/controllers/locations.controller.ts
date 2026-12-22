import { FastifyRequest, FastifyReply } from 'fastify';
import { getDbPool } from '../db/connection.js';

function isUuid(val: string): boolean {
  return /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(val);
}

export async function getLocationsHandler(req: FastifyRequest, reply: FastifyReply) {
  try {
    const access = (req as any).businessAccess;
    const businessId =
      access?.businessId ||
      (req.headers['x-business-id'] as string) ||
      (req.query as any)?.businessId;

    if (!businessId) {
      return reply.status(400).send({ success: false, message: 'Active business ID required.' });
    }

    const pool = getDbPool();

    // Backfill any distinct non-empty item locations into locations table if missing
    await pool.query(
      `INSERT INTO locations (business_id, name)
       SELECT DISTINCT $1::uuid, TRIM(i.location)
       FROM items i
       WHERE i.business_id = $1::uuid
         AND i.location IS NOT NULL
         AND TRIM(i.location) <> ''
         AND NOT EXISTS (
           SELECT 1 FROM locations l
           WHERE l.business_id = $1::uuid
             AND LOWER(TRIM(l.name)) = LOWER(TRIM(i.location))
         )`,
      [businessId]
    );

    const res = await pool.query(
      `SELECT id, business_id, name, created_at
       FROM locations
       WHERE business_id = $1::uuid
       ORDER BY LOWER(name) ASC`,
      [businessId]
    );

    const locations = res.rows.map((r: any) => ({
      id: r.id,
      businessId: r.business_id,
      name: r.name,
      createdAt: r.created_at,
    }));

    return reply.send({ success: true, locations });
  } catch (error: any) {
    return reply.status(500).send({
      success: false,
      message: error?.message || 'Failed to fetch locations.',
    });
  }
}

export async function createLocationHandler(req: FastifyRequest, reply: FastifyReply) {
  try {
    const access = (req as any).businessAccess;
    const businessId = access?.businessId || (req.headers['x-business-id'] as string);
    const body = (req.body as any) || {};
    const name = String(body.name || '').trim();

    if (!businessId) {
      return reply.status(400).send({ success: false, message: 'Active business ID required.' });
    }
    if (!name) {
      return reply.status(400).send({ success: false, message: 'Location name is required.' });
    }

    const pool = getDbPool();

    const existing = await pool.query(
      `SELECT id, business_id, name, created_at
       FROM locations
       WHERE business_id = $1::uuid AND LOWER(TRIM(name)) = LOWER(TRIM($2))
       LIMIT 1`,
      [businessId, name]
    );

    let row = existing.rows[0];
    if (!row) {
      const inserted = await pool.query(
        `INSERT INTO locations (business_id, name)
         VALUES ($1::uuid, $2)
         RETURNING id, business_id, name, created_at`,
        [businessId, name]
      );
      row = inserted.rows[0];
    }

    const location = {
      id: row.id,
      businessId: row.business_id,
      name: row.name,
      createdAt: row.created_at,
    };

    return reply.status(existing.rows.length > 0 ? 200 : 201).send({
      success: true,
      item: location,
      location,
    });
  } catch (error: any) {
    return reply.status(500).send({
      success: false,
      message: error?.message || 'Failed to create location.',
    });
  }
}

export async function deleteLocationHandler(req: FastifyRequest, reply: FastifyReply) {
  try {
    const access = (req as any).businessAccess;
    const businessId = access?.businessId || (req.headers['x-business-id'] as string);
    const { id } = req.params as { id: string };
    const decoded = decodeURIComponent(id || '').trim();

    if (!businessId || !decoded) {
      return reply.status(400).send({ success: false, message: 'Business ID and location identifier are required.' });
    }

    const pool = getDbPool();

    if (isUuid(decoded)) {
      await pool.query(
        `DELETE FROM locations WHERE id = $1::uuid AND business_id = $2::uuid`,
        [decoded, businessId]
      );
    } else {
      await pool.query(
        `DELETE FROM locations WHERE LOWER(TRIM(name)) = LOWER(TRIM($1)) AND business_id = $2::uuid`,
        [decoded, businessId]
      );
    }

    return reply.send({ success: true, message: 'Location deleted.' });
  } catch (error: any) {
    return reply.status(500).send({
      success: false,
      message: error?.message || 'Failed to delete location.',
    });
  }
}
