import crypto from 'node:crypto';
import fs from 'node:fs/promises';
import path from 'node:path';
import { env } from '../config/env.js';

const MIME_EXT = {
  'image/jpeg': 'jpg',
  'image/jpg': 'jpg',
  'image/png': 'png',
  'image/webp': 'webp',
  'image/gif': 'gif',
  'image/svg+xml': 'svg',
  'application/pdf': 'pdf',
  'application/msword': 'doc',
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document': 'docx',
  'application/vnd.ms-powerpoint': 'ppt',
  'application/vnd.openxmlformats-officedocument.presentationml.presentation': 'pptx',
  'application/vnd.ms-excel': 'xls',
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet': 'xlsx',
  'text/plain': 'txt',
  'video/mp4': 'mp4',
  'video/webm': 'webm',
};

export const getActiveStorageProvider = () => {
  const p = String(env.storage?.provider || 'cloudinary').trim().toLowerCase();
  if (p === 'r2' || p === 'local' || p === 'cloudinary') return p;
  return 'cloudinary';
};

export const isStorageReady = () => {
  const provider = getActiveStorageProvider();
  if (provider === 'cloudinary') {
    const { cloudName, apiKey, apiSecret, uploadPreset } = env.cloudinary;
    return Boolean(cloudName && ((apiKey && apiSecret) || uploadPreset));
  }
  if (provider === 'r2') {
    const { accountId, endpoint, accessKeyId, secretAccessKey, bucket, publicUrl } = env.r2;
    return Boolean((accountId || endpoint) && accessKeyId && secretAccessKey && bucket && publicUrl);
  }
  return true;
};

function parseUploadSource(source, { allowDocuments = false } = {}) {
  const src = String(source || '').trim();
  const isImageData = src.startsWith('data:image/');
  const isDocData =
    src.startsWith('data:application/pdf') ||
    src.startsWith('data:application/msword') ||
    src.startsWith('data:application/vnd.') ||
    src.startsWith('data:text/') ||
    src.startsWith('data:video/') ||
    src.startsWith('data:application/octet-stream');
  const isHttp = src.startsWith('http://') || src.startsWith('https://');

  if (!src || (!isImageData && !(allowDocuments && isDocData) && !isHttp)) {
    const err = new Error(
      allowDocuments
        ? 'Please select a valid PDF, document, image, video file, or public link'
        : 'Please choose a valid image file (PNG, JPG, WebP) or image URL'
    );
    err.statusCode = 400;
    throw err;
  }

  let buffer = null;
  let mime = 'application/octet-stream';
  let ext = 'bin';

  if (src.startsWith('data:')) {
    const commaIdx = src.indexOf(',');
    const meta = commaIdx > -1 ? src.slice(5, commaIdx) : '';
    const base64 = commaIdx > -1 ? src.slice(commaIdx + 1) : '';
    mime = (meta.split(';')[0] || 'application/octet-stream').toLowerCase();
    ext = MIME_EXT[mime] || mime.split('/')[1] || 'bin';
    buffer = Buffer.from(base64, 'base64');
  }

  return { src, isHttp, buffer, mime, ext };
}

function buildSafeObjectKey({ uploadDir, subFolder, fileName, ext }) {
  const baseDir = String(uploadDir || 'uploads').replace(/^\/+|\/+$/g, '');
  const cleanSub = String(subFolder || '').replace(/[^a-z0-9/_-]/gi, '').replace(/^\/+|\/+$/g, '');
  const stem = String(fileName || 'file')
    .replace(/\.[^.]+$/, '')
    .toLowerCase()
    .replace(/[^a-z0-9_-]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 40) || 'asset';
  const unique = `${Date.now()}-${crypto.randomBytes(4).toString('hex')}`;
  const finalExt = String(ext || 'bin').replace(/[^a-z0-9]/gi, '') || 'bin';
  return [baseDir, cleanSub, `${stem}-${unique}.${finalExt}`].filter(Boolean).join('/');
}

async function uploadToCloudinary(src, { resourceType = 'image', allowDocuments = false } = {}) {
  const { cloudName, apiKey, apiSecret, uploadPreset, folder } = env.cloudinary;
  if (!cloudName) {
    const err = new Error('Cloudinary is not configured in server/.env.');
    err.statusCode = 400;
    throw err;
  }

  const baseFolder = folder || env.storage?.uploadDir || 'uploads';
  const targetFolder = allowDocuments ? `${baseFolder}/materials` : baseFolder;

  const form = new FormData();
  form.append('file', src);
  if (targetFolder) form.append('folder', targetFolder);

  if (apiKey && apiSecret) {
    const timestamp = Math.floor(Date.now() / 1000);
    const signParts = [];
    if (targetFolder) signParts.push(`folder=${targetFolder}`);
    signParts.push(`timestamp=${timestamp}`);
    const signature = crypto.createHash('sha1').update(`${signParts.join('&')}${apiSecret}`).digest('hex');

    form.append('api_key', apiKey);
    form.append('timestamp', String(timestamp));
    form.append('signature', signature);
  } else if (uploadPreset) {
    form.append('upload_preset', uploadPreset);
  } else {
    const err = new Error('Cloudinary API credentials or upload preset missing in server/.env');
    err.statusCode = 400;
    throw err;
  }

  const uploadUrl = `https://api.cloudinary.com/v1_1/${encodeURIComponent(cloudName)}/${resourceType}/upload`;
  const res = await fetch(uploadUrl, { method: 'POST', body: form });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    const err = new Error(data?.error?.message || `Cloudinary upload failed (${res.status})`);
    err.statusCode = 502;
    throw err;
  }

  return {
    provider: 'cloudinary',
    url: data.secure_url || data.url,
    key: data.public_id,
    publicId: data.public_id,
    format: data.format,
    resourceType: data.resource_type,
    bytes: data.bytes,
    width: data.width,
    height: data.height,
  };
}

