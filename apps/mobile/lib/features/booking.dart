import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../core/api.dart';
import '../core/i18n.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import 'files.dart';
import 'photo.dart';

const berths = {'any': 'Any berth', 'lower': 'Lower berth', 'middle': 'Middle berth', 'upper': 'Upper berth', 'side_lower': 'Side lower berth', 'side_upper': 'Side upper berth'};
const diets = {'regular': 'Regular', 'jain': 'Jain', 'no_onion_garlic': 'No onion or garlic', 'diabetic': 'Diabetic'};
const genders = {'male': 'Male', 'female': 'Female', 'other': 'Other'};

DropdownMenuItem<String> _item(MapEntry<String, String> e) => DropdownMenuItem(value: e.key, child: Text(t(e.value), overflow: TextOverflow.ellipsis));
/// Coaches with fares and at least one boarding station are needed to book.
bool canBook(Map y) => (y['categories'] as List).isNotEmpty && (y['stations'] as List).isNotEmpty;
/// Child, minor or full ticket, from the age limits of the yatra. Only a full ticket gets a berth.
String ticketFor(Map y, int age) => age <= y['child_max_age'] ? 'child' : age <= y['minor_max_age'] ? 'minor' : 'full';
int fareFor(Map y, Map cat, int age) => cat[{'child': 'child_paise', 'minor': 'minor_paise', 'full': 'adult_paise'}[ticketFor(y, age)]] as int;
int ageOn(String dob, String on) {
  final a = DateTime.parse(dob), b = DateTime.parse(on);
  return b.year - a.year - (b.month < a.month || b.month == a.month && b.day < a.day ? 1 : 0);
}

/// Add or edit one person. Returns the details, or null when closed.
class PersonForm extends StatefulWidget {
  const PersonForm(this.initial, {super.key, this.family = false});
  final Json initial;
  final bool family;
  @override
  State<PersonForm> createState() => _PersonFormState();
}

class _PersonFormState extends State<PersonForm> {
  final key = GlobalKey<FormState>();
  late final Json v = {'gender': 'male', 'berth_pref': 'any', 'diet': 'regular', ...widget.initial};
  @override
  Widget build(BuildContext context) {
    Widget text(String k, String label, {bool must = false, TextInputType? type}) => Padding(padding: const EdgeInsets.only(bottom: 12), child: TextFormField(initialValue: '${v[k] ?? ''}', keyboardType: type, textCapitalization: type == null ? TextCapitalization.words : TextCapitalization.none, decoration: InputDecoration(labelText: t(label)), validator: (x) => must && (x ?? '').trim().length < 2 ? t('Please fill this') : null, onSaved: (x) => v[k] = x!.trim().isEmpty ? null : x.trim()));
    Widget pick(String k, String label, Map<String, String> o) => Padding(padding: const EdgeInsets.only(bottom: 12), child: DropdownButtonFormField<String>(isExpanded: true, initialValue: '${v[k]}', decoration: InputDecoration(labelText: t(label)), items: o.entries.map(_item).toList(), onChanged: (x) => v[k] = x));
    return Screen(t(widget.initial['full_name'] == null ? 'Add a person' : 'Edit details'), Form(key: key, child: ListView(padding: const EdgeInsets.all(16), children: [
      text('full_name', 'Full name', must: true),
      Padding(padding: const EdgeInsets.only(bottom: 12), child: FormField<String>(validator: (_) => v['dob'] == null ? t('Choose the date of birth') : null, builder: (f) => InkWell(onTap: () async {
        final now = DateTime.now(), d = await showDatePicker(context: context, initialDate: v['dob'] == null ? DateTime(now.year - 45) : DateTime.parse(v['dob']), firstDate: DateTime(now.year - 115), lastDate: now, initialDatePickerMode: DatePickerMode.year);
        if (d != null) setState(() => v['dob'] = DateFormat('yyyy-MM-dd', 'en').format(d));
      }, child: InputDecorator(decoration: InputDecoration(labelText: t('Date of birth'), errorText: f.errorText, suffixIcon: const Icon(Icons.calendar_month_outlined)), child: Text(v['dob'] == null ? t('Choose') : day(v['dob'])))))),
      pick('gender', 'Gender', genders),
      text('relation', 'Relation to you'), text('phone', 'Mobile number', type: TextInputType.phone), pick('berth_pref', 'Berth choice', berths), pick('diet', 'Food', diets),
      if (!widget.family) ...[text('emergency_name', 'Emergency contact name'), text('emergency_phone', 'Emergency contact number', type: TextInputType.phone), SwitchListTile(contentPadding: EdgeInsets.zero, value: v['needs_assistance'] == true, onChanged: (x) => setState(() => v['needs_assistance'] = x), title: Text(t('Needs help while walking')))],
    ])), bottom: FilledButton(onPressed: () { if (key.currentState!.validate()) { key.currentState!.save(); Navigator.pop(context, v); } }, child: Text(t('Save'))));
  }
}

