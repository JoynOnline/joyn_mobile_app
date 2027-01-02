import { gunzipSync } from 'zlib';

/** Upload rules for files kept in PostgreSQL. Keep in step with `UploadLimits` in the app. */
const MB = 1024 * 1024;
export const MAX_IMAGE_BYTES = 1 * MB;
export const MAX_DOCUMENT_BYTES = 10 * MB;
export const MAX_LOGO_BYTES = 2 * MB;
/** A small packed file may unpack to something huge. */
const MAX_UNPACKED_BYTES = 200 * MB;

// Base64 is 4/3 of the file size, plus room for the JSON around it.
export const LOGO_BODY_LIMIT = Math.ceil((MAX_LOGO_BYTES * 4) / 3) + 64 * 1024;
export const FILE_BODY_LIMIT = Math.ceil((MAX_DOCUMENT_BYTES * 4) / 3) + 64 * 1024;

const OOXML = {
  docx: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  xlsx: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
} as const;
const OLE = { doc: 'application/msword', xls: 'application/vnd.ms-excel' } as const;

export class FileValidationError extends Error {
  constructor(message: string, public statusCode = 400) {
    super(message);
  }
}

/** Image type from the file's own bytes: the name and declared type can be wrong. */
export function sniffImageMime(buf: Buffer): string | null {
  if (buf.length < 12) return null;
  if (buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff) return 'image/jpeg';
  if (buf.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))) return 'image/png';
  if (buf.toString('latin1', 0, 4) === 'RIFF' && buf.toString('latin1', 8, 12) === 'WEBP') return 'image/webp';
  return null;
}

function sniffDocumentMime(buf: Buffer, fileName: string): string | null {
  const ext = fileName.toLowerCase().split('.').pop() || '';
  if (ext === 'pdf') return buf.subarray(0, 1024).includes('%PDF-') ? 'application/pdf' : null;
  if (ext === 'docx' || ext === 'xlsx') {
    return buf.subarray(0, 4).equals(Buffer.from([0x50, 0x4b, 0x03, 0x04])) ? OOXML[ext] : null;
  }
  if (ext === 'doc' || ext === 'xls') {
    return buf.subarray(0, 4).equals(Buffer.from([0xd0, 0xcf, 0x11, 0xe0])) ? OLE[ext] : null;
  }
  if (ext === 'txt') return buf.includes(0) ? null : 'text/plain';
  return null;
}

/** Accepts a data URI or bare base64. */
export function decodeBase64File(data: unknown): Buffer {
  if (typeof data !== 'string' || !data) throw new FileValidationError('File data (base64) is required.');
  const base64 = data.startsWith('data:') ? data.slice(data.indexOf(',') + 1) : data.trim();
  const buf = Buffer.from(base64, 'base64');
  // Buffer.from skips invalid characters silently, so compare the lengths.
  if (buf.length === 0 || Math.abs(base64.length - (buf.length * 4) / 3) > 4) {
    throw new FileValidationError('File data is not valid base64.');
  }
  return buf;
}

const sizeText = (bytes: number) => `${Math.ceil((bytes * 10) / MB) / 10} MB`;

export function validateImage(buf: Buffer, limit = MAX_IMAGE_BYTES): string {
  const mime = sniffImageMime(buf);
  if (!mime) throw new FileValidationError('Unsupported image. Use JPG, PNG or WEBP.', 415);
  if (buf.length > limit) {
    throw new FileValidationError(`This image is ${sizeText(buf.length)}. The limit is ${sizeText(limit)}.`, 413);
  }
  return mime;
}

/** `buf` is what will be stored, so the limit applies to the compressed size. */
export function validateDocument(buf: Buffer, fileName: string, encoding = ''): string {
  if (buf.length > MAX_DOCUMENT_BYTES) {
    throw new FileValidationError(
      `This document is ${sizeText(buf.length)}. The limit is ${sizeText(MAX_DOCUMENT_BYTES)}.`,
      413
    );
  }
  let content = buf;
  if (encoding === 'gzip') {
    try {
      content = gunzipSync(buf, { maxOutputLength: MAX_UNPACKED_BYTES });
    } catch {
      throw new FileValidationError('The compressed document is damaged.');
    }
  } else if (encoding) {
    throw new FileValidationError('Unknown compression.');
  }
  const mime = sniffDocumentMime(content, fileName);
  if (!mime) {
    throw new FileValidationError('Unsupported document. Use PDF, DOC, DOCX, XLS, XLSX or TXT.', 415);
  }
  return mime;
}

/** Logo and signature uploads also accept a plain http(s) URL, as they always have. */
export function validateImageDataOrUrl(data: unknown): void {
  if (typeof data === 'string' && /^https?:\/\//i.test(data)) return;
  validateImage(decodeBase64File(data), MAX_LOGO_BYTES);
}

export function cleanFileName(name: unknown, fallback: string): string {
  const base = String(name || '').split(/[\\/]/).pop()!.replace(/[\u0000-\u001f\u007f]/g, '').trim();
  if (!base) return fallback;
  if (base.length <= 200) return base;
  const dot = base.lastIndexOf('.');
  const ext = dot > 0 ? base.slice(dot).slice(0, 10) : '';
  return base.slice(0, 200 - ext.length) + ext;
}

/**
 * Photos live in `photo_url` as data URIs. Lists must not carry them, so select
 * these columns instead: a blank `photo_url` and a short `photo_version` that
 * changes with the photo. The app computes the same version (see `photoVersion`).
 */
export function photoListColumns(alias = ''): string {
  const col = `${alias ? `${alias}.` : ''}photo_url`;
  const isData = `LEFT(${col}, 5) = 'data:'`;
  return `CASE WHEN ${isData} THEN '' ELSE ${col} END AS photo_url,
    CASE WHEN ${isData} THEN MD5(OCTET_LENGTH(${col})::text || ':' || LEFT(${col}, 4096)) ELSE '' END AS photo_version`;
}

/** Backups keep every other column, but not a copy of each photo. */
export function withoutPhotoData<T extends { photo_url?: string | null }>(rows: T[]): T[] {
  return rows.map((r) => (r.photo_url?.startsWith('data:') ? { ...r, photo_url: null } : r));
}
