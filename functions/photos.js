// Fetches one of the owner's own photos for the AI he asked, upright and
// small enough to send, but large enough to read a casting number.
import sharp from 'sharp';

/** Longest side sent, in pixels. */
export const PHOTO_SIDE = 2000;
const MAX_BYTES = 30 * 1024 * 1024; // the app stores at most 25 MB

/**
 * True when [url] is a picture in the folder of the signed-in user [uid] in
 * the app's own storage. Nothing else is ever fetched.
 */
export function isOwnPhoto(url, uid, bucket) {
  let u;
  try {
    u = new URL(url);
  } catch {
    return false;
  }
  const start = `/v0/b/${bucket}/o/`;
  if (
    u.protocol !== 'https:' ||
    u.host !== 'firebasestorage.googleapis.com' ||
    u.username ||
    !u.pathname.startsWith(start) ||
    !uid
  ) {
    return false;
  }
  let path;
  try {
    path = decodeURIComponent(u.pathname.slice(start.length));
  } catch {
    return false;
  }
  return path.startsWith(`users/${uid}/`) && !path.split('/').includes('..');
}

/** Upright, at most [PHOTO_SIDE] pixels, without the place it was taken. */
export async function lightPhoto(bytes) {
  const jpeg = await sharp(bytes)
    .rotate()
    .resize(PHOTO_SIDE, PHOTO_SIDE, { fit: 'inside', withoutEnlargement: true })
    .jpeg({ quality: 85 })
    .toBuffer();
  return jpeg.toString('base64');
}

/** A loader of [uid]'s photos: URL in, base64 JPEG out. Throws if it can't. */
export function photoLoader(uid, bucket, get = fetch) {
  return async (url) => {
    if (!isOwnPhoto(url, uid, bucket)) throw new Error('not an own photo');
    const r = await get(url, {
      redirect: 'error',
      signal: AbortSignal.timeout(30_000),
    });
    if (!r.ok) throw new Error(`photo: ${r.status}`);
    if (Number(r.headers.get('content-length') ?? 0) > MAX_BYTES) {
      throw new Error('photo too large');
    }
    return lightPhoto(Buffer.from(await r.arrayBuffer()));
  };
}
