import { QueryClient, useMutation, useQuery, useQueryClient } from '@tanstack/react-query'; import { BASE } from './base'; import { t } from './i18n';
export type Row = Record<string, any>;
export const qc = new QueryClient({ defaultOptions: { queries: { staleTime: 10000, retry: (n, e: any) => n < 2 && !(e.status >= 400 && e.status < 500) } } });
// Its own key: the admin panel is on the same address and has a separate login.
const KEY = 'sss.yatri.token';
export const token = { get: () => localStorage.getItem(KEY), set: (v: string | null) => v ? localStorage.setItem(KEY, v) : localStorage.removeItem(KEY) };
export class ApiError extends Error { constructor(public status: number, public code: string, m: string) { super(m); } }
export async function api<T = any>(path: string, o: { method?: string; body?: any; form?: FormData } = {}): Promise<T> {
  let r: Response;
  try { r = await fetch(BASE + 'api' + path, { method: o.method ?? (o.body || o.form ? 'POST' : 'GET'), headers: { ...(token.get() ? { authorization: `Bearer ${token.get()}` } : {}), ...(o.body ? { 'content-type': 'application/json' } : {}) }, body: o.form ?? (o.body ? JSON.stringify(o.body) : undefined) }); }
  catch { throw new ApiError(0, 'NETWORK', t('No internet connection. Please try again.')); }
  if (!r.ok) { const e = await r.json().catch(() => ({})); if (r.status === 401 && token.get() && !path.startsWith('/demo/')) { token.set(null); location.assign(BASE + 'login?next=' + encodeURIComponent(location.pathname.slice(BASE.length - 1))); } throw new ApiError(r.status, e.error ?? 'ERROR', t(e.message ?? 'Something went wrong. Please try again.')); }
  return r.headers.get('content-type')?.includes('json') ? r.json() : (r.blob() as any);
}
export const useApi = <T = any>(path: string | null, every?: number) => useQuery<T>({ queryKey: [path], queryFn: () => api<T>(path!), enabled: !!path, refetchInterval: every });
export function useAct<V = void>(fn: (v: V) => Promise<any>, done?: (r: any) => void) { const q = useQueryClient(); return useMutation<any, Error, V>({ mutationFn: fn, onSuccess: async r => { await q.invalidateQueries(); done?.(r); } }); }
export const upload = (path: string, f: Blob, name: string, extra: Record<string, string> = {}) => { const d = new FormData(); d.set('file', f, name); for (const k in extra) d.set(k, extra[k]); return api(path, { form: d }); };
/** Opens or saves a PDF or picture that needs the login. The tab opens at once, so phones do not block it. */
export async function openFile(path: string) { const w = window.open('', '_blank'); try { const u = URL.createObjectURL(await api<Blob>(path)); if (w) w.location.href = u; else location.href = u; setTimeout(() => URL.revokeObjectURL(u), 120000); } catch (e: any) { w?.close(); alert(e.message); } }
