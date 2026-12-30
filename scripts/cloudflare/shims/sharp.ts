// The few picture steps the server uses. Both websites already make a photo smaller before sending it, so only small pictures arrive here.
import { Buffer } from 'node:buffer'; import { PhotonImage, SamplingFilter, resize, rotate, fliph } from '@cf-wasm/photon/workerd'; import { bad } from '../../../services/development-backend/src/core.ts';
const kind = (b: Uint8Array) => b[0] === 0xff && b[1] === 0xd8 ? 'jpeg' : b[0] === 0x89 && b[1] === 0x50 ? 'png' : b[0] === 0x52 && b[8] === 0x57 ? 'webp' : undefined;
/** Size and direction, read from the start of the file without opening the whole picture. */
export function look(b: Buffer) { const format = kind(b); let width = 0, height = 0, turn = 1;
  if (format === 'png') { width = b.readUInt32BE(16); height = b.readUInt32BE(20); }
  if (format === 'webp') { const t = b.toString('latin1', 12, 16); if (t === 'VP8X') { width = 1 + b.readUIntLE(24, 3); height = 1 + b.readUIntLE(27, 3); } else if (t === 'VP8 ') { width = b.readUInt16LE(26) & 0x3fff; height = b.readUInt16LE(28) & 0x3fff; } else { const v = b.readUInt32LE(21); width = 1 + (v & 0x3fff); height = 1 + ((v >> 14) & 0x3fff); } }
  if (format === 'jpeg') for (let p = 2; p + 9 < b.length && b[p] === 0xff;) { const m = b[p + 1], l = b.readUInt16BE(p + 2); if (m >= 0xc0 && m <= 0xcf && ![0xc4, 0xc8, 0xcc].includes(m)) { height = b.readUInt16BE(p + 5); width = b.readUInt16BE(p + 7); break; } if (m === 0xe1 && b.toString('latin1', p + 4, p + 8) === 'Exif') { const t = p + 10, le = b[t] === 0x49, u16 = (o: number) => le ? b.readUInt16LE(o) : b.readUInt16BE(o), u32 = (o: number) => le ? b.readUInt32LE(o) : b.readUInt32BE(o), d = t + u32(t + 4); if (d + 2 < b.length) for (let i = 0, n = u16(d); i < n && d + 14 + i * 12 <= b.length; i++) if (u16(d + 2 + i * 12) === 0x112) turn = u16(d + 10 + i * 12); } p += 2 + l; }
  return { format, width, height, orientation: turn }; }
export default function sharp(input: Uint8Array) {
  const buf = Buffer.from(input.buffer, input.byteOffset, input.byteLength); let max: [number, number] | undefined, quality = 85;
  const o = { rotate: () => o, flatten: () => o, resize(w: number, h: number) { max = [w, h]; return o; }, jpeg(q: any) { quality = q?.quality ?? 85; return o; }, async metadata() { const m = look(buf); if (!m.format || !m.width) throw new Error('Not a picture'); return m; },
    async toBuffer() { const m = await o.metadata(); if (m.width * m.height > 12e6) throw bad('This photo is too large. Choose one below 12 megapixels.');
      let img = PhotonImage.new_from_byteslice(buf); const swap = (n: PhotonImage) => { img.free(); img = n; }; try { const side = m.orientation >= 5, [w, h] = side ? [m.height, m.width] : [m.width, m.height], k = max ? Math.min(1, max[0] / w, max[1] / h) : 1; if (k < 1) swap(resize(img, Math.max(1, Math.round(m.width * k)), Math.max(1, Math.round(m.height * k)), SamplingFilter.Lanczos3));
        const deg = ({ 3: 180, 4: 180, 5: 90, 6: 90, 7: 270, 8: 270 } as Record<number, number>)[m.orientation]; if (deg) swap(rotate(img, deg)); if ([2, 4, 5, 7].includes(m.orientation)) fliph(img); return Buffer.from(img.get_bytes_jpeg(quality)); } finally { img.free(); } } };
  return o;
}
