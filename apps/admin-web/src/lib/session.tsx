import { createContext, useContext, useEffect, useState, type ReactNode } from 'react'; import { connect, token, useApi, type Row } from './api';
interface S { me: Row; can: (p: string) => boolean; meta: Row; yatra: string; setYatra: (y: string) => void; yatras: Row[]; up: boolean; seen: number }
const Ctx = createContext<S>(null as any); export const useSession = () => useContext(Ctx);
export function SessionProvider({ children, fallback }: { children: ReactNode; fallback: (e?: Error) => ReactNode }) {
  const me = useApi('/me'), meta = useApi('/meta', { staleTime: Infinity }), pub = useApi<Row[]>('/public/yatras'), all = useApi<Row>(me.data?.permissions?.includes('yatra.view') ? '/list/yatras?size=100' : null); const [y, set] = useState(localStorage.getItem('sss.yatra') ?? ''), [up, setUp] = useState(true), [seen, setSeen] = useState(Date.now());
  useEffect(() => token.get() ? connect(b => { setUp(b); if (b) setSeen(Date.now()); }) : undefined, []);
  if (me.error || meta.error) return fallback((me.error ?? meta.error)!); if (!me.data || !meta.data || !pub.data) return fallback();
  const yatras = all.data?.rows ?? pub.data, yatra = yatras.some((x: Row) => x.id === y) ? y : (yatras.find((x: Row) => x.code === 'VAC27') ?? yatras[0])?.id ?? '', perms = new Set(me.data.permissions);
  return <Ctx.Provider value={{ me: me.data, can: p => perms.has(p), meta: meta.data, yatra, setYatra: v => { localStorage.setItem('sss.yatra', v); set(v); }, yatras, up, seen }}>{children}</Ctx.Provider>;
}
