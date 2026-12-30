/** Synthetic demonstration data. Every person, phone number, price and vehicle here is fictional. */
import type { Db, Q, Row } from './db.ts';
import { insertMany } from './db.ts';
import { allocateBuses, allocateRooms, allocateTrain, type Berth, type Pax, type Room } from './allocate.ts';
import { ROLES, allPermissions } from './permissions.ts';

function rng(seed: number) { let a = seed; return () => { a |= 0; a = (a + 0x6d2b79f5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }
export const LAYOUT: Record<string, { berths: number; bay: string[] }> = {
  SL: { berths: 80, bay: ['LB', 'MB', 'UB', 'LB', 'MB', 'UB', 'SL', 'SU'] }, '3A': { berths: 72, bay: ['LB', 'MB', 'UB', 'LB', 'MB', 'UB', 'SL', 'SU'] },
  '3E': { berths: 81, bay: ['LB', 'MB', 'UB', 'LB', 'MB', 'UB', 'SL', 'SM', 'SU'] }, '2A': { berths: 48, bay: ['LB', 'UB', 'LB', 'UB', 'SL', 'SU'] } };
const MALE = 'Ramesh Suresh Mahesh Dinesh Bharat Kiran Jayesh Hitesh Nilesh Paresh Ashok Vinod Manish Rakesh Harish Girish Naresh Mukesh Kamlesh Prakash Arvind Pravin Chirag Ketan Vipul Sanjay Rajesh Anil Sunil Deepak Mohan Gopal Kanti Ishwar Jagdish Bhavin Dhruv Harsh Yash Parth'.split(' ');
const FEMALE = 'Savita Kokila Manjula Pushpa Jaya Hansa Rekha Bhavna Daksha Nita Gita Sita Lata Usha Asha Meena Heena Komal Kajal Pooja Sangita Ranjan Sharda Kanta Shanta Urmila Vimla Kusum Nirmala Aruna Jyoti Varsha Alka Mina Rupal Dipti Krupa Riya Diya Kavya'.split(' ');
const LAST = 'Patel Shah Desai Mehta Joshi Trivedi Pandya Modi Solanki Parmar Chauhan Rathod Vyas Dave Bhatt Gandhi Naik Tailor Prajapati Panchal Sharma Gupta Agarwal Jain Mishra Tiwari Verma Yadav Lad Kapadia'.split(' ');
const ist = (d: string, t: string) => `${d}T${t}:00+05:30`;
export const addDays = (d: string, n: number) => new Date(Date.parse(d + 'T00:00:00Z') + n * 864e5).toISOString().slice(0, 10);

export async function seed(db: Db, size: 'small' | 'large' | 'empty' = 'large') {
  const r = rng(20270428);
  const uid = () => { const h = Array.from({ length: 32 }, () => Math.floor(r() * 16).toString(16)); h[12] = '4'; h[16] = '89ab'[Math.floor(r() * 4)]; const s = h.join(''); return `${s.slice(0, 8)}-${s.slice(8, 12)}-${s.slice(12, 16)}-${s.slice(16, 20)}-${s.slice(20)}`; };
  const pick = <T,>(a: T[]) => a[Math.floor(r() * a.length)], int = (a: number, b: number) => a + Math.floor(r() * (b - a + 1));
  const shuffle = <T,>(a: T[]) => { for (let i = a.length - 1; i > 0; i--) { const j = Math.floor(r() * (i + 1)); [a[i], a[j]] = [a[j], a[i]]; } return a; };
  let phoneNo = 10000; const phone = () => `00000 ${++phoneNo}`; // no Indian mobile starts with 0, so these can never reach anyone
  const token = () => 'SSS1.' + Array.from({ length: 24 }, () => pick([...'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789'])).join('');
  const T: Record<string, Row[]> = {}; const put = (t: string, row: Row) => ((T[t] ??= []).push(row), row);
  const L = size === 'large', N = L ? { pax: 1500, fam: 400, senior: 675, coaches: 22, buses: 32 } : { pax: 300, fam: 80, senior: 135, coaches: 6, buses: 7 };

  put('organisations', { id: uid(), name: 'Shree Seva Samiti', name_hi: 'श्री सेवा समिति', name_gu: 'શ્રી સેવા સમિતિ' });
  const S = (section: string, key: string, label: string, value: any, sensitive = false) => put('organisation_settings', { key, label, value, section, sensitive });
  S('Organisation', 'org_name', 'Organisation name', 'Shree Seva Samiti'); S('Organisation', 'org_name_hi', 'Hindi name', 'श्री सेवा समिति'); S('Organisation', 'org_name_gu', 'Gujarati name', 'શ્રી સેવા સમિતિ');
  S('Organisation', 'office_address', 'Office address', 'Demo Office, Surat, Gujarat'); S('Organisation', 'office_phone', 'Office phone', '00000 10000'); S('Organisation', 'office_email', 'Email', 'office@example.org'); S('Organisation', 'website', 'Website', 'https://example.org'); S('Organisation', 'support_hours', 'Support timings', '09:00 to 20:00, all days');
  S('Bank and UPI', 'bank_details', 'Bank details', 'DEMO BANK, A/C 0000000000', true); S('Bank and UPI', 'upi_id', 'UPI ID', 'demo@example', true);
  S('Numbering', 'booking_prefix', 'Booking reference prefix', 'SSS'); S('Numbering', 'receipt_prefix', 'Receipt prefix', 'RCP');
  S('Policies', 'privacy_policy', 'Privacy policy', 'Demonstration policy: we collect only the details needed to run the yatra. Medical notes and identity documents are visible only to authorised staff.'); S('Policies', 'terms', 'Terms and conditions', 'Demonstration terms. All prices, dates and services shown are fictional.'); S('Policies', 'required_documents', 'Required documents', 'Any one photo identity document. Aadhaar is not mandatory.'); S('Policies', 'hold_minutes', 'Seat hold time (minutes)', 15);
  S('Allocation', 'alloc_family', 'Priority: keep families together', 10); S('Allocation', 'alloc_lower', 'Priority: lower berth for seniors', 8); S('Allocation', 'alloc_preference', 'Priority: personal berth choice', 3); S('Allocation', 'room_sharing', 'Allow room sharing between families', true); S('Allocation', 'meal_attendance', 'Scan cards at meals', false);
  S('Documents', 'bus_sticker_mm', 'Bus sticker size (mm, square)', 50);
  S('Integrations', 'integrations', 'Integration status', 'Payments, WhatsApp, SMS, email, push and GPS are all SIMULATED in this prototype.');

  // ---- access ----
  for (const p of allPermissions) put('permissions', { key: p, module: p.split('.')[0], action: p.split('.')[1] });
  const role: Record<string, string> = {};
  for (const [key, def] of Object.entries(ROLES)) { const id = role[key] = uid(); put('roles', { id, key, name: def.name, system: true }); for (const p of def.permissions) put('role_permissions', { role_id: id, permission: p }); }
  const person = (full_name: string, roleKey: string, extra: Row = {}) => { const p = put('profiles', { id: uid(), full_name, phone: phone(), is_staff: roleKey !== 'yatri', email: null, demo_key: null, lang: 'en', senior_mode: false, ...extra }); put('user_roles', { profile_id: p.id, role_id: role[roleKey] }); return p; };
  const D = (key: string, name: string, roleKey: string, extra: Row = {}) => person(name, roleKey, { demo_key: key, ...extra });
  const superAdmin = D('super_admin', 'Demo Super Admin', 'super_admin'); D('org_admin', 'Demo Organisation Admin', 'org_admin'); D('yatra_manager', 'Demo Yatra Manager', 'yatra_manager');
  const bookingStaff = D('booking_staff', 'Demo Booking Staff', 'booking_staff'), accountant = D('accountant', 'Demo Accountant', 'accountant');
  D('railway_coordinator', 'Demo Railway Coordinator', 'railway_coordinator'); D('hotel_coordinator', 'Demo Hotel Coordinator', 'hotel_coordinator'); D('bus_coordinator', 'Demo Bus Coordinator', 'bus_coordinator');
  const vols = [D('coach_incharge', 'Demo Coach Incharge', 'coach_incharge'), D('bus_incharge', 'Demo Bus Incharge', 'bus_incharge'), D('hotel_incharge', 'Demo Hotel Incharge', 'hotel_incharge'), D('volunteer', 'Demo Volunteer', 'volunteer')];
  while (vols.length < 50) vols.push(person(`${pick(r() < .6 ? MALE : FEMALE)} ${pick(LAST)}`, 'volunteer'));
  const yatri = D('yatri', 'Bhavin Patel', 'yatri', { lang: 'gu' }), family = D('family_owner', 'Mahesh Desai', 'yatri'), senior = D('senior_yatri', 'Savita Joshi', 'yatri', { lang: 'hi', senior_mode: true });

  // ---- places ----
  const dest: Record<string, string> = {};
  const P = (k: string, name: string, hi: string, gu: string, state: string, lat: number, lng: number) => (dest[k] = put('destinations', { id: uid(), name, name_hi: hi, name_gu: gu, state, lat, lng, motif: k }).id);
  P('puri', 'Jagannath Puri', 'जगन्नाथ पुरी', 'જગન્નાથ પુરી', 'Odisha', 19.8049, 85.8179); P('gangasagar', 'Ganga Sagar, Kolkata', 'गंगा सागर, कोलकाता', 'ગંગા સાગર, કોલકાતા', 'West Bengal', 22.5726, 88.3639);
  P('baidyanath', 'Baba Baidyanath', 'बाबा बैद्यनाथ', 'બાબા વૈદ્યનાથ', 'Jharkhand', 24.4925, 86.7000); P('kashi', 'Kashi Vishwanath, Varanasi', 'काशी विश्वनाथ, वाराणसी', 'કાશી વિશ્વનાથ, વારાણસી', 'Uttar Pradesh', 25.3109, 83.0107);
  P('ayodhya', 'Ayodhya', 'अयोध्या', 'અયોધ્યા', 'Uttar Pradesh', 26.7956, 82.1943); P('chhapiya', 'Chhapiya', 'छपिया', 'છપૈયા', 'Uttar Pradesh', 26.9990, 82.4030);
  P('vaishnodevi', 'Mata Vaishno Devi', 'माता वैष्णो देवी', 'માતા વૈષ્ણો દેવી', 'Jammu and Kashmir', 33.0308, 74.9490); P('tirupati', 'Tirupati Balaji', 'तिरुपति बालाजी', 'તિરુપતિ બાલાજી', 'Andhra Pradesh', 13.6833, 79.3470);
  P('rameshwaram', 'Rameshwaram', 'रामेश्वरम', 'રામેશ્વરમ', 'Tamil Nadu', 9.2881, 79.3174); P('mallikarjun', 'Mallikarjun Jyotirlinga', 'मल्लिकार्जुन ज्योतिर्लिंग', 'મલ્લિકાર્જુન જ્યોતિર્લિંગ', 'Andhra Pradesh', 16.0740, 78.8680);
  P('kanyakumari', 'Kanyakumari', 'कन्याकुमारी', 'કન્યાકુમારી', 'Tamil Nadu', 8.0883, 77.5385); P('mathura', 'Mathura and Vrindavan', 'मथुरा और वृंदावन', 'મથુરા અને વૃંદાવન', 'Uttar Pradesh', 27.4924, 77.6737); P('khatushyam', 'Khatu Shyam', 'खाटू श्याम', 'ખાટુ શ્યામ', 'Rajasthan', 27.3640, 75.4030);
  const st = [['Surat', 'ST'], ['Bharuch', 'BH'], ['Vadodara', 'BRC']].map(([name, code]) => put('boarding_stations', { id: uid(), name, code }).id as string);

  const rules = [{ days_before: 60, percent: 10 }, { days_before: 30, percent: 25 }, { days_before: 15, percent: 50 }, { days_before: 0, percent: 100 }];
  const yatra = (code: string, name: string, status: string, start: string, days: number, desc: string, cover: string, cats: [string, string, number, number][], stops: [string, number, number, boolean][], extra: Row = {}) => {
    const id = uid();
    put('yatras', { id, code, name, description: desc, status, start_date: start, end_date: addDays(start, days - 1), reg_open: addDays(start, -200), reg_close: addDays(start, -20), payment_deadline: addDays(start, -30), min_advance_paise: 200000, cancellation_rules: rules, cover, public_visible: status !== 'draft',
      included: ['Special train journey', 'Vegetarian meals and drinking water', 'Hotel stay on sharing basis', 'Local buses', 'Volunteer support'], excluded: ['Personal shopping', 'Special darshan tickets', 'Medicines'],
      instructions: 'Carry your Yatri card, one photo identity document, regular medicines and light luggage. Reach the station 60 minutes early.', terms: 'Demonstration terms. All prices, dates and services shown are fictional.', ...extra });
    const cat = Object.fromEntries(cats.map(([c, n, price, cap]) => [c, put('travel_categories', { id: uid(), yatra_id: id, code: c, name: n, adult_paise: price * 100, child_paise: Math.round(price * .3) * 100, minor_paise: Math.round(price * .6) * 100, planned_capacity: cap, confirmed_capacity: cap })]));
    st.forEach((s, i) => put('yatra_boarding_stations', { yatra_id: id, station_id: s, seq: i + 1, departs_at: ist(start, ['06:15', '07:10', '08:20'][i]), platform: null }));
    const stays = stops.map(([d, from, to, overnight], i) => put('yatra_destinations', { id: uid(), yatra_id: id, destination_id: dest[d], seq: i + 1, from_day: from, to_day: to, overnight }));
    return { id, cat, stays, start, days, code };
  };
  // Sellable berths exclude two volunteer berths per coach.
  const plan: [string, number][] = L ? [['SL', 14], ['3A', 6], ['2A', 2]] : [['SL', 4], ['3A', 1], ['2A', 1]];
  const cap = Object.fromEntries(plan.map(([c, n]) => [c, n * (LAYOUT[c].berths - 2)]));
  const main = yatra('VAC27', 'Vacation Special Train Yatra 2027', 'registration_open', '2027-04-28', 11, 'An 11-day special train yatra to Jagannath Puri, Ganga Sagar, Baba Baidyanath, Kashi, Ayodhya and Chhapiya, with meals, hotels, local buses and volunteers throughout.', 'puri',
    [['SL', 'Sleeper', 16500, cap.SL], ['3A', '3 Tier AC', 24500, cap['3A']], ['2A', '2 Tier AC', 31500, cap['2A']]], [['puri', 3, 4, true], ['gangasagar', 5, 6, true], ['baidyanath', 7, 7, true], ['kashi', 8, 8, true], ['ayodhya', 9, 9, true], ['chhapiya', 10, 10, false]]);
  const old1 = yatra('SOUTH26', 'South Darshan Yatra 2026', 'completed', '2026-02-10', 9, 'Tirupati, Rameshwaram, Mallikarjun and Kanyakumari by special train.', 'tirupati', [['SL', 'Sleeper', 15500, 240]], [['tirupati', 3, 4, true], ['rameshwaram', 5, 6, true], ['kanyakumari', 7, 7, true]]);
  const old2 = yatra('BRAJ26', 'Mathura Vrindavan Khatu Shyam Yatra 2026', 'completed', '2026-09-12', 5, 'Mathura, Vrindavan and Khatu Shyam.', 'mathura', [['SL', 'Sleeper', 7500, 160]], [['mathura', 2, 3, true], ['khatushyam', 4, 4, true]]);
  const next = yatra('VAISH27', 'Mata Vaishno Devi Yatra 2027', 'published', '2027-10-06', 7, 'Navratri special yatra to Mata Vaishno Devi.', 'vaishnodevi', [['SL', 'Sleeper', 11500, 720], ['3A', '3 Tier AC', 17500, 216]], [['vaishnodevi', 3, 5, true]]);
  yatra('SOUTH28', 'Rameshwaram Tirupati Yatra 2028', 'draft', '2028-01-15', 9, 'Draft plan.', 'rameshwaram', [['SL', 'Sleeper', 17500, 720]], [['rameshwaram', 3, 4, true], ['tirupati', 5, 6, true]]);

  // ---- itinerary ----
  type Act = [string, string, string, string, string]; // time, kind, en, hi, gu
  const daily: Act[] = [['07:30', 'breakfast', 'Breakfast', 'सुबह का नाश्ता', 'સવારનો નાસ્તો'], ['12:30', 'lunch', 'Lunch', 'दोपहर का भोजन', 'બપોરનું ભોજન'], ['19:30', 'dinner', 'Dinner', 'रात का भोजन', 'રાતનું ભોજન']];
  const dn = (k: string) => T.destinations.find(d => d.id === dest[k])!;
  for (const y of [main, next, old1, old2]) for (let d = 1; d <= y.days; d++) {
    const stay = y.stays.find(s => d >= s.from_day && d <= s.to_day), place = stay && T.destinations.find(x => x.id === stay.destination_id)!;
    const t = d === 1 ? ['Departure', 'यात्रा प्रारंभ', 'યાત્રા પ્રારંભ'] : d === y.days ? ['Return home', 'घर वापसी', 'ઘરે પરત'] : place ? [place.name, place.name_hi, place.name_gu] : ['Train journey', 'ट्रेन यात्रा', 'ટ્રેન યાત્રા'];
    const day = put('itinerary_days', { id: uid(), yatra_id: y.id, day_no: d, date: addDays(y.start, d - 1), title: t[0], title_hi: t[1], title_gu: t[2], yatra_destination_id: stay?.id ?? null });
    const acts: Act[] = [...daily];
    if (d === 1) acts.push(['05:15', 'boarding', 'Report at boarding station', 'स्टेशन पर पहुँचें', 'સ્ટેશન પર પહોંચો'], ['06:15', 'train', 'Special train departs Surat', 'सूरत से ट्रेन रवाना', 'સુરતથી ટ્રેન ઉપડશે'], ['20:30', 'general', 'Bhajan in the coach', 'कोच में भजन', 'કોચમાં ભજન']);
    else if (place) { if (d === stay!.from_day) acts.push(['06:30', 'train', 'Train arrives', 'ट्रेन पहुँचेगी', 'ટ્રેન પહોંચશે'], ['08:30', 'bus', 'Bus to hotel', 'बस से होटल', 'બસથી હોટેલ'], ...(stay!.overnight ? [['09:30', 'hotel_in', 'Hotel check-in', 'होटल चेक-इन', 'હોટેલ ચેક-ઇન'] as Act] : []));
      acts.push(['15:30', 'bus', 'Bus to temple', 'बस से मंदिर', 'બસથી મંદિર'], ['16:30', 'darshan', 'Darshan', 'दर्शन', 'દર્શન']); if (d === stay!.to_day) acts.push(['21:00', 'hotel_out', 'Checkout and return to train', 'चेकआउट, ट्रेन के लिए प्रस्थान', 'ચેકઆઉટ, ટ્રેન માટે પ્રસ્થાન']); }
    else if (d === y.days) acts.push(['16:00', 'train', 'Train arrives in Surat', 'ट्रेन सूरत पहुँचेगी', 'ટ્રેન સુરત પહોંચશે']); else acts.push(['17:00', 'general', 'Satsang and bhajan', 'सत्संग और भजन', 'સત્સંગ અને ભજન']);
    for (const [at_time, kind, title, title_hi, title_gu] of acts) put('itinerary_activities', { id: uid(), day_id: day.id, at_time, kind, title, title_hi, title_gu, location: place?.name ?? (d === 1 ? 'Surat station' : 'On train') });
    if (y !== main) continue;
    ([['breakfast', '07:30', 'Poha, tea, milk'], ['lunch', '12:30', 'Roti, sabzi, dal, rice, chaas'], ['snacks', '16:45', 'Tea, biscuits'], ['dinner', '19:30', 'Khichdi, kadhi, papad'], ['water', '10:00', '1 litre bottle']] as const).forEach(([meal, at_time, menu]) => put('meal_schedules', { id: uid(), yatra_id: y.id, day_no: d, meal, at_time, menu, location: place ? 'Hotel dining hall' : 'In coach' }));
  }

  // ---- bookings ----
  const counters: Record<string, number> = {}; const no = (k: string) => (counters[k] = (counters[k] ?? 0) + 1);
  const ref = (p: string, yr: number | string) => `${p}-${yr}-${String(no(`${p}-${yr}`)).padStart(6, '0')}`;
  const acct: Record<string, string> = {}; for (const [code, name, kind] of [['CASH', 'Cash in hand', 'asset'], ['BANK', 'Bank account', 'asset'], ['ONLINE', 'Online gateway clearing', 'asset'], ['CHEQUE', 'Cheques in hand', 'asset'], ['ADVANCE', 'Yatri booking receipts', 'liability'], ['EXPENSE', 'Yatra expenses', 'expense'], ['PAYABLE', 'Vendor and staff payable', 'liability'], ['CANCEL_INCOME', 'Cancellation charges', 'income'], ['VENDOR', 'Vendor payments', 'expense'], ['OFFICE', 'Office expenses', 'expense'], ['DONATION', 'Donations', 'income'], ['OTHER_INCOME', 'Other income', 'income'], ['TRANSFER', 'Transfers between yatras', 'liability'], ['FUND', 'Samiti fund (opening balance)', 'liability'], ['DEPOSIT', 'Deposits given', 'asset'], ['LOAN', 'Loans taken', 'liability']]) acct[code] = put('financial_accounts', { id: uid(), code, name, kind }).id;
  const journal = (yid: string, date: string, memo: string, type: string, src: string, dr: string, cr: string, amt: number) => { const id = uid(); put('journal_entries', { id, yatra_id: yid, entry_date: date, memo, source_type: type, source_id: src }); put('journal_lines', { id: uid(), entry_id: id, account_id: acct[dr], debit_paise: amt, credit_paise: 0 }); put('journal_lines', { id: uid(), entry_id: id, account_id: acct[cr], debit_paise: 0, credit_paise: amt }); };
  const seqs: Record<string, number> = {}, forms: Record<string, number> = {}; type Yt = typeof main;
  const book = (y: Yt, n: number, c: string, o: { status: string; owner?: Row; ages: number[]; pay: number; daysAgoFrom?: number; cancelled?: boolean }) => {
    const cat = y.cat[c], last = o.owner ? o.owner.full_name.split(' ')[1] : pick(LAST), yr = y.start.slice(0, 4), bref = ref('SSS', yr), id = uid();
    const booked = addDays(y.start, -int(165, 235)), ph = o.owner?.phone ?? phone(), pax: Row[] = [];
    for (let i = 0; i < n + (o.cancelled ? 1 : 0); i++) {
      const age = o.ages[i] ?? int(35, 58), g = i === 0 && o.owner ? (o.owner.full_name === 'Savita Joshi' ? 'female' : 'male') : i === 1 ? (pax[0].gender === 'male' ? 'female' : 'male') : r() < .52 ? 'female' : 'male', sen = age >= 60, child = age <= 4, minor = !child && age <= 9, gone = i >= n;
      const p = put('booking_passengers', { id: uid(), booking_id: id, yatra_id: y.id, seq: i + 1, yatri_seq: (seqs[y.id] = (seqs[y.id] ?? 0) + 1), yatri_no: `${bref}-${String(i + 1).padStart(2, '0')}`, full_name: i === 0 && o.owner ? o.owner.full_name : `${pick(g === 'male' ? MALE : FEMALE)} ${last}`, dob: `${Number(yr) - age}-01-${String(int(1, 28)).padStart(2, '0')}`, age, gender: g, phone: i < 2 ? (i ? phone() : ph) : null, relation: i === 0 ? 'Self' : i === 1 && age > 20 ? 'Spouse' : child || minor || age < 25 ? 'Child' : 'Relative',
        emergency_name: `${pick(MALE)} ${last}`, emergency_phone: phone(), guardian: age < 18 ? 'Main contact' : null, needs_assistance: sen && r() < .12, medical_note: sen && r() < .08 ? pick(['Diabetes: regular medicine', 'Uses wheelchair', 'Blood pressure medicine', 'Knee pain: avoid stairs']) : null, id_doc_type: 'Voter ID', id_doc_masked: `XXXXXX${int(1000, 9999)}`,
        diet: r() < .12 ? pick(['jain', 'no_onion_garlic', 'diabetic']) : 'regular', berth_pref: sen ? 'lower' : r() < .15 ? pick(['upper', 'side_lower', 'middle']) : 'any', fare_paise: child ? cat.child_paise : minor ? cat.minor_paise : cat.adult_paise, status: gone ? 'cancelled' : 'active', cancel_fee_paise: gone ? Math.round(cat.adult_paise * .1) : 0, cancelled_at: gone ? ist(booked, '18:00') : null, cancel_reason: gone ? 'Unable to travel' : null });
      put('passenger_qr_credentials', { id: uid(), passenger_id: p.id, token: token(), revoked_at: gone ? ist(booked, '18:00') : null }); pax.push(p);
    }
    const act = pax.slice(0, n), charges = act.reduce((s, p) => s + p.fare_paise, 0), discount = o.pay === 1 && r() < .08 ? 50000 : 0, fee = o.cancelled ? Math.round(cat.adult_paise * .1) : 0, net = charges - discount + fee;
    const goal = o.cancelled ? charges + pax[n].fare_paise : o.pay === 0 ? 0 : o.pay === 1 ? net : Math.max(200000 * n, Math.round(net * o.pay / 10000) * 10000), parts = goal ? (o.pay === 1 ? int(1, 3) : 1) : 0; let got = 0;
    const method = r() < .35 ? 'cash' : r() < .6 ? 'upi' : r() < .7 ? 'bank' : 'cheque';
    for (let k = 0; k < parts; k++) {
      const amt = k === parts - 1 ? goal - got : Math.floor(goal / parts / 10000) * 10000, pid = uid(), when = addDays(booked, k * 18), m = k ? method : 'upi', a = m === 'cash' ? 'CASH' : 'BANK'; got += amt;
      put('payments', { id: pid, ref: ref('PAY', yr), booking_id: id, yatra_id: y.id, amount_paise: amt, method: m, status: 'verified', txn_ref: m === 'cash' ? null : `DEMO${100000 + (T.payments?.length ?? 0)}`, account_code: a, paid_at: ist(when, '11:30'), received_by: r() < .6 ? bookingStaff.id : accountant.id });
      put('receipts', { id: uid(), receipt_no: ref('RCP', yr), payment_id: pid, total_paise: net, received_paise: got, balance_paise: net - got }); journal(y.id, when, `Receipt ${bref}`, 'payment', pid, a, 'ADVANCE', amt);
    }
    if (o.cancelled) for (const p of pax) put('passenger_money', { id: uid(), passenger_id: p.id, amount_paise: p.fare_paise, kind: 'auto', source_id: null });
    if (discount) put('booking_adjustments', { id: uid(), booking_id: id, kind: 'discount', amount_paise: discount, reason: 'Approved seva discount', approved_by: superAdmin.id });
    if (fee) { put('booking_adjustments', { id: uid(), booking_id: id, kind: 'cancellation_charge', amount_paise: fee, reason: 'One passenger cancelled (10%)', approved_by: superAdmin.id }); journal(y.id, booked, `Cancellation charge ${bref}`, 'cancellation', T.booking_adjustments.at(-1)!.id, 'ADVANCE', 'CANCEL_INCOME', fee); }
    const bal = net - got;
    put('bookings', { id, ref: bref, yatra_id: y.id, category_id: cat.id, station_id: st[r() < .6 ? 0 : r() < .4 ? 1 : 2], form_no: String(forms[y.id] = (forms[y.id] ?? 0) + 1), source: o.owner ? 'android' : pick(['office', 'office', 'telephone', 'whatsapp', 'volunteer', 'reference', 'android']), reference_person: r() < .3 ? `${pick(MALE)} ${pick(LAST)}` : null, contact_name: pax[0].full_name, phone: ph, address: `${int(1, 90)}, Demo Society`, city: pick(['Surat', 'Bharuch', 'Vadodara', 'Navsari']), state: 'Gujarat', status: o.status,
      payment_status: got === 0 ? 'unpaid' : bal > 0 ? 'partial' : bal < 0 ? 'overpaid' : 'paid', charges_paise: charges, discount_paise: discount, cancellation_paise: fee, received_paise: got, booked_at: ist(booked, `${10 + int(0, 8)}:${int(10, 59)}`), preferences: {} });
    put('booking_status_history', { id: uid(), booking_id: id, from_status: null, to_status: o.status, note: 'Demo record' });
    if (o.owner) put('booking_access', { booking_id: id, profile_id: o.owner.id, access: 'owner' });
    if (o.cancelled) put('refunds', { id: uid(), ref: ref('RFD', yr), booking_id: id, yatra_id: y.id, passenger_id: pax[n].id, amount_paise: -bal, reason: 'One passenger cancelled', status: 'requested' });
    return { id, pax: act, net, cat };
  };
  // Family sizes that add up exactly to the passenger target, then a fixed number of seniors spread across them.
  const sizes = [2, 6, 2, ...Array.from({ length: N.fam - 3 }, () => pick([1, 2, 2, 3, 4, 4, 5, 6]))]; let total = sizes.reduce((a, b) => a + b, 0);
  while (total !== N.pax) { const i = int(3, N.fam - 1); if (total < N.pax && sizes[i] < 8) { sizes[i]++; total++; } else if (total > N.pax && sizes[i] > 1) { sizes[i]--; total--; } }
  const ages: (number | null)[][] = sizes.map(n => Array(n).fill(null)); ages[0] = [46, 43]; ages[1] = [52, 49, 78, 74, 24, 9]; ages[2] = [71, 74];
  const slots = shuffle(ages.flatMap((a, i) => i < 3 ? [] : a.map((_, j) => [i, j]))); const fixedSeniors = 4;
  slots.slice(0, N.senior - fixedSeniors).forEach(([i, j]) => (ages[i][j] = int(60, 82)));
  ages.forEach(a => a.forEach((v, j) => (a[j] = v ?? (j >= 2 && r() < .3 ? int(1, 11) : j >= 2 && r() < .3 ? int(12, 22) : int(26, 58)))));
  const goal: Record<string, number> = L ? { '2A': cap['2A'], '3A': 400 } : { '2A': cap['2A'], '3A': 64 }, used: Record<string, number> = { '2A': 0, '3A': 0 };
  const mainPax: Pax[] = [];
  sizes.forEach((n, i) => {
    let c = 'SL'; if (i === 1) c = '3A'; else if (i > 2) for (const k of ['2A', '3A']) if (used[k] + n <= goal[k] && (r() < .5 || i > N.fam / 2)) { c = k; break; }
    if (c !== 'SL') used[c] += n; const x = r(), gone = i > 3 && i % (L ? 80 : 40) === 7, status = gone ? 'partially_cancelled' : i < 3 || x > .08 ? 'confirmed' : 'awaiting_payment';
    const b = book(main, n, c, { status, owner: [yatri, family, senior][i], ages: ages[i] as number[], pay: i === 1 ? .4 : i < 3 ? 1 : status === 'awaiting_payment' ? 0 : x < .7 ? 1 : x < .93 ? .45 : 0, cancelled: gone });
    for (const p of b.pax) mainPax.push({ id: p.id, booking: b.id, category: b.cat.id, age: p.age, senior: p.age >= 60, assist: p.needs_assistance, pref: p.berth_pref });
  });
  for (let i = 0; i < (L ? 12 : 4); i++) { const n = int(2, 4), b = book(main, n, '2A', { status: 'waiting_list', ages: [int(40, 70), int(38, 68)], pay: 0 }); put('waiting_list', { id: uid(), booking_id: b.id, yatra_id: main.id, category_id: b.cat.id, number: i + 1, seats: n, priority: i === 4 ? 1 : 0, priority_reason: i === 4 ? 'Travelling with a medical attendant' : null }); }
  for (let i = 0; i < 44; i++) book(old1, int(2, 5), 'SL', { status: 'completed', ages: [int(45, 75), int(42, 70)], pay: 1, owner: i === 0 ? family : i === 1 ? senior : undefined });
  for (let i = 0; i < 30; i++) book(old2, int(2, 5), 'SL', { status: 'completed', ages: [int(45, 75), int(42, 70)], pay: 1, owner: i === 0 ? family : undefined });
  T.bookings.filter(b => b.yatra_id === main.id && b.status === 'confirmed').slice(20, 26).forEach(b => put('change_requests', { id: uid(), booking_id: b.id, passenger_id: T.booking_passengers.find(p => p.booking_id === b.id)!.id, kind: 'cancellation', detail: 'Unable to travel', status: 'pending' }));
  T.booking_passengers.filter(p => p.booking_id === T.bookings[1].id).slice(1, 4).forEach(p => put('passenger_profiles', { id: uid(), owner_id: family.id, full_name: p.full_name, dob: p.dob, gender: p.gender, relation: p.relation, phone: p.phone, diet: p.diet, berth_pref: p.berth_pref }));

  // ---- train ----
  const pub = (kind: string, report: any) => put('allocation_versions', { id: uid(), yatra_id: main.id, kind, version: 1, status: 'published', note: 'Initial demo allocation', report, published_at: ist('2026-12-20', '12:00') }).id;
  const slim = (rp: any) => ({ allocated: rp.allocated, unallocated: rp.unallocated, unmet: rp.unmet, separated: rp.separated });
  const train = put('trains', { id: uid(), yatra_id: main.id, name: 'Shree Seva Samiti Special (Demo)', number: '00901' }), berths: Berth[] = [], coaches: Row[] = []; let cs = 0;
  for (const [layout, n] of plan) for (let i = 1; i <= n; i++) { const c = put('coaches', { id: uid(), train_id: train.id, category_id: main.cat[layout].id, code: `${{ SL: 'S', '3A': 'B', '2A': 'A' }[layout]}${i}`, seq: ++cs, layout }); coaches.push(c);
    for (let b = 1; b <= LAYOUT[layout].berths; b++) { const len = LAYOUT[layout].bay.length, type = LAYOUT[layout].bay[(b - 1) % len], bay = Math.floor((b - 1) / len) + 1, state = b === len || b === len - 1 ? 'volunteer' : 'available', id = uid(); put('berths', { id, coach_id: c.id, number: b, type, bay, state }); if (state === 'available') berths.push({ id, coach: c.id, coachSeq: c.seq, category: c.category_id, bay, number: b, type }); } }
  const ta = allocateTrain(mainPax.filter(p => p.age >= 10), berths, new Map()), tv = pub('train', slim(ta.report)); for (const [p, b] of ta.result) put('train_allocations', { id: uid(), version_id: tv, berth_id: b, passenger_id: p });

  // ---- vendors, hotels, buses ----
  const vendor = (name: string, category: string, agreed: number) => put('vendors', { id: uid(), name, business_name: `${name} (Demo)`, category, phone: phone(), address: 'Demo address', bank_details: `DEMO A/C ${int(100000, 999999)}`, agreed_paise: Math.round(agreed * (L ? 1 : .2) / 1000) * 100000, yatra_id: main.id });
  const hv = pub('hotel', {}), bv = pub('bus', {}), hotelRep: any = { allocated: 0, unallocated: [], unmet: [], separated: [] }, busRep: any = { allocated: 0, unallocated: [], unmet: [], separated: [] };
  const words = ['Shanti', 'Anand', 'Seva', 'Ganga', 'Tulsi', 'Mangal'], perStay = L ? [6, 5, 5, 5, 4] : [2, 1, 1, 1, 1], hotels: Row[] = [];
  main.stays.filter(s => s.overnight).forEach((s, si) => { const d = T.destinations.find(x => x.id === s.destination_id)!, roomsList: Room[] = [];
    for (let h = 0; h < perStay[si]; h++) { const lift = h !== 1, floors = 5, per = Math.ceil(N.pax * 1.32 / perStay[si] / 3.3 / floors), v = vendor(`${words[h]} Yatri Niwas ${d.name.split(/[ ,]/)[0]}`, 'Hotels', int(4, 9) * 100000);
      const hh = put('hotels', { id: uid(), yatra_id: main.id, stay_id: s.id, name: v.name, address: `Temple Road, ${d.name}`, lat: +(d.lat + (h - 2) * .004).toFixed(5), lng: +(d.lng + (h - 2) * .003).toFixed(5), manager: `${pick(MALE)} ${pick(LAST)}`, phone: phone(), reception_phone: phone(), floors, has_lift: lift, accessible: lift, check_in: ist(addDays(main.start, s.from_day - 1), '09:30'), check_out: ist(addDays(main.start, s.to_day - 1), '21:00'), vendor_id: v.id, instructions: 'Collect the key from the hotel volunteer. Keep valuables with you.' }); hotels.push(hh);
      for (let f = 0; f < floors; f++) for (let k = 1; k <= per; k++) { const capacity = [2, 3, 4, 2, 4, 3, 5][(k + f) % 7], id = uid(); put('hotel_rooms', { id, hotel_id: hh.id, number: `${f}${String(k).padStart(2, '0')}`, floor: f, room_type: capacity > 3 ? 'Family' : 'Standard', ac: h % 2 === 0, capacity }); roomsList.push({ id, hotel: hh.id, floor: f, capacity, lift, accessible: lift }); } }
    const a = allocateRooms(mainPax, roomsList, new Map()); for (const [p, rm] of a.result) put('room_allocations', { id: uid(), version_id: hv, stay_id: s.id, room_id: rm, passenger_id: p }); hotelRep.allocated += a.report.allocated; for (const k of ['unallocated', 'unmet', 'separated']) hotelRep[k].push(...(a.report as any)[k]); });
  T.allocation_versions.find(v => v.id === hv)!.report = hotelRep;
  const busVendors = [vendor('Demo Travels East', 'Buses', 1800000), vendor('Demo Travels North', 'Buses', 1600000)];
  const buses = Array.from({ length: N.buses }, (_, i) => put('buses', { id: uid(), yatra_id: main.id, number: i + 1, registration: `DEMO-${String(1001 + i)}`, seats: i % 2 ? 49 : 52, category: i % 2 ? 'Non-AC Seater' : 'AC Seater', driver_name: `${pick(MALE)} ${pick(LAST)}`, driver_phone: phone(), vendor_id: busVendors[i % 2].id })), trips: Row[] = [];
  for (const s of main.stays) { const ts = buses.map((b, i) => put('bus_trips', { id: uid(), stay_id: s.id, bus_id: b.id, departs_at: ist(addDays(main.start, s.from_day - 1), '08:30'), pickup: 'Station east gate', parking: `Bay ${i + 1}, Temple parking` })); trips.push(...ts);
    const a = allocateBuses(mainPax, ts.map((t, i) => ({ id: t.id, seats: buses[i].seats, order: i })), new Map()); for (const [p, x] of a.result) put('bus_allocations', { id: uid(), version_id: bv, stay_id: s.id, trip_id: x.trip, seat_no: x.seat, passenger_id: p }); busRep.allocated += a.report.allocated; for (const k of ['unallocated', 'unmet', 'separated']) busRep[k].push(...(a.report as any)[k]); }
  T.allocation_versions.find(v => v.id === bv)!.report = busRep;

  // ---- volunteers, attendance, food, expenses ----
  const duty = (p: Row, duty: string, x: Row = {}, a = 1, b = 11) => put('volunteer_assignments', { id: uid(), profile_id: p.id, yatra_id: main.id, duty, coach_id: null, trip_id: null, hotel_id: null, from_day: a, to_day: b, ...x });
  duty(vols[0], 'coach', { coach_id: coaches[0].id }); duty(vols[2], 'hotel', { hotel_id: hotels[0].id }, 3, 4); duty(vols[3], 'general');
  // The demo volunteer looks after the demo family's coach and buses, so their cards can be scanned.
  const fam = T.train_allocations?.find(t => t.passenger_id === T.booking_passengers.find(p => p.yatri_no === 'SSS-2027-000002-01')?.id), famCoach = T.berths.find(b => b.id === fam?.berth_id)?.coach_id; if (famCoach) duty(vols[3], 'coach', { coach_id: famCoach });
  for (const a of T.bus_allocations.filter(b => b.passenger_id === fam?.passenger_id)) { const s = main.stays.find(s => s.id === a.stay_id)!; duty(vols[3], 'bus', { trip_id: a.trip_id }, s.from_day, s.to_day); }
  coaches.slice(1).forEach((c, i) => duty(vols[4 + i % 46], 'coach', { coach_id: c.id }));
  trips.forEach((t, i) => { const s = main.stays[Math.floor(i / N.buses)], k = i % N.buses; duty(k === 0 ? vols[1] : vols[4 + k % 46], 'bus', { trip_id: t.id }, s.from_day, s.to_day); });
  hotels.slice(1).forEach((h, i) => { const s = main.stays.find(s => s.id === h.stay_id)!; duty(vols[25 + i % 25], 'hotel', { hotel_id: h.id }, s.from_day, s.to_day); });
  vols.slice(36).forEach(v => duty(v, pick(['food', 'medical', 'general'])));
  let q = 0; const cp = (y: Yt, name: string, kind: string, day_no: number, stay_id: string | null = null) => put('attendance_checkpoints', { id: uid(), yatra_id: y.id, seq: ++q, name, kind, day_no, stay_id });
  cp(main, 'Initial train boarding', 'train', 1);
  for (const s of main.stays) { const n = T.destinations.find(d => d.id === s.destination_id)!.name; cp(main, `${n}: bus boarding`, 'bus', s.from_day, s.id); if (s.overnight) cp(main, `${n}: hotel check-in`, 'hotel_in', s.from_day, s.id); cp(main, `${n}: darshan return`, 'darshan', s.from_day, s.id); cp(main, `${n}: bus return`, 'bus_return', s.to_day, s.id); if (s.overnight) cp(main, `${n}: hotel checkout`, 'hotel_out', s.to_day, s.id); }
  cp(main, 'Return train boarding', 'train', 10); cp(main, 'Meal distribution', 'meal', 2);
  const c1 = cp(old1, 'Initial train boarding', 'train', 1); T.booking_passengers.filter(p => p.yatra_id === old1.id).forEach(p => { if (r() < .97) put('attendance_records', { id: uid(), checkpoint_id: c1.id, passenger_id: p.id, status: 'present', method: 'qr', scanned_at: ist(old1.start, '05:40'), by_id: vols[4].id }); });
  const food = vendor('Demo Rasoi Services', 'Food', 3200000), rail = vendor('Railway charter (Demo)', 'Railway', 14000000);
  for (const v of [food, rail, ...busVendors]) put('vendor_payments', { id: uid(), vendor_id: v.id, yatra_id: main.id, amount_paise: Math.round(v.agreed_paise * .3), kind: 'advance', method: 'bank', paid_on: '2026-12-15' });
  for (const v of T.vendor_payments) journal(main.id, v.paid_on, 'Vendor advance', 'vendor_payment', v.id, 'VENDOR', 'BANK', v.amount_paise);
  for (const [cat, desc, amt] of [['Printing', 'Pamphlets and forms', 38500], ['Food', 'Kitchen trial', 12400], ['Equipment', 'Walkie-talkies', 64000], ['Medical assistance', 'First-aid kits', 21800], ['Water', 'Bottled water advance', 45000], ['Local transportation', 'Site visit', 17650], ['Volunteers', 'Volunteer T-shirts', 32500], ['Miscellaneous', 'Banners', 9800]] as const)
    for (const ok of [true, false]) { if (!ok && r() < .5) continue; const e = put('expenses', { id: uid(), ref: ref('EXP', 2027), yatra_id: main.id, destination_id: pick(main.stays).destination_id, spent_on: addDays('2026-11-20', int(0, 35)), category: cat, amount_paise: amt * (ok ? 100 : 30), description: ok ? desc : `${desc}: extra`, method: 'cash', submitted_by: pick(vols).id, status: ok ? 'approved' : 'pending', approved_by: ok ? superAdmin.id : null, paid: ok }); if (ok) journal(main.id, e.spent_on, desc, 'expense', e.id, 'EXPENSE', 'CASH', e.amount_paise); }
  // Office expenses belong to no yatra.
  for (const [d, cat, desc, amt, ok] of [['2026-11-05', 'Rent', 'Office rent, November', 1200000, true], ['2026-11-10', 'Electricity', 'Office electricity bill', 184000, true], ['2026-12-05', 'Rent', 'Office rent, December', 1200000, true], ['2026-12-12', 'Stationery', 'Receipt books and files', 96000, true], ['2026-12-22', 'Phone and internet', 'Office internet, December', 79900, false]] as const) { const e = put('expenses', { id: uid(), ref: ref('EXP', 2027), yatra_id: null, spent_on: d, category: cat, amount_paise: amt, description: desc, method: 'bank', submitted_by: accountant.id, status: ok ? 'approved' : 'pending', approved_by: ok ? superAdmin.id : null, paid: ok }); if (ok) journal(null as any, d, desc, 'expense', e.id, 'OFFICE', 'BANK', amt); }
  for (const y of [old1, old2]) for (const [cat, share] of [['Railway', .45], ['Hotels', .16], ['Food', .17], ['Buses', .1], ['Miscellaneous', .03]] as const) { const inc = T.payments.filter(p => p.yatra_id === y.id).reduce((s, p) => s + p.amount_paise, 0), e = put('expenses', { id: uid(), ref: ref('EXP', y.start.slice(0, 4)), yatra_id: y.id, spent_on: y.start, category: cat, amount_paise: Math.round(inc * share), description: `${cat} total`, method: 'bank', submitted_by: accountant.id, status: 'approved', approved_by: superAdmin.id, paid: true }); journal(y.id, y.start, cat, 'expense', e.id, 'EXPENSE', 'BANK', e.amount_paise); }

  // ---- communication ----
  const tpl = (key: string, title: string, title_hi: string, title_gu: string, body: string, body_hi: string, body_gu: string) => put('notification_templates', { id: uid(), key, title, title_hi, title_gu, body, body_hi, body_gu });
  tpl('payment_reminder', 'Payment reminder', 'भुगतान याद दिलाना', 'ચુકવણી યાદ', 'Please pay your remaining yatra amount before the last date.', 'कृपया यात्रा की बाकी राशि अंतिम तारीख से पहले जमा करें।', 'કૃપા કરીને યાત્રાની બાકી રકમ છેલ્લી તારીખ પહેલાં ભરો.');
  tpl('bus_leaving', 'Bus is leaving soon', 'बस जल्द निकलेगी', 'બસ જલ્દી ઉપડશે', 'Your bus leaves in 15 minutes. Please take your seat.', 'आपकी बस 15 मिनट में निकलेगी। कृपया अपनी सीट पर बैठें।', 'તમારી બસ 15 મિનિટમાં ઉપડશે. કૃપા કરીને તમારી સીટ પર બેસો.');
  tpl('meal_ready', 'Food is ready', 'भोजन तैयार है', 'ભોજન તૈયાર છે', 'Please come to the dining area.', 'कृपया भोजन के लिए आएँ।', 'કૃપા કરીને ભોજન માટે આવો.');
  tpl('train_delay', 'Train is late', 'ट्रेन देर से है', 'ટ્રેન મોડી છે', 'The train is running late. We will share the new time soon.', 'ट्रेन देर से चल रही है। नया समय जल्द बताएँगे।', 'ટ્રેન મોડી ચાલે છે. નવો સમય જલ્દી જણાવીશું.');
  const an = put('announcements', { id: uid(), yatra_id: main.id, title: 'Registration is open', title_hi: 'पंजीकरण शुरू है', title_gu: 'નોંધણી ચાલુ છે', body: 'Registration for Vacation Special Train Yatra 2027 is open. Seats are limited.', body_hi: 'वेकेशन स्पेशल ट्रेन यात्रा 2027 का पंजीकरण शुरू है। सीटें सीमित हैं।', body_gu: 'વેકેશન સ્પેશિયલ ટ્રેન યાત્રા 2027 ની નોંધણી ચાલુ છે. સીટો મર્યાદિત છે.', target_type: 'yatra', target_id: main.id, channels: ['inapp'], pinned: true, status: 'sent', sent_at: '2026-12-01T05:00:00Z' });
  for (const p of [yatri, family, senior]) { put('announcement_recipients', { announcement_id: an.id, profile_id: p.id }); put('notification_deliveries', { id: uid(), announcement_id: an.id, channel: 'inapp', recipient: p.full_name, status: 'delivered', attempts: 1 }); }
  for (const [y, album, motif] of [[old1, 'South Darshan 2026', 'tirupati'], [old1, 'South Darshan 2026', 'rameshwaram'], [old1, 'South Darshan 2026', 'kanyakumari'], [old2, 'Braj Yatra 2026', 'mathura'], [old2, 'Braj Yatra 2026', 'khatushyam']] as const) put('gallery_media', { id: uid(), yatra_id: y.id, album, motif, caption: dn(motif).name });
  put('lost_found_items', { id: uid(), yatra_id: old1.id, kind: 'found', item: 'Blue water bottle', location: 'Coach S1', status: 'open' }); put('feedback', { id: uid(), yatra_id: old1.id, profile_id: family.id, rating: 5, comment: 'Very well organised.' });
  put('support_tickets', { id: uid(), ref: ref('TKT', 2027), profile_id: senior.id, yatra_id: main.id, kind: 'support', subject: 'Lower berth please', body: 'My husband has knee pain.', status: 'open' });
  for (const [key, value] of Object.entries(counters)) put('counters', { key, value });
  put('simulation_state', { id: 1, yatra_id: main.id, phase: 'registration_open', day_no: 0, sim_time: '09:00', paused: true });

  if (size === 'empty') { // logins, settings and choice lists stay; every yatra, booking, payment and passenger goes
    const keep = ['organisations', 'organisation_settings', 'profiles', 'roles', 'permissions', 'role_permissions', 'user_roles', 'destinations', 'boarding_stations', 'financial_accounts', 'notification_templates', 'simulation_state'];
    for (const t of Object.keys(T)) if (!keep.includes(t)) delete T[t];
    T.profiles = T.profiles.filter(p => p.demo_key); const ids = new Set(T.profiles.map(p => p.id)); T.user_roles = T.user_roles.filter(u => ids.has(u.profile_id));
    for (const [k, n] of [['super_admin', 'Gaurav'], ['org_admin', 'Pratik']]) T.profiles.find(p => p.demo_key === k)!.full_name = n;
    T.simulation_state[0].yatra_id = null;
  }
  const order = ORDER.filter(t => T[t]); const missing = Object.keys(T).filter(t => !ORDER.includes(t)); if (missing.length) throw new Error('Seed order missing: ' + missing);
  await db.tx(async q => {
    await q.exec(`set local app.demo_reset = 'on'; truncate ${ORDER.join(',')} restart identity cascade`);
    for (const t of order) await insertMany(q, t, T[t]);
    await q.exec('select app.recalc_booking(id) from bookings');
    // Baseline copy: "Reset demonstration data" restores from here in seconds.
    await q.exec(`drop schema if exists demo_base cascade; create schema demo_base; ${ORDER.map(t => `create table demo_base.${t} as table public.${t}${T[t] || t === 'passenger_money' ? '' : ' with no data'};`).join('')}`);
  });
  await db.exec('analyze');
  return Object.fromEntries(order.map(t => [t, T[t].length]));
}

export const ORDER = ['organisations', 'organisation_settings', 'counters', 'profiles', 'roles', 'permissions', 'role_permissions', 'user_roles', 'profile_permissions', 'user_consents', 'yatras', 'destinations', 'yatra_destinations', 'boarding_stations', 'yatra_boarding_stations', 'travel_categories', 'itinerary_days', 'itinerary_activities', 'booking_holds', 'bookings', 'passenger_profiles', 'booking_passengers', 'booking_access', 'passenger_documents', 'booking_adjustments', 'cancelled_places', 'booking_status_history', 'waiting_list', 'change_requests', 'financial_accounts', 'journal_entries', 'journal_lines', 'payments', 'receipts', 'payment_attempts', 'payment_webhooks', 'refunds', 'money_transfers', 'passenger_money', 'vouchers', 'vendors', 'vendor_payments', 'expenses', 'staff_advances', 'attachments', 'allocation_versions', 'allocation_edits', 'trains', 'coaches', 'berths', 'train_allocations', 'hotels', 'hotel_rooms', 'room_allocations', 'buses', 'bus_trips', 'bus_allocations', 'volunteer_assignments', 'passenger_qr_credentials', 'attendance_checkpoints', 'attendance_records', 'attendance_scan_events', 'meal_schedules', 'emergency_requests', 'incident_updates', 'notification_templates', 'announcements', 'announcement_recipients', 'notification_deliveries', 'support_tickets', 'lost_found_items', 'feedback', 'gallery_media', 'file_objects', 'background_jobs', 'import_jobs', 'idempotency_keys', 'simulation_state'];

/** Domain resets copy only the affected tables back from the baseline. */
const BOOKING = ORDER.slice(ORDER.indexOf('booking_holds'), ORDER.indexOf('vouchers') + 1);
const SCOPES: Record<string, string[]> = {
  payments: ['journal_entries', 'journal_lines', 'payments', 'receipts', 'payment_attempts', 'payment_webhooks', 'refunds', 'money_transfers', 'passenger_money', 'vouchers'],
  railway: ['allocation:train'], hotels: ['allocation:hotel'], buses: ['allocation:bus'],
  attendance: ['attendance_records', 'attendance_scan_events'], journey: ['simulation_state', 'itinerary_activities', 'attendance_records', 'attendance_scan_events', 'yatras'],
  bookings: BOOKING,
};
export async function resetDemo(db: Db, scope: string, by: string) {
  const cols = async (q: Q, t: string) => (await q.query(`select column_name c from information_schema.columns p where table_schema='public' and table_name=$1 and is_generated='NEVER' and exists (select 1 from information_schema.columns b where b.table_schema='demo_base' and b.table_name=p.table_name and b.column_name=p.column_name) order by ordinal_position`, [t])).map(r => `"${r.c}"`).join(',');
  await db.tx(async q => {
    await q.exec(`set local app.demo_reset='on'`);
    if (scope === 'all' || scope === 'bookings') {
      // Bookings are referenced almost everywhere, so both restore every table except sessions and the audit log.
      const have = new Set((await q.query(`select tablename t from pg_tables where schemaname='demo_base'`)).map(r => r.t));
      await q.exec(`create temp table keep_sessions on commit drop as table sessions; create temp table keep_audit on commit drop as table audit_logs; truncate ${ORDER.join(',')} cascade`);
      for (const t of ORDER) if (have.has(t)) { const c = await cols(q, t); await q.exec(`insert into ${t} (${c}) overriding system value select ${c} from demo_base.${t}`); }
      await q.exec(`insert into sessions select * from keep_sessions k where exists (select 1 from profiles p where p.id=k.profile_id) on conflict do nothing;
        insert into audit_logs (at,actor_id,action,entity,entity_id,detail) select at,(select id from profiles where id=actor_id),action,entity,entity_id,detail from keep_audit k where not exists (select 1 from audit_logs)`);
    } else if (['railway', 'hotels', 'buses'].includes(scope)) {
      const kind = { railway: 'train', hotels: 'hotel', buses: 'bus' }[scope]!, table = { railway: 'train_allocations', hotels: 'room_allocations', buses: 'bus_allocations' }[scope]!;
      await q.query('delete from allocation_versions where kind=$1', [kind]);
      if (scope === 'railway') await q.exec(`update coaches c set confirmed=b.confirmed from demo_base.coaches b where b.id=c.id; update berths c set state=b.state from demo_base.berths b where b.id=c.id; update travel_categories c set confirmed_capacity=b.confirmed_capacity from demo_base.travel_categories b where b.id=c.id; update trains set delay_minutes=0`);
      if (scope === 'buses') await q.exec(`update bus_trips t set bus_id=b.bus_id, tracking=b.tracking from demo_base.bus_trips b where b.id=t.id; delete from buses where id not in (select id from demo_base.buses); update buses c set status='active', replaced_by=null`);
      const vc = await cols(q, 'allocation_versions'), ac = await cols(q, table);
      await q.exec(`insert into allocation_versions (${vc}) select ${vc} from demo_base.allocation_versions where kind='${kind}'; insert into ${table} (${ac}) select ${ac} from demo_base.${table} a where exists (select 1 from booking_passengers p where p.id=a.passenger_id and p.status='active')`);
    } else if (scope === 'payments') {
      for (const t of [...SCOPES.payments].reverse()) await q.exec(t === 'journal_entries' ? `delete from ${t} where source_type in ('payment','payment_reversal','refund','cancellation','transfer','transfer_out','transfer_in','voucher')` : t === 'journal_lines' ? `delete from ${t} where entry_id in (select id from journal_entries where source_type in ('payment','payment_reversal','refund','cancellation','transfer','transfer_out','transfer_in','voucher'))` : `delete from ${t}`);
      const have = new Set((await q.query(`select tablename t from pg_tables where schemaname='demo_base'`)).map(r => r.t));
      for (const t of SCOPES.payments) if (have.has(t)) { const c = await cols(q, t); await q.exec(`insert into ${t} (${c}) select ${c} from demo_base.${t} on conflict do nothing`); }
      await q.exec('select app.recalc_booking(id) from bookings');
    } else if (scope === 'attendance') await q.exec('delete from attendance_records; delete from attendance_scan_events; insert into attendance_records select * from demo_base.attendance_records');
    else if (scope === 'journey') await q.exec(`update simulation_state s set phase=b.phase, day_no=b.day_no, sim_time=b.sim_time, paused=true, stay_id=null, network_down=false, fail_notifications=false, clock_from=now() from demo_base.simulation_state b; update yatras y set status=b.status from demo_base.yatras b where b.id=y.id; update itinerary_activities set delay_minutes=0; update trains set delay_minutes=0; update bus_trips set tracking='parked'; delete from attendance_records; delete from attendance_scan_events; insert into attendance_records select * from demo_base.attendance_records`);
    else throw new Error('Unknown reset scope');
    await q.query('update simulation_state set revision = (extract(epoch from clock_timestamp())*1000)::bigint');
    await q.query('insert into demo_reset_history(scope,by_name) values ($1,$2)', [scope, by]);
  });
}
