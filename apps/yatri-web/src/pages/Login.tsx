import { useState } from 'react'; import { Navigate, useNavigate, useSearchParams } from 'react-router'; import { api, qc, token, useApi, type Row } from '@/lib/api'; import { t } from '@/lib/i18n'; import { Btn, Field, Note, Page } from '@/ui';
export function Login() {
  const [p] = useSearchParams(), want = p.get('next') ?? '', next = /^\/(?!\/)/.test(want) ? want : '/my', nav = useNavigate(), h = useApi<Row>('/health'), [phone, setPhone] = useState(''), [sent, setSent] = useState(false), [otp, setOtp] = useState(''), [err, setErr] = useState(''), [busy, setBusy] = useState(false);
  if (token.get() && !busy) return <Navigate to={next} replace />;
  const go = async () => { setErr(''); if (phone.length !== 10) return setErr(t('Enter a 10-digit mobile number')); if (!sent) return setSent(true); if (otp.length !== 6) return setErr(t('Enter the 6 digit code')); setBusy(true);
    try { const r = await api('/demo/login', { body: { phone, otp, device: 'website' } }); token.set(r.token); const me = await api('/me'); if (me.is_staff) { token.set(null); throw new Error(t('This number belongs to an office login. Use Office login at the bottom of the page.')); } qc.clear(); nav(next, { replace: true }); } catch (e: any) { token.set(null); setErr(e.message); setBusy(false); } };
  return <Page title={t('Log in with your mobile number')}><form className="space-y-5 max-w-md" onSubmit={e => { e.preventDefault(); void go(); }}>
    <p className="text-soft">{t('Use the same number every time, so you can see your forms again.')}</p>
    {h.data && !h.data.demo && <Note>{t('Login is not set up yet')}</Note>}
    <Field label={t('Mobile number')} type="tel" inputMode="numeric" autoComplete="tel-national" autoFocus value={phone} onChange={e => { setPhone(e.target.value.replace(/\D/g, '').replace(/^(91|0)(?=\d{10})/, '').slice(0, 10)); setSent(false); }} error={!sent ? err : ''} />
    {sent && <><Field label={t('6 digit code')} inputMode="numeric" autoComplete="one-time-code" autoFocus value={otp} onChange={e => setOtp(e.target.value.replace(/\D/g, '').slice(0, 6))} error={err} /><Note>{h.data?.code_hint ? t('Practice website: the code is {c}. No SMS is sent.', { c: h.data.code_hint }) : t('Practice website: ask the office for the code. No SMS is sent.')}</Note></>}
    <Btn type="submit" busy={busy} className="w-full">{sent ? t('Log in') : t('Continue')}</Btn></form></Page>;
}