class BookPage extends ConsumerStatefulWidget {
  const BookPage(this.id, {super.key});
  final String id;
  @override
  ConsumerState<BookPage> createState() => _BookState();
}

class _BookState extends ConsumerState<BookPage> {
  int step = 0;
  bool busy = false, ready = false;
  String? holdUntil;
  late Json d = {'key': newId(), 'pax': <Json>[], 'terms': false, 'save': true};
  String get draftKey => 'draft/${widget.id}';
  bool get staff => ref.read(sessionProvider).value?.me?['is_staff'] == true;
  List<Json> get pax => (d['pax'] as List).cast<Json>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = await ref.read(dbProvider).cached(draftKey), me = ref.read(sessionProvider).value?.me;
    if (!mounted) return;
    setState(() {
      if (c != null) d = jsonDecode(c.json) as Json;
      if (!staff) {
        d['contact_name'] ??= me?['full_name'];
        d['phone'] ??= me?['phone'];
      }
      ready = true;
    });
  }

  void set(Json x) {
    setState(() => d.addAll(x));
    ref.read(dbProvider).save(draftKey, jsonEncode(d));
  }

  Future<void> edit([int? i]) async {
    final r = await Navigator.of(context).push<Json>(MaterialPageRoute(builder: (_) => PersonForm(i == null ? {} : pax[i])));
    if (r != null) set({'pax': i == null ? [...pax, r] : [for (final (j, p) in pax.indexed) j == i ? r : p]});
  }

  Future<void> next(Json y, Json cat, Json station) async {
    if (step == 0) return setState(() => step = 1);
    if (step == 1) {
      if (staff && ('${d['contact_name'] ?? ''}'.trim().length < 2 || '${d['phone'] ?? ''}'.trim().length < 6)) return snack(context, t('Enter the main contact and mobile number'), bad: true);
      if (pax.isEmpty) return snack(context, t('Add at least one person'), bad: true);
      setState(() => busy = true);
      // Seats are kept for a few minutes. When there are none, the last step offers the waiting list.
      if (cat['available'] >= pax.length) {
        try {
          final h = await ref.read(apiProvider).post('/holds', {'category_id': cat['id'], 'seats': pax.length}) as Json;
          holdUntil = h['expires_at'] as String;
        } on ApiError catch (e) {
          holdUntil = null;
          if (mounted) snack(context, t(e.message), bad: true);
        }
      }
      if (mounted) setState(() { busy = false; step = 2; });
      return;
    }
    if (!staff && d['terms'] != true) return snack(context, t('Please accept the terms'), bad: true);
    setState(() => busy = true);
    final wait = cat['available'] < pax.length && holdUntil == null;
    Json? r;
    final ok = await act(context, () async => r = await ref.read(apiProvider).post('/bookings', {'yatra_id': y['id'], 'category_id': cat['id'], 'station_id': station['id'], 'contact_name': d['contact_name'], 'phone': d['phone'], 'city': ?d['city'], 'source': staff ? 'office' : 'android', 'passengers': pax, 'waitlist': wait, 'accept_terms': true, 'save_family': !staff && d['save'] == true, 'idempotency_key': d['key']}) as Json);
    if (!mounted) return;
    setState(() => busy = false);
    if (!ok) return;
    await ref.read(dbProvider).forget(draftKey);
    if (!mounted) return;
    snack(context, wait ? t('You are on the waiting list') : t('Booking saved'));
    context.pushReplacement('/booking/${r!['id']}');
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme, y = ref.watch(dataProvider('/public/yatras/${widget.id}')).value?.data as Json?;
    if (y == null || !ready) return Screen(t('Book this yatra'), Data('/public/yatras/${widget.id}', (_, _) => const SizedBox.shrink()));
    // The office may open a yatra before its coaches, fares or stations are entered.
    if (!canBook(y)) return Screen(t('Book this yatra'), Empty(Icons.event_seat_outlined, t('Booking will start soon'), text: t('The office is still adding the coaches, fares and boarding stations.')));
    final stations = (y['stations'] as List).cast<Json>(), station = stations.firstWhere((s) => s['id'] == d['station'], orElse: () => stations.first);
    final cats = (y['categories'] as List).cast<Json>(), cat = cats.firstWhere((c) => c['id'] == d['cat'], orElse: () => cats.first), total = pax.fold<int>(0, (s, p) => s + (fareFor(y, cat, ageOn(p['dob'], y['start_date']))));
    final fam = ref.watch(dataProvider('/my/family')).value?.data as List? ?? const [];
    final steps = [
      [
        Text(t('Travel category'), style: tt.titleLarge),
        for (final c in cats) BigButton(c['id'] == cat['id'] ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, '${t('${c['name']}')}  ${money(c['adult_paise'])}', () => set({'cat': c['id']}), sub: c['available'] > 0 ? '${c['available']} ${t('seats left')}' : t('Waiting list'), color: c['id'] == cat['id'] ? const Color(0xFFFBE0CB) : null),
        Text(t('Boarding station'), style: tt.titleLarge),
        for (final s in stations) BigButton(station['id'] == s['id'] ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, tn(s['name']), () => set({'station': s['id']}), sub: dayTime(s['departs_at']), color: station['id'] == s['id'] ? const Color(0xFFFBE0CB) : null),
      ],
      [
        if (staff) ...[
          TextFormField(initialValue: d['contact_name'], decoration: InputDecoration(labelText: t('Main contact')), onChanged: (v) => set({'contact_name': v})),
          TextFormField(initialValue: d['phone'], keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: t('Mobile number')), onChanged: (v) => set({'phone': v})),
        ],
        Text(t('Who is travelling?'), style: tt.titleLarge),
        if (!staff && fam.isNotEmpty) Wrap(spacing: 8, runSpacing: 4, children: [
          for (final f in fam.cast<Json>()) FilterChip(label: Text('${f['full_name']}'), selected: pax.any((p) => p['source_profile_id'] == f['id']), onSelected: (on) => set({'pax': on ? [...pax, {'full_name': f['full_name'], 'dob': f['dob'], 'gender': f['gender'], 'phone': f['phone'], 'relation': f['relation'], 'diet': f['diet'], 'berth_pref': f['berth_pref'], 'source_profile_id': f['id']}] : pax.where((p) => p['source_profile_id'] != f['id']).toList()})),
        ]),
        for (final (i, p) in pax.indexed) Panel(onTap: () => edit(i), child: Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${p['full_name']}', style: tt.titleMedium), Text('${ageOn(p['dob'], y['start_date'])} ${t('years')}, ${t(genders[p['gender']] ?? '')}, ${ticketFor(y, ageOn(p['dob'], y['start_date'])) == 'full' ? t(berths[p['berth_pref']] ?? 'Any berth') : t('No berth')}', style: const TextStyle(color: C.muted))])), IconButton(tooltip: t('Remove'), icon: const Icon(Icons.close_rounded), onPressed: () => set({'pax': [...pax]..removeAt(i)}))])),
        OutlinedButton.icon(onPressed: edit, icon: const Icon(Icons.person_add_alt_rounded), label: Text(t('Add a person'))),
      ],
      [
        Panel(title: '${y['name']}', child: Column(children: [
          Pair(t('Travel category'), t('${cat['name']}')), Pair(t('Boarding station'), tn(station['name'])), Pair(t('Yatris'), '${pax.length}'),
          for (final p in pax) Pair('${p['full_name']}', money(fareFor(y, cat, ageOn(p['dob'], y['start_date'])))),
          const Divider(height: 20), Pair(t('Total'), money(total), strong: true),
        ])),
        if (holdUntil != null) Text('${t('Seats are kept for you until')} ${dayTime(holdUntil)}', style: const TextStyle(color: C.success, fontWeight: FontWeight.w600)) else if (cat['available'] < pax.length) Text(t('Seats are full. You can join the waiting list. No payment is needed now.'), style: const TextStyle(color: C.warning, fontWeight: FontWeight.w600)),
        if (!staff) ...[
          Panel(title: t('Terms'), child: Text('${y['terms'] ?? ''}')),
          CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, value: d['terms'] == true, onChanged: (v) => set({'terms': v}), title: Text(t('I accept the terms and cancellation charges'))),
          CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, value: d['save'] == true, onChanged: (v) => set({'save': v}), title: Text(t('Save these people for my next booking'))),
        ],
      ],
    ];
    final wait = cat['available'] < pax.length && holdUntil == null;
    return PopScope(
        canPop: step == 0,
        onPopInvokedWithResult: (done, _) { if (!done) setState(() => step--); },
        child: Screen('${t('Step')} ${step + 1} ${t('of')} 3', Column(children: [Progress((step + 1) / 3), Expanded(child: Body(key: ValueKey(step), steps[step]))]), bottom: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (pax.isNotEmpty && step > 0) Padding(padding: const EdgeInsets.only(bottom: 8), child: Pair('${pax.length} ${t('yatris')}', money(total), strong: true)),
          FilledButton(onPressed: busy ? null : () => next(y, cat, station), child: Text(step < 2 ? t('Continue') : wait ? t('Join waiting list') : t('Confirm booking'))),
        ])));
  }
}

