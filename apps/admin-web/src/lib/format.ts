import { clsx, type ClassValue } from 'clsx'; import { twMerge } from 'tailwind-merge';
export const cn = (...c: ClassValue[]) => twMerge(clsx(c));
export const inr = (p?: number | null) => p === null || p === undefined ? '' : (p < 0 ? '-' : '') + '₹' + (Math.abs(p) / 100).toLocaleString('en-IN', { minimumFractionDigits: p % 100 ? 2 : 0 });
export const short = (p: number) => { const r = Math.abs(p) / 100, s = p < 0 ? '-₹' : '₹'; return r >= 1e7 ? `${s}${(r / 1e7).toFixed(2)} Cr` : r >= 1e5 ? `${s}${(r / 1e5).toFixed(2)} L` : s + r.toLocaleString('en-IN'); };
export const num = (n?: number) => (n ?? 0).toLocaleString('en-IN');
export const date = (d?: string | null) => d ? new Date(d.length === 10 ? d + 'T00:00:00+05:30' : d).toLocaleDateString('en-IN', { day: 'numeric', month: 'short', year: 'numeric', timeZone: 'Asia/Kolkata' }) : '';
export const dateTime = (d?: string | null) => d ? new Date(d).toLocaleString('en-IN', { day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit', timeZone: 'Asia/Kolkata' }) : '';
export const nice = (s?: any) => { const t = String(s ?? '').replace(/_/g, ' '); return ({ upi: 'UPI', sms: 'SMS', sos: 'SOS', whatsapp: 'WhatsApp', android: 'Android app' } as Record<string, string>)[t] ?? t.charAt(0).toUpperCase() + t.slice(1); };
export const paise = (s: any) => Math.round(Number(String(s).replace(/[₹,\s]/g, '')) * 100);
