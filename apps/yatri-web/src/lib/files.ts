// Photos chosen in an unfinished form stay on this phone, because phones often reload the page after the camera closes.
import { t } from './i18n';
const open = () => new Promise<IDBDatabase>((ok, no) => { const r = indexedDB.open('sss-form', 1); r.onupgradeneeded = () => r.result.createObjectStore('files'); r.onsuccess = () => ok(r.result); r.onerror = () => no(r.error); });
const run = async <T>(mode: IDBTransactionMode, f: (s: IDBObjectStore) => IDBRequest<T>) => { const db = await open(); try { return await new Promise<T>((ok, no) => { const x = db.transaction('files', mode), r = f(x.objectStore('files')); x.oncomplete = () => ok(r.result); x.onabort = x.onerror = () => no(x.error); }); } finally { db.close(); } };
export type Kept = { name: string; type: string; data: ArrayBuffer };
export const keep = (k: string, f: Kept) => run('readwrite', s => s.put(f, k));
export const drop = (k: string) => run('readwrite', s => s.delete(k));
export const load = (k: string) => run<Kept | undefined>('readonly', s => s.get(k));
export const keys = async (prefix: string) => (await run('readonly', s => s.getAllKeys())).map(String).filter(k => k.startsWith(prefix)).sort();
export const wipe = () => run('readwrite', s => s.clear()).catch(() => {});
export const blob = (k: Kept) => new Blob([k.data], { type: k.type });
/** Makes a phone photo small enough for a slow connection. A PDF stays as it is. */
export async function shrink(f: File, max = 1600): Promise<Kept> {
  if (f.type === 'application/pdf') { if (f.size > 8e6) throw new Error(t('This PDF is too big. Choose one below 8 MB.')); return { name: f.name, type: f.type, data: await f.arrayBuffer() }; }
  const u = URL.createObjectURL(f);
  try { const img = new Image(); img.src = u; await img.decode(); const k = Math.min(1, max / Math.max(img.naturalWidth, img.naturalHeight)), c = document.createElement('canvas'); c.width = Math.round(img.naturalWidth * k); c.height = Math.round(img.naturalHeight * k); const g = c.getContext('2d')!; g.fillStyle = '#fff'; g.fillRect(0, 0, c.width, c.height); g.drawImage(img, 0, 0, c.width, c.height);
    if (Math.min(c.width, c.height) < 200) throw new Error('small'); const b = await new Promise<Blob | null>(ok => c.toBlob(ok, 'image/jpeg', .85)); if (!b) throw new Error('read'); return { name: f.name.replace(/\.\w+$/, '') + '.jpg', type: 'image/jpeg', data: await b.arrayBuffer() }; }
  catch (e: any) { throw new Error(e.message === 'small' ? t('This photo is too small. Please choose a clearer one.') : t('This file is not a photo we can read. Use a JPG or PNG picture.')); } finally { URL.revokeObjectURL(u); }
}
