// Documents are opened only from the owner's own folder, and a page is sent
// as a picture with its text, a scanned one too.
import assert from 'node:assert/strict';
import { test } from 'node:test';

import sharp from 'sharp';

import {
  documentLoader,
  openDocument,
  termPattern,
  viewPage,
} from './documents.js';
import { makePdf } from './test_pdf.js';

const BUCKET = 'garage.firebasestorage.app';
const own = `https://firebasestorage.googleapis.com/v0/b/${BUCKET}/o/users%2Fme%2Flibrary%2Fd1.pdf?alt=media`;

test('a PDF with text: searched, read and drawn', async () => {
  const d = await openDocument(
    await makePdf([
      { text: 'Contents. Oil filter, page 3' },
      { text: 'Water pump 997.106.011' },
      { text: 'Oil filter housing: 25 Nm' },
    ]),
  );
  assert.equal(d.count, 3);
  const f = d.find(['oil filter housing']);
  assert.deepEqual(
    f.hits.map((h) => h.page),
    [3],
  );
  assert.match(f.hits[0].near, /25 Nm/);
  assert.equal(d.find(['997 106 011']).hits[0].page, 2);
  assert.match(d.text(3), /25 Nm/);
  const m = await sharp(Buffer.from(await d.image(3), 'base64')).metadata();
  assert.equal(m.format, 'jpeg');
  assert.ok(Math.max(m.width, m.height) >= 1590);
  d.close();
});

test('a scanned PDF: no text, but its pages can be seen', async () => {
  const black = await sharp({
    create: { width: 400, height: 600, channels: 3, background: '#000' },
  })
    .jpeg()
    .toBuffer();
  const d = await openDocument(
    await makePdf([{ jpeg: black, width: 400, height: 600 }]),
  );
  assert.deepEqual(d.find(['oil']), { hits: [], more: false, noText: 1 });
  const image = sharp(Buffer.from(await d.image(1), 'base64'));
  const { channels } = await image.stats();
  assert.ok(channels[0].mean < 30, 'the scan is drawn');
  d.close();
});

test('a picture is a document of one page; other files are refused', async () => {
  const png = await sharp({
    create: { width: 30, height: 20, channels: 3, background: '#fff' },
  })
    .png()
    .toBuffer();
  const d = await openDocument(png);
  assert.equal(d.count, 1);
  assert.ok((await d.image(1)).length > 0);
  await assert.rejects(openDocument(Buffer.from('AC1027 a drawing')));
});

test('a number is found however it is written, a word only from its start', () => {
  const hit = (term, text) => termPattern(term).test(text);
  assert.ok(hit('997.107.023', 'no. 997 107 023 00'));
  assert.ok(hit('D4ZE-6090', 'casting D4ZE6090'));
  assert.ok(!hit('97.107', 'no. 997.107'));
  assert.ok(!hit('aos', 'chaos'));
  assert.ok(hit('öl filter', 'Öl-Filter'));
  assert.equal(termPattern('...'), null);
});

test('only documents in the own folder are fetched', async () => {
  const asked = [];
  const load = documentLoader('me', BUCKET, async (url) => {
    asked.push(url);
    return new Response(await makePdf([{ text: 'x' }]));
  });
  for (const url of [
    own.replace('me', 'other'),
    'https://evil.example/a.pdf',
    own.replace('https', 'http'),
  ]) {
    await assert.rejects(load(url), /not an own/);
  }
  assert.deepEqual(asked, []);
  const d = await load(own);
  assert.equal(d.count, 1);
  d.close();
});

test('a page is shown in the app; one that is not there is an error', async () => {
  const load = async () => openDocument(await makePdf([{ text: 'a' }]));
  const r = await viewPage({ url: own, page: 1 }, load);
  assert.equal(r.count, 1);
  assert.ok(r.image.length > 100);
  await assert.rejects(viewPage({ url: own, page: 2 }, load), /no such page/);
});
