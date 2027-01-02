import { FastifyRequest, FastifyReply } from 'fastify';
import { getDbPool } from '../db/connection.js';
import { toDeterministicUuid } from '../utils/common.utils.js';
import { verifyBusinessAccess, RequiredPermission } from '../middleware/rbac.middleware.js';
import {
  cleanFileName,
  decodeBase64File,
  FileValidationError,
  photoListColumns,
  validateDocument,
  validateImage,
} from '../utils/file.utils.js';

/**
 * One set of endpoints for every record that holds a file:
 *   sale, purchase       -> a photo and a document, as bytes in *_attachments
 *   item, party, member  -> a photo, as a data URI in photo_url
 * Table and column names below are constants, never request input.
 */
interface Owner {
  table: string;
  write: RequiredPermission;
  /** Any of these may read. */
  read: Array<'accessSales' | 'accessPurchase' | 'accessInventory' | 'accessPartyDetails' | 'accessAdmin'>;
  attachments?: { table: string; fk: string };
  hasUpdatedAt?: boolean;
}

const OWNERS: Record<string, Owner> = {
  sale: {
    table: 'sales_orders', write: 'access_sales', read: ['accessSales'],
    attachments: { table: 'sale_attachments', fk: 'sale_order_id' },
  },
  purchase: {
    table: 'purchase_orders', write: 'access_purchase', read: ['accessPurchase'],
    attachments: { table: 'purchase_attachments', fk: 'purchase_order_id' },
  },
  item: {
    table: 'items', write: 'access_inventory', hasUpdatedAt: true,
    read: ['accessInventory', 'accessSales', 'accessPurchase'],
  },
  party: {
    table: 'parties', write: 'access_party_details', hasUpdatedAt: true,
    read: ['accessPartyDetails', 'accessSales', 'accessPurchase'],
  },
  member: { table: 'team_members', write: 'access_admin', read: ['accessAdmin'] },
};

interface Target {
  owner: Owner;
  id: string;
  kind: string;
  businessId: string;
}

/** Checks the route, the caller's permission and that the record is in their business. */
async function resolveTarget(req: FastifyRequest, reply: FastifyReply, writing: boolean): Promise<Target | null> {
  const { owner: ownerKey, id, kind = '' } = req.params as { owner: string; id: string; kind?: string };
  const owner = Object.prototype.hasOwnProperty.call(OWNERS, ownerKey) ? OWNERS[ownerKey] : undefined;
  const kinds = owner?.attachments ? ['photo', 'document'] : ['photo'];
  if (!owner || (kind && !kinds.includes(kind))) {
    reply.status(400).send({ success: false, message: 'Unknown file type.' });
    return null;
  }

  const access = await verifyBusinessAccess(req, reply, writing ? owner.write : undefined);
  if (!access) return null;
  if (!writing && !access.isOwner && !owner.read.some((p) => access.permissions[p])) {
    reply.status(403).send({ success: false, message: 'Permission denied. You do not have access to this file.' });
    return null;
  }

  const recordId = toDeterministicUuid(id);
  const found = await getDbPool().query(`SELECT 1 FROM ${owner.table} WHERE id = $1 AND business_id = $2`, [
    recordId,
    access.businessId,
  ]);
  if (found.rows.length === 0) {
    reply.status(404).send({ success: false, message: 'Record not found.' });
    return null;
  }
  return { owner, id: recordId, kind, businessId: access.businessId };
}

function sendError(reply: FastifyReply, error: any, fallback: string) {
  if (error instanceof FileValidationError) {
    return reply.status(error.statusCode).send({ success: false, message: error.message });
  }
  console.error(`${fallback}:`, error?.message || error);
  return reply.status(500).send({ success: false, message: fallback });
}

const ATTACHMENT_COLUMNS = 'kind, file_name, mime_type, file_size, original_size, encoding, updated_at';

const describeAttachment = (r: any) => ({
  kind: r.kind,
  fileName: r.file_name,
  mimeType: r.mime_type,
  fileSize: r.file_size,
  originalSize: r.original_size,
  encoding: r.encoding,
  version: String(new Date(r.updated_at).getTime()),
});

/** What is attached, without the contents. */
export async function listFilesHandler(req: FastifyRequest, reply: FastifyReply) {
  try {
    const t = await resolveTarget(req, reply, false);
    if (!t) return reply;
    const pool = getDbPool();
    if (t.owner.attachments) {
      const { table, fk } = t.owner.attachments;
      const res = await pool.query(
        `SELECT ${ATTACHMENT_COLUMNS} FROM ${table} WHERE ${fk} = $1 ORDER BY kind`,
        [t.id]
      );
      return reply.send({ success: true, files: res.rows.map(describeAttachment) });
    }
    const res = await pool.query(`SELECT ${photoListColumns()} FROM ${t.owner.table} WHERE id = $1`, [t.id]);
    const version = res.rows[0]?.photo_version;
    return reply.send({ success: true, files: version ? [{ kind: 'photo', version }] : [] });
  } catch (error) {
    return sendError(reply, error, 'Failed to list files.');
  }
}

