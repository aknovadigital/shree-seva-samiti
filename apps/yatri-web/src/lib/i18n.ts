import { useSyncExternalStore } from 'react'; import { phrases } from './phrases';
export type Lang = 'gu' | 'hi' | 'en';
export const LANGS: [Lang, string][] = [['gu', 'ગુજરાતી'], ['hi', 'हिन्दी'], ['en', 'English']];
const saved = localStorage.getItem('sss.lang') as Lang | null; let lang: Lang = saved && LANGS.some(l => l[0] === saved) ? saved : 'gu'; const subs = new Set<() => void>();
const apply = () => { document.documentElement.lang = lang; }; apply();
export const setLang = (l: Lang) => { lang = l; localStorage.setItem('sss.lang', l); apply(); subs.forEach(f => f()); };
export const useLang = () => useSyncExternalStore(f => { subs.add(f); return () => { subs.delete(f); }; }, () => lang);
export const chosen = () => !!localStorage.getItem('sss.lang');
/** A phrase in the chosen language. `{x}` is filled from `v`. */
export function t(s: string, v?: Record<string, string | number>) { let r = lang === 'en' ? s : phrases[s]?.[lang === 'gu' ? 0 : 1] ?? s; if (v) for (const k in v) r = r.replace(`{${k}}`, String(v[k])); return r; }
/** Marks a phrase that is translated later, when it is shown. */
export const tx = (s: string) => s;
/** Names typed in the office, such as "Surat". Unknown names stay as typed. */
export const tn = (s?: string | null) => (s ?? '').split(': ').map(x => t(x)).join(': ');
/** Text kept in three languages on the server. */
export const tr = (o: any, k: string): string => (lang === 'en' ? '' : o?.[`${k}_${lang}`]) || tn(o?.[k]);
const loc = () => `${lang}-IN-u-nu-latn`;
export const inr = (p: number) => '₹' + (p / 100).toLocaleString('en-IN', { maximumFractionDigits: 2 });
export const day = (d?: string | null, o: Intl.DateTimeFormatOptions = { day: 'numeric', month: 'short', year: 'numeric' }) => d ? new Intl.DateTimeFormat(loc(), { timeZone: 'Asia/Kolkata', ...o }).format(new Date(d.length === 10 ? d + 'T00:00:00+05:30' : d)) : '';
export const dayTime = (d?: string | null) => day(d, { day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit' });
export const months = () => Array.from({ length: 12 }, (_, i) => new Intl.DateTimeFormat(loc(), { month: 'long' }).format(new Date(2027, i, 15)));
