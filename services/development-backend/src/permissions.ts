const A = (m: string, actions: string) => actions.split(' ').map(a => `${m}.${a}`);
const MODULES: Record<string, string> = {
  yatra: 'view create edit publish', booking: 'view create edit approve cancel export print', passenger: 'view edit export', medical: 'view edit', document: 'view create',
  payment: 'view create approve cancel export', refund: 'view create approve refund', railway: 'view edit assign publish', hotel: 'view edit assign publish', bus: 'view edit assign publish',
  food: 'view edit', volunteer: 'view assign', attendance: 'view create edit', card: 'view print', announcement: 'view create publish', emergency: 'view edit assign', support: 'view edit',
  vendor: 'view edit sensitive', expense: 'view create approve', report: 'view export', gallery: 'view edit', staff: 'view edit', audit: 'view', settings: 'view edit sensitive', demo: 'view edit',
};
export const allPermissions = Object.entries(MODULES).flatMap(([m, a]) => A(m, a));
const all = (...m: string[]) => m.flatMap(x => A(x, MODULES[x]));
const view = (...m: string[]) => m.map(x => `${x}.view`);
const field = ['attendance.create', 'expense.create'];
export const ROLES: Record<string, { name: string; permissions: string[] }> = {
  super_admin: { name: 'Super Admin', permissions: allPermissions },
  org_admin: { name: 'Organisation Admin', permissions: allPermissions.filter(p => p !== 'settings.sensitive') },
  yatra_manager: { name: 'Yatra Manager', permissions: [...all('yatra', 'booking', 'passenger', 'medical', 'railway', 'hotel', 'bus', 'food', 'volunteer', 'attendance', 'card', 'announcement', 'emergency', 'support', 'report', 'gallery', 'demo'), ...view('payment', 'expense', 'vendor', 'document', 'refund'), 'expense.create'] },
  booking_staff: { name: 'Booking Staff', permissions: [...A('booking', 'view create edit approve cancel print export'), 'passenger.view', 'passenger.edit', 'payment.view', 'payment.create', 'refund.create', 'yatra.view', 'card.view', 'card.print', 'support.view', 'support.edit', 'document.view', 'document.create'] },
  accountant: { name: 'Accountant', permissions: [...all('payment', 'refund', 'vendor', 'expense', 'report'), 'booking.view', 'yatra.view'] },
  railway_coordinator: { name: 'Railway Coordinator', permissions: [...all('railway'), ...view('yatra', 'passenger', 'attendance', 'report'), 'report.export'] },
  hotel_coordinator: { name: 'Hotel Coordinator', permissions: [...all('hotel'), ...view('yatra', 'passenger', 'attendance', 'report'), 'report.export'] },
  bus_coordinator: { name: 'Bus Coordinator', permissions: [...all('bus'), ...view('yatra', 'passenger', 'attendance', 'report'), 'report.export'] },
  volunteer_coordinator: { name: 'Volunteer Coordinator', permissions: [...all('volunteer', 'announcement'), ...view('yatra', 'attendance', 'emergency')] },
  coach_incharge: { name: 'Coach Incharge', permissions: field }, bus_incharge: { name: 'Bus Incharge', permissions: field }, hotel_incharge: { name: 'Hotel Incharge', permissions: field },
  food_coordinator: { name: 'Food Coordinator', permissions: [...all('food'), 'yatra.view', 'expense.create'] }, medical_coordinator: { name: 'Medical Coordinator', permissions: [...all('medical', 'emergency'), 'passenger.view', 'yatra.view'] },
  volunteer: { name: 'General Volunteer', permissions: field }, yatri: { name: 'Yatri', permissions: [] },
};