export async function getFileHandler(req: FastifyRequest, reply: FastifyReply) {
  try {
    const t = await resolveTarget(req, reply, false);
    if (!t) return reply;
    const pool = getDbPool();
    if (t.owner.attachments) {
      const { table, fk } = t.owner.attachments;
      const res = await pool.query(`SELECT * FROM ${table} WHERE ${fk} = $1 AND kind = $2`, [t.id, t.kind]);
      if (res.rows.length === 0) return reply.status(404).send({ success: false, message: 'File not found.' });
      const row = res.rows[0];
      const data = `data:${row.mime_type};base64,${row.file_data.toString('base64')}`;
      return reply.send({ success: true, file: { ...describeAttachment(row), data } });
    }
    const res = await pool.query(`SELECT photo_url FROM ${t.owner.table} WHERE id = $1`, [t.id]);
    const data: string = res.rows[0]?.photo_url || '';
    if (!data.startsWith('data:')) return reply.status(404).send({ success: false, message: 'File not found.' });
    return reply.send({ success: true, file: { kind: 'photo', data } });
  } catch (error) {
    return sendError(reply, error, 'Failed to load the file.');
  }
}

export async function putFileHandler(req: FastifyRequest, reply: FastifyReply) {
  try {
    const t = await resolveTarget(req, reply, true);
    if (!t) return reply;
    const body = (req.body as any) || {};
    const buf = decodeBase64File(body.data);
    const fileName = cleanFileName(body.fileName, t.kind);
    // Only documents may arrive packed; they are stored and returned that way.
    const encoding = t.kind === 'document' ? String(body.encoding || '') : '';
    const mime = t.kind === 'document' ? validateDocument(buf, fileName, encoding) : validateImage(buf);
    const originalSize = Number.isInteger(body.originalSize) && body.originalSize > 0 && body.originalSize < 2 ** 31
      ? body.originalSize : buf.length;
    const pool = getDbPool();

    if (t.owner.attachments) {
      const { table, fk } = t.owner.attachments;
      const res = await pool.query(
        `INSERT INTO ${table} (${fk}, kind, business_id, file_name, mime_type, file_size, original_size, encoding, file_data, updated_at)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, CURRENT_TIMESTAMP)
         ON CONFLICT (${fk}, kind) DO UPDATE SET
           file_name = EXCLUDED.file_name, mime_type = EXCLUDED.mime_type, file_size = EXCLUDED.file_size,
           original_size = EXCLUDED.original_size, encoding = EXCLUDED.encoding,
           file_data = EXCLUDED.file_data, updated_at = EXCLUDED.updated_at
         RETURNING ${ATTACHMENT_COLUMNS}`,
        [t.id, t.kind, t.businessId, fileName, mime, buf.length, originalSize, encoding, buf]
      );
      return reply.send({ success: true, message: 'File saved.', file: describeAttachment(res.rows[0]) });
    }

    const touch = t.owner.hasUpdatedAt ? ', updated_at = CURRENT_TIMESTAMP' : '';
    await pool.query(`UPDATE ${t.owner.table} SET photo_url = $1${touch} WHERE id = $2`, [
      `data:${mime};base64,${buf.toString('base64')}`,
      t.id,
    ]);
    return reply.send({ success: true, message: 'Photo saved.' });
  } catch (error) {
    return sendError(reply, error, 'Failed to save the file.');
  }
}

export async function deleteFileHandler(req: FastifyRequest, reply: FastifyReply) {
  try {
    const t = await resolveTarget(req, reply, true);
    if (!t) return reply;
    const pool = getDbPool();
    if (t.owner.attachments) {
      const { table, fk } = t.owner.attachments;
      await pool.query(`DELETE FROM ${table} WHERE ${fk} = $1 AND kind = $2`, [t.id, t.kind]);
    } else {
      const touch = t.owner.hasUpdatedAt ? ', updated_at = CURRENT_TIMESTAMP' : '';
      // Only stored photos: a team member's preset avatar is kept in the same column.
      await pool.query(
        `UPDATE ${t.owner.table} SET photo_url = ''${touch} WHERE id = $1 AND LEFT(photo_url, 5) = 'data:'`,
        [t.id]
      );
    }
    return reply.send({ success: true, message: 'File removed.' });
  } catch (error) {
    return sendError(reply, error, 'Failed to remove the file.');
  }
}