/**
 * Future-ready Cloudflare R2 uploader (S3-compatible AWS Signature v4 PUT).
 * Zero extra npm packages required — enable by setting STORAGE_PROVIDER=r2 & R2_* env vars.
 */
async function uploadToR2(parsed, { allowDocuments = false, fileName = 'asset' } = {}) {
  const { accountId, endpoint, accessKeyId, secretAccessKey, bucket, publicUrl } = env.r2;
  if (!(accountId || endpoint) || !accessKeyId || !secretAccessKey || !bucket || !publicUrl) {
    const err = new Error('Cloudflare R2 credentials incomplete in server/.env (R2_ACCOUNT_ID, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY, R2_BUCKET, R2_PUBLIC_URL).');
    err.statusCode = 400;
    throw err;
  }

  if (parsed.isHttp) {
    return {
      provider: 'r2',
      url: parsed.src,
      key: '',
      publicId: '',
      format: '',
      resourceType: allowDocuments ? 'raw' : 'image',
    };
  }

  const objectKey = buildSafeObjectKey({
    uploadDir: env.storage?.uploadDir || 'uploads',
    subFolder: allowDocuments ? 'materials' : 'thumbnails',
    fileName,
    ext: parsed.ext,
  });

  const baseEndpoint = (endpoint || `https://${accountId}.r2.cloudflarestorage.com`).replace(/\/+$/, '');
  const targetUrl = new URL(`${baseEndpoint}/${encodeURIComponent(bucket)}/${objectKey.split('/').map(encodeURIComponent).join('/')}`);

  const now = new Date();
  const amzDate = now.toISOString().replace(/[:-]|\.\d{3}/g, '');
  const dateStamp = amzDate.slice(0, 8);
  const payloadHash = crypto.createHash('sha256').update(parsed.buffer).digest('hex');

  const canonicalHeaders = `host:${targetUrl.host}\nx-amz-content-sha256:${payloadHash}\nx-amz-date:${amzDate}\n`;
  const signedHeaders = 'host;x-amz-content-sha256;x-amz-date';
  const canonicalRequest = [
    'PUT',
    targetUrl.pathname,
    '',
    canonicalHeaders,
    signedHeaders,
    payloadHash,
  ].join('\n');

  const credentialScope = `${dateStamp}/auto/s3/aws4_request`;
  const stringToSign = [
    'AWS4-HMAC-SHA256',
    amzDate,
    credentialScope,
    crypto.createHash('sha256').update(canonicalRequest).digest('hex'),
  ].join('\n');

  const hmac = (key, msg) => crypto.createHmac('sha256', key).update(msg).digest();
  const kDate = hmac(`AWS4${secretAccessKey}`, dateStamp);
  const kRegion = hmac(kDate, 'auto');
  const kService = hmac(kRegion, 's3');
  const kSigning = hmac(kService, 'aws4_request');
  const signature = crypto.createHmac('sha256', kSigning).update(stringToSign).digest('hex');

  const authorization = `AWS4-HMAC-SHA256 Credential=${accessKeyId}/${credentialScope}, SignedHeaders=${signedHeaders}, Signature=${signature}`;

  const res = await fetch(targetUrl.toString(), {
    method: 'PUT',
    headers: {
      'Content-Type': parsed.mime,
      'Content-Length': String(parsed.buffer.length),
      'x-amz-content-sha256': payloadHash,
      'x-amz-date': amzDate,
      Authorization: authorization,
    },
    body: parsed.buffer,
  });

  if (!res.ok) {
    const errText = await res.text().catch(() => '');
    const err = new Error(`Cloudflare R2 upload failed (${res.status}): ${errText.slice(0, 200)}`);
    err.statusCode = 502;
    throw err;
  }

  return {
    provider: 'r2',
    url: `${publicUrl}/${objectKey}`,
    key: objectKey,
    publicId: objectKey,
    format: parsed.ext,
    resourceType: allowDocuments ? 'raw' : 'image',
    bytes: parsed.buffer.length,
  };
}

async function uploadToLocal(parsed, { allowDocuments = false, fileName = 'asset' } = {}) {
  if (parsed.isHttp) {
    return {
      provider: 'local',
      url: parsed.src,
      key: '',
      publicId: '',
      format: '',
    };
  }

  const uploadRootName = String(env.storage?.uploadDir || 'uploads').replace(/^\/+|\/+$/g, '');
  const sub = allowDocuments ? 'materials' : 'thumbnails';
  const relKey = buildSafeObjectKey({ uploadDir: '', subFolder: sub, fileName, ext: parsed.ext });
  const absPath = path.resolve(process.cwd(), uploadRootName, relKey);
  await fs.mkdir(path.dirname(absPath), { recursive: true });
  await fs.writeFile(absPath, parsed.buffer);

  return {
    provider: 'local',
    url: `/${uploadRootName}/${relKey}`,
    key: relKey,
    publicId: relKey,
    format: parsed.ext,
    bytes: parsed.buffer.length,
  };
}

/**
 * Pluggable upload entry point controlled by STORAGE_PROVIDER env var
 * ('cloudinary' currently -> seamless future switch to 'r2' or 'local').
 */
export async function uploadMediaAsset(source, options = {}) {
  const parsed = parseUploadSource(source, options);
  const provider = getActiveStorageProvider();

  if (provider === 'r2') {
    return uploadToR2(parsed, options);
  }
  if (provider === 'local') {
    return uploadToLocal(parsed, options);
  }
  return uploadToCloudinary(parsed.src, options);
}

