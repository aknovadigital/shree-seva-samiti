const A = (m: string, actions: string) => actions.split(' ').map(a => `${m}.${a}`);
const MODULES: Record<string, string> = {
  yatra: 'view create edit publish export backup', booking: 'view create edit approve cancel export print', passenger: 'view edit export', medical: 'view edit', document: 'view create',
  payment: 'view create approve cancel transfer export print', refund: 'view create approve refund export', railway: 'view edit assign publish export', hotel: 'view edit assign publish export', bus: 'view edit assign publish export',
  food: 'view edit export', volunteer: 'view assign export', attendance: 'view create edit export', card: 'view print', announcement: 'view create publish export', emergency: 'view edit assign export', support: 'view edit export',
  vendor: 'view edit sensitive export', expense: 'view create approve export', report: 'view export', gallery: 'view edit export', website: 'view edit', staff: 'view edit export', audit: 'view export', settings: 'view edit sensitive', demo: 'view edit',
};
export const allPermissions = Object.entries(MODULES).flatMap(([m, a]) => A(m, a));
const all = (...m: string[]) => m.flatMap(x => A(x, MODULES[x]));
const view = (...m: string[]) => m.map(x => `${x}.view`);
const field = ['attendance.create', 'expense.create'];
export const ROLES: Record<string, { name: string; permissions: string[] }> = {
  super_admin: { name: 'Super Admin', permissions: allPermissions },
  org_admin: { name: 'Organisation Admin', permissions: allPermissions.filter(p => !['settings.sensitive', 'yatra.backup', 'website.view', 'website.edit'].includes(p)) },
  yatra_manager: { name: 'Yatra Manager', permissions: [...all('yatra', 'booking', 'passenger', 'medical', 'railway', 'hotel', 'bus', 'food', 'volunteer', 'attendance', 'card', 'announcement', 'emergency', 'support', 'report', 'gallery', 'demo'), ...view('payment', 'expense', 'vendor', 'document', 'refund'), 'payment.print', 'expense.create'] },
  booking_staff: { name: 'Booking Staff', permissions: [...A('booking', 'view create edit approve cancel print export'), 'passenger.view', 'passenger.edit', 'payment.view', 'payment.create', 'payment.print', 'refund.create', 'yatra.view', 'card.view', 'card.print', 'support.view', 'support.edit', 'document.view', 'document.create'] },
  accountant: { name: 'Accountant', permissions: [...all('payment', 'refund', 'vendor', 'expense', 'report'), 'booking.view', 'yatra.view'] },
  railway_coordinator: { name: 'Railway Coordinator', permissions: [...all('railway'), ...view('yatra', 'passenger', 'attendance', 'report'), 'report.export'] },
  hotel_coordinator: { name: 'Hotel Coordinator', permissions: [...all('hotel'), ...view('yatra', 'passenger', 'attendance', 'report'), 'report.export'] },
  bus_coordinator: { name: 'Bus Coordinator', permissions: [...all('bus'), ...view('yatra', 'passenger', 'attendance', 'report'), 'report.export'] },
  volunteer_coordinator: { name: 'Volunteer Coordinator', permissions: [...all('volunteer', 'announcement'), ...view('yatra', 'attendance', 'emergency')] },
  coach_incharge: { name: 'Coach Incharge', permissions: field }, bus_incharge: { name: 'Bus Incharge', permissions: field }, hotel_incharge: { name: 'Hotel Incharge', permissions: field },
  food_coordinator: { name: 'Food Coordinator', permissions: [...all('food'), 'yatra.view', 'expense.create'] }, medical_coordinator: { name: 'Medical Coordinator', permissions: [...all('medical', 'emergency'), 'passenger.view', 'yatra.view'] },
  volunteer: { name: 'General Volunteer', permissions: field }, yatri: { name: 'Yatri', permissions: [] },
};
// Roles that may download reports may download the features they can see. Each login can still be limited.
for (const r of Object.values(ROLES)) if (r.permissions.includes('report.export')) r.permissions = [...new Set([...r.permissions, ...r.permissions.filter(p => p.endsWith('.view')).map(p => p.replace('.view', '.export')).filter(p => allPermissions.includes(p))])];
// A backup holds everything about a yatra. Only the Super Admin has it until it is switched on for another login.
for (const [k, r] of Object.entries(ROLES)) if (k !== 'super_admin') r.permissions = r.permissions.filter(p => p !== 'yatra.backup');
