// Opens one of the owner's own technical documents for the AI he asked: a
// PDF or a picture from his own storage folder. Pages are sent as pictures
// with their text, so scanned manuals and wiring diagrams can be read too.
import { PDFiumLibrary } from '@hyzyla/pdfium';
import sharp from 'sharp';

import { isOwnPhoto, lightPhoto } from './photos.js';

const MAX_BYTES = 30 * 1024 * 1024; // the app stores at most 25 MB

/** Longest side of a page sent, in pixels: with text on it, and scanned. */
const SIDE = 1600;
const SCAN_SIDE = 2000;

/** Most pages named for one search. */
const MAX_HITS = 20;

let library;
const pdfium = () => (library ??= PDFiumLibrary.init());

const tidy = (s) => s.replace(/[\u0000\u00ad\ufffe]/g, '').trim();

/**
 * Finds [term] however it is spaced: "997.107.023" is also found written
 * "997 107 023" or "997107023". Words must start where a word starts.
 */
export function termPattern(term) {
  const esc = (c) => c.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const runs = term.match(/[\p{L}\p{N}]+/gu);
  if (!runs) return null;
  const body = /\p{N}/u.test(term)
    ? [...runs.join('')].map(esc).join('[^\\p{L}\\p{N}]{0,3}')
    : runs.map(esc).join('[^\\p{L}\\p{N}]+');
  return new RegExp(`(?<![\\p{L}\\p{N}])${body}`, 'iu');
}

class Pdf {
  constructor(doc) {
    this.doc = doc;
    this.count = doc.getPageCount();
  }

  text(no) {
    const page = this.doc.getPage(no - 1);
    try {
      return tidy(page.getText());
    } finally {
      page.close();
    }
  }

  /** Page [no] as a base64 JPEG. */
  async image(no) {
    const scanned = this.text(no).length < 200;
    const side = scanned ? SCAN_SIDE : SIDE;
    const page = this.doc.getPage(no - 1);
    try {
      const { originalWidth: w, originalHeight: h } = page.getOriginalSize();
      const out = await page.render({
        scale: side / Math.max(w, h, 1),
        render: ({ data, width, height }) =>
          sharp(data, { raw: { width, height, channels: 4 } })
            .flatten({ background: '#ffffff' })
            .jpeg({ quality: 85 })
            .toBuffer(),
      });
      return Buffer.from(out.data).toString('base64');
    } finally {
      page.close();
    }
  }

  /** Pages with any of [terms]: { hits: [{ page, near }], more, noText }. */
  find(terms) {
    const patterns = terms.map(termPattern).filter(Boolean);
    const hits = [];
    let more = false;
    let noText = 0;
    for (let no = 1; no <= this.count; no++) {
      const text = this.text(no);
      if (text.length < 20) noText++;
      const m = patterns.map((p) => p.exec(text)).find(Boolean);
      if (!m) continue;
      if (hits.length === MAX_HITS) {
        more = true;
        break;
      }
      hits.push({
        page: no,
        near: text
          .slice(Math.max(0, m.index - 60), m.index + m[0].length + 60)
          .replace(/\s+/g, ' ')
          .trim(),
      });
    }
    return { hits, more, noText };
  }

  close() {
    this.doc.destroy();
  }
}

/** A document that is one picture. */
class Picture {
  count = 1;
  constructor(bytes) {
    this.bytes = bytes;
  }
  text() {
    return '';
  }
  image() {
    return lightPhoto(this.bytes);
  }
  find() {
    return { hits: [], more: false, noText: 1 };
  }
  close() {}
}

/** Opens [bytes]. Throws if it is neither a PDF nor a picture. */
export async function openDocument(bytes) {
  if (bytes.subarray(0, 1024).includes('%PDF-')) {
    return new Pdf(await (await pdfium()).loadDocument(bytes));
  }
  await sharp(bytes).metadata();
  return new Picture(bytes);
}

/**
 * One page of an own document as a picture, for the app to show it: for
 * { url, page }, { image, count }. No AI is asked.
 */
export async function viewPage({ url, page } = {}, load) {
  const doc = await load(url);
  try {
    if (!Number.isInteger(page) || page < 1 || page > doc.count) {
      throw new Error('no such page');
    }
    return { image: await doc.image(page), count: doc.count };
  } finally {
    doc.close();
  }
}

/** A loader of [uid]'s documents: URL in, an open document out. */
export function documentLoader(uid, bucket, get = fetch) {
  return async (url) => {
    if (!isOwnPhoto(url, uid, bucket)) throw new Error('not an own document');
    const r = await get(url, {
      redirect: 'error',
      signal: AbortSignal.timeout(60_000),
    });
    if (!r.ok) throw new Error(`document: ${r.status}`);
    if (Number(r.headers.get('content-length') ?? 0) > MAX_BYTES) {
      throw new Error('document too large');
    }
    return openDocument(Buffer.from(await r.arrayBuffer()));
  };
}