class BookingPage extends ConsumerWidget {
  const BookingPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sessionProvider).value ?? const Session(), staff = s.me?['is_staff'] == true, api = ref.read(apiProvider), tt = Theme.of(context).textTheme, path = '/bookings/$id';
    Future<void> reload() => ref.read(dataProvider(path).notifier).refresh();
    return Screen(t('Booking'), Data(path, (_, x) {
      final b = x as Json, pax = (b['passengers'] as List).cast<Json>(), pays = (b['payments'] as List).cast<Json>(), refunds = (b['refunds'] as List).cast<Json>(), reqs = (b['requests'] as List).cast<Json>(), due = b['balance_paise'] as int, open = !const {'cancelled', 'completed'}.contains(b['status']) && b['yatra_status'] != 'completed', wait = b['status'] == 'waiting_list';
      Future<void> ask(Json p, String kind) async {
        if (kind == 'cancellation') {
          Json? q;
          if (!await act(context, () async => q = await api.get('/passengers/${p['id']}/cancel-quote') as Json) || !context.mounted) return;
          if (!await confirm(context, '${t('Cancel for')} ${p['full_name']}?', '${t('Everyone else stays booked.')} ${t('Cancellation charge')}: ${money(q!['charge_paise'])} (${q!['percent']}%). ${t('The office will check and confirm.')}', t('Send request'), danger: true) || !context.mounted) return;
        }
        final detail = kind == 'correction' ? await askText(context, t('What should be corrected?'), t('Write here'), t('Send request'), lines: 3) : t('Asked from the app');
        if (detail == null || !context.mounted) return;
        await act(context, () async { await api.post('/my/requests', {'booking_id': id, 'passenger_id': p['id'], 'kind': kind, 'detail': detail}); await reload(); }, done: t('Request sent to the office'));
      }

      return Body(onRefresh: reload, [
        Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${b['yatra']}', style: tt.titleLarge), Text('${t('Form No.')} ${b['form_no'] ?? '-'}  •  ${b['ref']}', style: const TextStyle(color: C.maroon, fontWeight: FontWeight.w600)), if (staff) Text('${b['contact_name']}, ${b['phone']}'), const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [Status(b['status']), if (!wait) Status(b['payment_status'])]), const SizedBox(height: 10),
          Pair(t('Dates'), '${day(b['start_date'])} - ${day(b['end_date'])}'), Pair(t('Travel category'), t('${b['category']}')), Pair(t('Boarding station'), tn(b['station'])),
          if (wait) Pair(t('Waiting number'), '${b['wait_number'] ?? '-'}'),
          if (b['pay_by'] != null) Pair(t('Pay before'), dayTime(b['pay_by']), color: C.warning),
        ])),
        if (!wait && (!staff || s.can('payment.view'))) Panel(title: t('Payment'), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Pair(t('Total'), money(b['net_paise'])), Pair(t('Received'), money(b['received_paise']), color: C.success), Pair(due < 0 ? t('Extra received') : t('Balance'), money(due.abs()), strong: true, color: due > 0 ? C.error : null), const SizedBox(height: 8), Progress((b['received_paise'] as int) / ((b['net_paise'] as int) == 0 ? 1 : b['net_paise'] as int)),
          if (due > 0 && open) Padding(padding: const EdgeInsets.only(top: 14), child: FilledButton(onPressed: !staff ? () => context.push('/pay/$id') : s.can('payment.create') ? () => addPayment(context, ref, b, reload) : null, child: Text(staff ? t('Add payment') : t('Pay now')))),
        ])),
        if (staff && s.can('booking.approve') && const {'pending_verification', 'awaiting_payment'}.contains(b['status'])) FilledButton(onPressed: () async { if (await confirm(context, t('Confirm this booking?'), '${b['contact_name']}, ${pax.length} ${t('yatris')}', t('Confirm booking')) && context.mounted) await act(context, () async { await api.post('$path/action/approve'); await reload(); }, done: t('Saved')); }, child: Text(t('Confirm booking'))),
        Text('${t('Yatris')} (${pax.where((p) => p['status'] == 'active').length})', style: tt.titleLarge),
        for (final p in pax) Panel(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(constraints: const BoxConstraints(minWidth: 44), padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: C.sand, borderRadius: BorderRadius.circular(8)), child: Text('${p['yatri_seq']}', textAlign: TextAlign.center, style: tt.titleMedium!.copyWith(color: C.maroon))), const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${p['full_name']}', style: tt.titleMedium), Text('${p['age']} ${t('years')}, ${t(nice(p['gender']))}${p['coach'] == null ? '' : '  •  ${p['coach']}-${p['berth']} ${p['berth_type']}'}', style: const TextStyle(color: C.muted)), if (!wait && p['due_paise'] != null && (!staff || s.can('payment.view'))) Text('${t('Paid')} ${money(p['paid_paise'])}${(p['balance_paise'] as int) > 0 ? '  •  ${t('Pending')} ${money(p['balance_paise'])}' : ''}', style: TextStyle(color: (p['balance_paise'] as int) > 0 ? C.warning : C.success, fontWeight: FontWeight.w600)), if (p['status'] != 'active') Padding(padding: const EdgeInsets.only(top: 6), child: Status(p['status'])), for (final r in reqs.where((r) => r['passenger_id'] == p['id'] && r['status'] == 'pending')) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${t(nice(r['kind']))}: ${t('waiting for the office')}', style: const TextStyle(color: C.warning)))])),
          if (!staff && open && p['status'] == 'active') PopupMenuButton<String>(tooltip: t('More'), onSelected: (k) => k == 'photo' ? changePhoto(context, ref, p, after: reload) : k == 'document' ? addDocument(context, ref, p) : ask(p, k), itemBuilder: (_) => [PopupMenuItem(value: 'photo', child: Text(t(p['photo_at'] == null ? 'Add photo' : 'Change photo'))), PopupMenuItem(value: 'document', child: Text(t('Add identity document'))), PopupMenuItem(value: 'correction', child: Text(t('Ask for a correction'))), PopupMenuItem(value: 'cancellation', child: Text(t('Ask to cancel')))]),
        ])),
        if (pays.isNotEmpty) Panel(title: t('Receipts'), child: Column(children: [for (final p in pays) ListTile(contentPadding: EdgeInsets.zero, title: Text(money(p['amount_paise']), style: tt.titleMedium), subtitle: Text('${dayTime(p['paid_at'])}, ${t(nice(p['method']))}'), trailing: p['receipt_no'] == null ? Status(p['status']) : TextButton(onPressed: () => openPdf(context, ref, '/payments/${p['id']}/receipt', '${p['receipt_no']}.pdf'), child: Text(t('Receipt'))))])),
        if (refunds.isNotEmpty) Panel(title: t('Refunds'), child: Column(children: [for (final r in refunds) ListTile(contentPadding: EdgeInsets.zero, title: Text(money(r['amount_paise']), style: tt.titleMedium), subtitle: Text('${r['reason'] ?? ''}'), trailing: Status(r['status']))])),
        OutlinedButton.icon(onPressed: () => openPdf(context, ref, '$path/pdf', '${b['ref']}.pdf'), icon: const Icon(Icons.picture_as_pdf_outlined), label: Text(t('Booking confirmation PDF'))),
      ]);
    }));
  }
}

