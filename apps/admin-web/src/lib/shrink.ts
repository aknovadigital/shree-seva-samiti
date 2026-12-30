/** Makes large photos smaller before they are sent. Sending is then quick, and the server has less to do. Other files stay as they are. */
export async function shrinkPhotos(form: FormData, max = 2000) {
  for (const [k, f] of [...form.entries()]) { if (!(f instanceof File) || !/^image\/(jpeg|png|webp)$/.test(f.type)) continue;
    let img: ImageBitmap; try { img = await createImageBitmap(f); } catch { continue; } // The server explains what is wrong with the file.
    const by = Math.min(1, max / Math.max(img.width, img.height)); if (by === 1 && f.size < 1.5e6) { img.close(); continue; }
    const c = document.createElement('canvas'); c.width = Math.round(img.width * by); c.height = Math.round(img.height * by); const g = c.getContext('2d')!; g.fillStyle = '#fff'; g.fillRect(0, 0, c.width, c.height); g.imageSmoothingQuality = 'high'; g.drawImage(img, 0, 0, c.width, c.height); img.close();
    const b = await new Promise<Blob | null>(r => c.toBlob(r, 'image/jpeg', .88)); if (b) form.set(k, new File([b], f.name.replace(/\.\w+$/, '') + '.jpg', { type: 'image/jpeg' })); }
  return form;
}
