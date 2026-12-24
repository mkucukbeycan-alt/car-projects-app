// Only the owner's own pictures are ever fetched, and they are sent upright,
// light, and without the place they were taken.
import assert from 'node:assert/strict';
import { test } from 'node:test';

import sharp from 'sharp';

import { isOwnPhoto, lightPhoto, photoLoader } from './photos.js';

const B = 'app.firebasestorage.app';
const own = `https://firebasestorage.googleapis.com/v0/b/${B}/o/users%2Fme%2Fcars%2Fp%2F1.jpg?alt=media&token=t`;

test('only pictures in the own folder of the own storage', () => {
  assert.equal(isOwnPhoto(own, 'me', B), true);
  for (const bad of [
    own.replace('users%2Fme', 'users%2Fother'),
    own.replace('users%2Fme', 'users%2Fme2'),
    own.replace('cars%2Fp', '..%2Fother'),
    own.replace(B, 'someone-else'),
    own.replace('https:', 'http:'),
    own.replace('firebasestorage.googleapis.com', 'evil.example'),
    own.replace(
      'https://',
      'https://firebasestorage.googleapis.com@evil.example/',
    ),
    'http://169.254.169.254/computeMetadata/v1/',
    'nonsense',
  ]) {
    assert.equal(isOwnPhoto(bad, 'me', B), false, bad);
  }
  assert.equal(isOwnPhoto(own, '', B), false);
});

test('made light and upright, without its hidden data', async () => {
  const big = await sharp({
    create: { width: 4000, height: 3000, channels: 3, background: 'red' },
  })
    .withExif({ IFD0: { Copyright: 'x' } })
    .withMetadata({ orientation: 6 })
    .jpeg()
    .toBuffer();
  const m = await sharp(
    Buffer.from(await lightPhoto(big), 'base64'),
  ).metadata();
  assert.deepEqual([m.width, m.height, m.exif], [1500, 2000, undefined]);
});

test('the loader fetches nothing that is not an own photo', async () => {
  let n = 0;
  const load = photoLoader('me', B, async () => {
    n++;
    return new Response('no', { status: 404 });
  });
  await assert.rejects(load('https://evil.example/x.jpg'), /not an own/);
  assert.equal(n, 0);
  await assert.rejects(load(own), /404/);
  assert.equal(n, 1);
});