Future<void> addDocument(BuildContext context, WidgetRef ref, Json p) async {
  final have = <Json>[];
  await act(context, () async => have.addAll(((await ref.read(apiProvider).get('/passengers/${p['id']}/documents')) as List).cast<Json>()));
  if (!context.mounted) return;
  final b = await pickPaper(context, '${t('Identity document')}: ${p['full_name']}', note: '${have.isEmpty ? '' : '${t('Already added')}: ${have.length}. '}${t('Any identity card is fine. Aadhaar is not needed. Only allowed office staff can open it.')}');
  if (b == null || !context.mounted) return;
  await act(context, () => ref.read(apiProvider).upload('/passengers/${p['id']}/documents', b, 'document.jpg'), done: t('Document sent safely'));
}

Future<void> addPayment(BuildContext context, WidgetRef ref, Json b, Future<void> Function() reload) async {
  final amt = TextEditingController(text: '${(b['balance_paise'] as int) / 100}'.replaceAll('.0', '')), txn = TextEditingController(), key = newId();
  var m = 'cash';
  final ok = await showDialog<bool>(context: context, builder: (x) => StatefulBuilder(builder: (x, set) => AlertDialog(title: Text(t('Add payment')), content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: amt, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: '${t('Amount')} (₹)')), const SizedBox(height: 12),
        DropdownButtonFormField(initialValue: m, items: [for (final k in ['cash', 'upi', 'bank', 'cheque']) DropdownMenuItem(value: k, child: Text(t(nice(k))))], onChanged: (v) => set(() => m = v!)), const SizedBox(height: 12),
        if (m != 'cash') TextField(controller: txn, decoration: InputDecoration(labelText: t('Transaction reference'))),
      ])), actions: [TextButton(onPressed: () => Navigator.pop(x, false), child: Text(t('Go back'))), FilledButton(onPressed: () => Navigator.pop(x, true), child: Text(t('Save')))])));
  final p = ((double.tryParse(amt.text.replaceAll(',', '')) ?? 0) * 100).round();
  if (ok != true || !context.mounted) return;
  if (p <= 0) return snack(context, t('Enter an amount'), bad: true);
  await act(context, () async { await ref.read(apiProvider).post('/payments', {'booking_id': b['id'], 'amount_paise': p, 'method': m, 'txn_ref': txn.text.isEmpty ? null : txn.text, 'idempotency_key': key}); await reload(); }, done: t('Payment saved'));
}

