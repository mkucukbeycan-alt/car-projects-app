// Makes small PDFs for the tests: pages with a line of text, or with a
// picture only, like a scanned manual.
export async function makePdf(pages) {
  const objects = [null, null]; // catalog and page list, filled in last
  const add = (head, stream) => {
    objects.push(
      stream === undefined
        ? Buffer.from(head)
        : Buffer.concat([
            Buffer.from(`<< ${head} /Length ${stream.length} >>\nstream\n`),
            stream,
            Buffer.from('\nendstream'),
          ]),
    );
    return objects.length;
  };
  const font = add('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>');
  const kids = pages.map((p) => {
    let use = `/Font << /F ${font} 0 R >>`;
    let draw = `BT /F 14 Tf 40 700 Td (${p.text}) Tj ET`;
    if (p.jpeg) {
      const image = add(
        `/Type /XObject /Subtype /Image /Width ${p.width} /Height ${p.height} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode`,
        p.jpeg,
      );
      use = `/XObject << /I ${image} 0 R >>`;
      draw = 'q 595 0 0 842 0 0 cm /I Do Q';
    }
    const content = add('', Buffer.from(draw));
    return add(
      `<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << ${use} >> /Contents ${content} 0 R >>`,
    );
  });
  objects[0] = Buffer.from('<< /Type /Catalog /Pages 2 0 R >>');
  objects[1] = Buffer.from(
    `<< /Type /Pages /Count ${kids.length} /Kids [${kids.map((k) => `${k} 0 R`).join(' ')}] >>`,
  );
  const parts = [Buffer.from('%PDF-1.4\n')];
  const at = [];
  let size = parts[0].length;
  objects.forEach((o, i) => {
    at.push(size);
    const b = Buffer.concat([
      Buffer.from(`${i + 1} 0 obj\n`),
      o,
      Buffer.from('\nendobj\n'),
    ]);
    parts.push(b);
    size += b.length;
  });
  parts.push(
    Buffer.from(
      `xref\n0 ${objects.length + 1}\n0000000000 65535 f \n` +
        at.map((n) => `${String(n).padStart(10, '0')} 00000 n \n`).join('') +
        `trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n${size}\n%%EOF\n`,
    ),
  );
  return Buffer.concat(parts);
}
