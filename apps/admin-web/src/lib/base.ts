// Address of the website and of this panel, which is always its /admin folder. On GitHub Pages both are one folder lower.
export const ADMIN: string = (import.meta as any).env.BASE_URL;
export const BASE = ADMIN.replace(/admin\/$/, '');