class PayPage extends ConsumerStatefulWidget {
  const PayPage(this.id, {super.key});
  final String id;
  @override
  ConsumerState<PayPage> createState() => _PayState();
}

class _PayState extends ConsumerState<PayPage> {
  final amt = TextEditingController();
  bool busy = false;
  Future<void> pay(int due) async {
    final p = ((double.tryParse(amt.text.replaceAll(',', '')) ?? 0) * 100).round();
    if (p <= 0 || p > due) return snack(context, t('Enter an amount up to the balance'), bad: true);
    setState(() => busy = true);
    final api = ref.read(apiProvider);
    Json? o, r;
    if (await act(context, () async => o = await api.post('/pay/order', {'booking_id': widget.id, 'amount_paise': p}) as Json) && mounted) {
      final out = await showModalBottomSheet<String>(context: context, isScrollControlled: true, builder: (x) => SafeArea(child: Padding(padding: const EdgeInsets.all(20), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${t('Practice payment')}: ${money(p)}', style: Theme.of(x).textTheme.titleLarge), const SizedBox(height: 6), Text(t('No real money is taken. Choose what should happen.')), const SizedBox(height: 16),
            for (final (k, l) in [('success', 'Payment succeeds'), ('failed', 'Payment fails'), ('pending', 'Payment stays pending'), ('cancelled', 'I press cancel')]) Padding(padding: const EdgeInsets.only(bottom: 8), child: k == 'success' ? FilledButton(onPressed: () => Navigator.pop(x, k), child: Text(t(l))) : OutlinedButton(onPressed: () => Navigator.pop(x, k), child: Text(t(l)))),
          ]))));
      if (out != null && mounted && await act(context, () async => r = await api.post('/pay/simulate', {'order_ref': o!['order_ref'], 'outcome': out}) as Json) && mounted) {
        final done = r!['status'] == 'success' || out == 'success';
        await showDialog<void>(context: context, builder: (x) => AlertDialog(icon: Icon(done ? Icons.check_circle_rounded : out == 'pending' ? Icons.hourglass_top_rounded : Icons.cancel_rounded, size: 56, color: done ? C.success : out == 'pending' ? C.warning : C.error), title: Text(t(done ? 'Payment received' : out == 'pending' ? 'Payment is being checked' : 'Payment not done')), content: Text(t(done ? 'Your receipt is ready in the booking.' : out == 'pending' ? 'Do not pay again. We will update your booking.' : 'No money was taken. You can try again.')), actions: [FilledButton(onPressed: () => Navigator.pop(x), child: Text(t('OK')))]));
        if (done && mounted) {
          await ref.read(dataProvider('/bookings/${widget.id}').notifier).refresh();
          if (mounted) context.pop();
        }
      }
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Screen(t('Pay now'), Data('/bookings/${widget.id}', (_, b) {
        final due = b['balance_paise'] as int;
        String r(int p) => '${(p / 100).round()}';
        return Body([
          Panel(child: Column(children: [Text('${b['yatra']}', textAlign: TextAlign.center), Text(money(due), style: Theme.of(context).textTheme.displaySmall), Text(t('Balance'), style: const TextStyle(color: C.muted))])),
          TextField(controller: amt, keyboardType: TextInputType.number, style: Theme.of(context).textTheme.headlineSmall, decoration: InputDecoration(labelText: '${t('Amount')} (₹)')),
          Wrap(spacing: 8, children: [ActionChip(label: Text('${t('Half')} ${money((due / 20000).round() * 10000)}'), onPressed: () => amt.text = r((due / 20000).round() * 10000)), ActionChip(label: Text('${t('Full')} ${money(due)}'), onPressed: () => amt.text = r(due))]),
          FilledButton(onPressed: busy || due <= 0 ? null : () => pay(due), child: Text(t('Continue'))),
          Text(t('You can pay in parts before the last date.'), textAlign: TextAlign.center, style: const TextStyle(color: C.muted)),
        ]);
      }));
}
