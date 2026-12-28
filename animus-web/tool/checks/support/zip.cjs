// Zips for the checks that open a workspace from Start.
const {crc32, deflateRawSync} = require('zlib');

/** A zip of [files], a map of paths to objects. */
function zipOf(files) {
  const parts = [], index = [];
  let at = 0;
  for (const [name, json] of Object.entries(files)) {
    const path = Buffer.from(name), text = Buffer.from(`${JSON.stringify(json, null, 2)}\n`), data = deflateRawSync(text);
    const head = Buffer.alloc(26);
    head.writeUInt16LE(20, 0);
    head.writeUInt16LE(8, 4);
    head.writeUInt32LE(crc32(text), 10);
    head.writeUInt32LE(data.length, 14);
    head.writeUInt32LE(text.length, 18);
    head.writeUInt16LE(path.length, 22);
    parts.push(Buffer.from('PK\x03\x04', 'latin1'), head, path, data);
    const more = Buffer.alloc(14);
    more.writeUInt32LE(at, 10);
    index.push(Buffer.from('PK\x01\x02\x14\x00', 'latin1'), head, more, path);
    at += 30 + path.length + data.length;
  }
  const list = Buffer.concat(index), end = Buffer.alloc(18), count = Object.keys(files).length;
  end.writeUInt16LE(count, 4);
  end.writeUInt16LE(count, 6);
  end.writeUInt32LE(list.length, 8);
  end.writeUInt32LE(at, 12);
  return Buffer.concat([...parts, list, Buffer.from('PK\x05\x06', 'latin1'), end]);
}

/** Opens [files] from Start, as somebody does with an exported zip. */
async function openZip(page, files) {
  await page.locator('#loading').waitFor({state: 'detached'});
  const chooser = page.waitForEvent('filechooser');
  await page.getByRole('button', {name: 'Open zip', exact: true}).click();
  await (await chooser).setFiles({name: 'Town.zip', mimeType: 'application/zip', buffer: zipOf(files)});
  await page.waitForFunction(() => /^#\/workspace\//.test(location.hash));
}

module.exports = {zipOf, openZip};
