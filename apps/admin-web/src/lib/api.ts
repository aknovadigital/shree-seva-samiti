import { useEffect, useRef, useState } from 'react';
import { QueryClient, useMutation, useQuery, useQueryClient, type UseQueryOptions } from '@tanstack/react-query';
import { toast } from 'sonner'; import { ADMIN, BASE } from './base'; import { shrinkPhotos } from './shrink';
export type Row = Record<string, any>;
export const qc = new QueryClient({ defaultOptions: { queries: { staleTime: 15000, retry: (n, e: any) => n < 2 && !(e.status < 500) } } });
export const token = { get: () => localStorage.getItem('sss.token'), set: (t: string | null) => t ? localStorage.setItem('sss.token', t) : localStorage.removeItem('sss.token') };
export class ApiError extends Error { constructor(public status: number, public code: string, m: string) { super(m); } }
export async function api<T = any>(path: string, o: { method?: string; body?: any; form?: FormData } = {}): Promise<T> {
  if (o.form) await shrinkPhotos(o.form); let r: Response; try { r = await fetch(BASE + 'api' + path, { method: o.method ?? (o.body || o.form ? 'POST' : 'GET'), headers: { authorization: `Bearer ${token.get() ?? ''}`, ...(o.body ? { 'content-type': 'application/json' } : {}) }, body: o.form ?? (o.body ? JSON.stringify(o.body) : undefined) }); }
  catch { throw new ApiError(0, 'NETWORK', 'Cannot reach the server. Check that it is running.'); }
  if (!r.ok) { const e = await r.json().catch(() => ({})); if (r.status === 401 && token.get() && !path.startsWith('/demo/login')) { token.set(null); location.assign(ADMIN + 'login'); } throw new ApiError(r.status, e.error ?? 'ERROR', e.message ?? 'Something went wrong'); }
  return r.headers.get('content-type')?.includes('json') ? r.json() : (r.blob() as any);
}
export const useApi = <T = any>(path: string | null, o: Partial<UseQueryOptions<T>> = {}) => useQuery<T>({ queryKey: [path], queryFn: () => api<T>(path!), enabled: !!path, ...o } as any);
/** Runs a change, shows the result, refreshes what is on screen. */
/** Form values taken from the server. A live update never overwrites what the person is typing; call the third item after saving. */
export function useDraft<T>(make: () => T | undefined, deps: unknown[], first: T) {
  const typing = useRef(false), [v, setV] = useState<T>(first);
  useEffect(() => { if (typing.current) return; const n = make(); if (n !== undefined) setV(n); }, deps);
  return [v, (n: T) => { typing.current = true; setV(n); }, () => { typing.current = false; }] as const;
}
export function useAct<V = any>(fn: (v: V) => Promise<any>, msg?: string | ((r: any) => string), done?: (r: any) => void) { const q = useQueryClient(); return useMutation({ mutationFn: fn, onSuccess: r => { if (msg) toast.success(typeof msg === 'string' ? msg : msg(r)); void q.invalidateQueries(); done?.(r); }, onError: (e: Error) => toast.error(e.message) }); }
export async function openFile(path: string, name?: string) { try { const b = await api<Blob>(path), u = URL.createObjectURL(b); if (name) { const a = document.createElement('a'); a.href = u; a.download = name; a.click(); } else window.open(u, '_blank'); setTimeout(() => URL.revokeObjectURL(u), 60000); } catch (e: any) { toast.error(e.message); } }

const WATCH: Record<string, string[]> = { bookings: ['bookings', 'list/', 'passengers', 'dashboard', 'waiting'], payments: ['payments', 'list/', 'bookings', 'refunds', 'accounts', 'dashboard'], allocations: ['alloc', 'train', 'coach', 'hotel', 'bus', 'trip', 'list/'], attendance: ['attendance', 'control-room'], emergency: ['emergenc', 'control-room'], announcements: ['announcements'], live: ['live', 'control-room', 'demo', 'attendance'], dashboard: ['dashboard'], control: ['demo'], access: ['/'], cards: ['bookings'], jobs: ['jobs'] };
/** Server pushes topic names; reconnects with backoff. */
export function connect(onState: (up: boolean) => void) {
  let stop = false, wait = 1000; const ctl = new AbortController();
  (async () => { while (!stop) { try { const r = await fetch(BASE + 'api/events', { headers: { authorization: `Bearer ${token.get()}` }, signal: ctl.signal }); if (!r.ok || !r.body) throw 0; onState(true); wait = 1000; void qc.invalidateQueries(); const rd = r.body.pipeThrough(new TextDecoderStream()).getReader(); for (;;) { const { value, done } = await rd.read(); if (done) break; for (const m of value.matchAll(/data: (.+)/g)) for (const t of m[1].split(',')) { const keys = WATCH[t] ?? (['ping', 'hello'].includes(t) ? [] : [t]); if (keys.length) void qc.invalidateQueries({ predicate: q => keys.some(k => String(q.queryKey[0]).includes(k)) }); } } } catch { /* retry below */ } if (stop) return; onState(false); await new Promise(r => setTimeout(r, wait)); wait = Math.min(wait * 2, 15000); } })();
  return () => { stop = true; ctl.abort(); };
}
