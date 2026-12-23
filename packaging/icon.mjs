import fs from 'node:fs';
import sharp from 'sharp';
import pngToIco from 'png-to-ico';
import { rcedit } from 'rcedit';

const sizes = [16, 20, 24, 32, 40, 48, 64, 128, 256];
const images = await Promise.all(sizes.map(size =>
  sharp(fs.readFileSync(new URL('../offcut.svg', import.meta.url))).resize(size).png().toBuffer()
));
const ico = await pngToIco(images);
fs.writeFileSync(new URL('Offcut.ico', import.meta.url), ico);
const path = process.argv[2];
if (path) await rcedit(path, {
  icon: import.meta.dirname + '/Offcut.ico',
  'version-string': {
    FileDescription: 'Offcut',
    ProductName: 'Offcut',
    InternalName: 'Offcut',
    OriginalFilename: 'Offcut.exe',
  },
});
