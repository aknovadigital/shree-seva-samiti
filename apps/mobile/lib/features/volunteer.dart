import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../core/api.dart';
import '../core/i18n.dart';
import '../core/scan.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import 'files.dart';
import 'help.dart';

const packPath = '/volunteer/pack';

class CheckpointNotifier extends Notifier<String?> {
  @override
  String? build() => ref.read(prefsProvider).getString('checkpoint');
  void pick(String id) {
    state = id;
    ref.read(prefsProvider).setString('checkpoint', id);
  }
}

final checkpointProvider = NotifierProvider<CheckpointNotifier, String?>(CheckpointNotifier.new);

List<Json> _list(dynamic x) => ((x as List?) ?? const []).cast<Json>();
Json? _checkpoint(WidgetRef ref, Json pack) {
  final l = _list(pack['checkpoints']), id = ref.watch(checkpointProvider), day = (ref.watch(dataProvider('/live')).value?.data as Json?)?['day'];
  return l.where((c) => c['id'] == id).firstOrNull ?? l.where((c) => c['day_no'] == day).firstOrNull ?? l.firstOrNull;
}

/// The duty that matters at this point: the bus for bus boarding, the coach for the train.
Json? _duty(Json pack, Json cp) {
  final d = _list(pack['duties']), k = '${cp['kind']}';
  return d.where((x) => k.startsWith('bus') ? x['stay_id'] == cp['stay_id'] && x['trip_id'] != null : k == 'train' ? x['coach'] != null : true).firstOrNull;
}

List<Json> _expected(Json pack, Json cp) {
  final duty = _duty(pack, cp), all = _list(pack['passengers']);
  if (duty?['trip_id'] != null && '${cp['kind']}'.startsWith('bus')) return all.where((p) => _list(p['buses']).any((b) => b['trip_id'] == duty!['trip_id'])).toList();
  if (duty?['coach_id'] != null && cp['kind'] == 'train') return all.where((p) => p['coach_id'] == duty!['coach_id']).toList();
  return all;
}

class CheckpointPicker extends ConsumerWidget {
  const CheckpointPicker(this.pack, {super.key});
  final Json pack;
  @override
  Widget build(BuildContext context, WidgetRef ref) => DropdownButtonFormField<String>(key: ValueKey(_checkpoint(ref, pack)?['id']), isExpanded: true, initialValue: _checkpoint(ref, pack)?['id'], decoration: InputDecoration(labelText: t('Attendance for')), items: [for (final c in _list(pack['checkpoints'])) DropdownMenuItem(value: c['id'], child: Text('${t('Day')} ${c['day_no']}: ${tn(c['name'])}', overflow: TextOverflow.ellipsis))], onChanged: (v) => ref.read(checkpointProvider.notifier).pick(v!));
}

class SyncBar extends ConsumerWidget {
  const SyncBar({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.watch(pendingProvider).value ?? 0, busy = ref.watch(syncProvider), online = ref.watch(onlineProvider);
    if (n == 0 && online) return const SizedBox.shrink();
    return Material(color: online ? const Color(0xFFE4F2E9) : const Color(0xFFFBE9CF), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), child: Row(children: [
      Icon(online ? Icons.sync_rounded : Icons.cloud_off_rounded, size: 20), const SizedBox(width: 10), Expanded(child: Text(n == 0 ? t('No internet. Scanning still works.') : '$n ${t('scans waiting to be sent')}')),
      if (n > 0) TextButton(onPressed: busy ? null : () => syncNow(context, ref), child: Text(t(busy ? 'Sending' : 'Send now'))),
    ])));
  }
}

Future<void> syncNow(BuildContext context, WidgetRef ref) async {
  final bad = await ref.read(syncProvider.notifier).run();
  if (bad.isEmpty || !context.mounted) return;
  await showDialog<void>(context: context, builder: (x) => AlertDialog(title: Text(t('Some scans need checking')), content: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [for (final b in bad) Text('• ${b['passenger']?['full_name'] ?? ''} ${t(nice(b['result']))}')])), actions: [FilledButton(onPressed: () => Navigator.pop(x), child: Text(t('OK')))]));
}

class DutyTab extends ConsumerWidget {
  const DutyTab({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final can = ref.watch(sessionProvider).value?.can ?? (_) => false;
    return Column(children: [
      const SyncBar(),
      Expanded(child: Data(packPath, (_, d) {
        final p = d as Json, duties = _list(p['duties']), cp = _checkpoint(ref, p), tt = Theme.of(context).textTheme, mine = _list(ref.watch(dataProvider('/my/emergencies')).value?.data).where((e) => e['mine'] == true && e['status'] != 'resolved').toList();
        final exp = cp == null ? <Json>[] : _expected(p, cp), marks = cp == null ? const {} : ref.watch(marksProvider(cp['id'])).value ?? const {}, have = exp.where((x) => marks.containsKey(x['id'])).length;
        return Body(onRefresh: () => ref.read(dataProvider(packPath).notifier).refresh(), [
          for (final e in mine) EmergencyTile(e, actions: [
            if (e['phone'] != null) OutlinedButton.icon(onPressed: () => call(context, e['phone']), icon: const Icon(Icons.call_rounded), label: Text(t('Call'))),
            FilledButton(onPressed: () => act(context, () async { await ref.read(apiProvider).patch('/emergency/${e['id']}', {'status': e['status'] == 'in_progress' ? 'resolved' : 'in_progress', 'note': e['status'] == 'in_progress' ? 'Resolved by volunteer' : 'Volunteer is on the way'}); await ref.read(dataProvider('/my/emergencies').notifier).refresh(); }), child: Text(t(e['status'] == 'in_progress' ? 'Mark as solved' : 'I am going'))),
          ]),
          if (cp != null) Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [CheckpointPicker(p), const SizedBox(height: 14), Text('$have ${t('of')} ${exp.length} ${t('present')}', style: tt.headlineSmall), const SizedBox(height: 8), Progress(exp.isEmpty ? 0 : have / exp.length, color: C.success)])),
          Text(t('My duties'), style: tt.titleLarge),
          if (duties.isEmpty) Empty(Icons.volunteer_activism_outlined, t('No duty given yet')),
          for (final x in duties) Panel(title: x['coach'] != null ? '${t('Coach')} ${x['coach']}' : x['bus'] != null ? '${t('Bus')} ${x['bus']}, ${tn(x['destination'])}' : '${x['hotel'] ?? t(nice(x['duty']))}', trailing: Status(x['status']), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${t('Day')} ${x['from_day']}${x['to_day'] != x['from_day'] ? ' - ${x['to_day']}' : ''}${x['registration'] == null ? '' : '  •  ${x['registration']}'}${x['parking'] == null ? '' : '  •  ${x['parking']}'}'),
            if (x['status'] == 'assigned' && x['trip_id'] != null) Align(alignment: Alignment.centerLeft, child: TextButton.icon(icon: const Icon(Icons.car_crash_outlined, color: C.error), label: Text(t('Report bus breakdown'), style: const TextStyle(color: C.error)), onPressed: () async { final n = await askText(context, t('Has this bus broken down?'), t('What happened'), t('Report')); if (n != null && context.mounted) await act(context, () => ref.read(apiProvider).post('/trips/${x['trip_id']}/breakdown', {'note': n}), done: t('The control room and the people on this bus have been told')); })),
            if (x['status'] == 'assigned') Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () async { if (await confirm(context, t('Is this duty finished?'), t('You cannot undo this yourself.'), t('Finish duty')) && context.mounted) await act(context, () async { await ref.read(apiProvider).post('/duties/${x['id']}/complete'); await ref.read(dataProvider(packPath).notifier).refresh(); }, done: t('Saved')); }, child: Text(t('Finish duty')))),
          ])),
          if (can('expense.create')) BigButton(Icons.receipt_outlined, t('Add an expense'), () async {
            final r = await formSheet(context, t('Add an expense'), [('amount', '${t('Amount')} (₹)', 1, true), ('category', t('Type, for example food or auto'), 1, true), ('description', t('Details'), 2, true)], toggle: ('paid_from', {'own': t('My own money'), 'advance': t('Cash given to me')}));
            if (r == null || !context.mounted) return;
            final amt = ((double.tryParse('${r['amount']}'.replaceAll(',', '')) ?? 0) * 100).round();
            if (amt <= 0) return snack(context, t('Enter an amount'), bad: true);
            String? id;
            await act(context, () async => id = ((await ref.read(apiProvider).post('/my/expenses', {'paid_from': r['paid_from'], 'yatra_id': (ref.read(dataProvider('/live')).value?.data as Json?)?['yatra']?['id'], 'amount_paise': amt, 'category': r['category'], 'description': r['description'], 'method': 'cash', 'spent_on': DateTime.now().toIso8601String().substring(0, 10)})) as Json)['id'] as String?, done: t('Sent for approval'));
            if (id == null || !context.mounted) return;
            final bill = await pickPaper(context, t('Add a photo of the bill'));
            if (bill != null && context.mounted) await act(context, () => ref.read(apiProvider).upload('/attachments/expense/$id', bill, 'bill.jpg'), done: t('Bill added'));
          }),
        ]);
      })),
    ]);
  }
}

class ScanTab extends ConsumerStatefulWidget {
  const ScanTab({super.key});
  @override
  ConsumerState<ScanTab> createState() => _ScanState();
}

class _ScanState extends ConsumerState<ScanTab> {
  final cam = MobileScannerController(detectionSpeed: DetectionSpeed.normal, detectionTimeoutMs: 350, formats: const [BarcodeFormat.qrCode]);
  ScanResult? res;
  String? last;
  DateTime lastAt = DateTime(2000);
  bool busy = false;
  @override
  void dispose() {
    unawaited(cam.dispose());
    super.dispose();
  }

  Future<void> onCode(String code, ScanDesk desk, Json pack, Json cp) async {
    // The same card held in front of the camera counts once.
    if (busy || code == last && DateTime.now().difference(lastAt).inSeconds < 4) return;
    busy = true;
    last = code;
    lastAt = DateTime.now();
    final r = await desk.scan(code, cp, duty: _duty(pack, cp));
    if (r.kind == ScanKind.ok) {
      unawaited(HapticFeedback.mediumImpact());
      unawaited(SystemSound.play(SystemSoundType.click));
    } else {
      unawaited(HapticFeedback.heavyImpact());
      unawaited(SystemSound.play(SystemSoundType.alert));
    }
    if (mounted) setState(() => res = r);
    busy = false;
    unawaited(ref.read(syncProvider.notifier).run());
  }

  @override
  Widget build(BuildContext context) => Data(packPath, (_, d) {
        final pack = d as Json, cp = _checkpoint(ref, pack), desk = ref.watch(deskProvider);
        if (cp == null || desk == null) return Empty(Icons.qr_code_scanner_rounded, t('Nothing to scan now'));
        final exp = _expected(pack, cp), marks = ref.watch(marksProvider(cp['id'])).value ?? const {}, r = res;
        return Column(children: [
          const SyncBar(),
          Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 10), child: CheckpointPicker(pack)),
          Expanded(child: Stack(fit: StackFit.expand, children: [
            MobileScanner(controller: cam, onDetect: (c) { final v = c.barcodes.firstOrNull?.rawValue; if (v != null) onCode(v, desk, pack, cp); }, errorBuilder: (_, e) => Empty(Icons.no_photography_outlined, t(e.errorCode == MobileScannerErrorCode.permissionDenied ? 'Camera permission is off' : 'Camera is not available'), text: t('You can mark people by name instead.'))),
            Center(child: Container(width: 230, height: 230, decoration: BoxDecoration(border: Border.all(color: Colors.white, width: 3), borderRadius: BorderRadius.circular(20)))),
            Positioned(top: 10, right: 10, child: IconButton.filled(style: IconButton.styleFrom(backgroundColor: C.deep, minimumSize: const Size(52, 52)), tooltip: t('Flashlight'), onPressed: () => cam.toggleTorch(), icon: const Icon(Icons.flashlight_on_rounded))),
            if (r != null) Positioned(left: 0, right: 0, bottom: 0, child: ResultBanner(r)),
          ])),
          Padding(padding: const EdgeInsets.all(12), child: Row(children: [Expanded(child: Text('${exp.where((x) => marks.containsKey(x['id'])).length} ${t('of')} ${exp.length} ${t('present')}', style: Theme.of(context).textTheme.titleLarge)), OutlinedButton.icon(onPressed: () => _manual(desk, pack, cp), icon: const Icon(Icons.keyboard_outlined), label: Text(t('Enter number')))])),
        ]);
      });

  Future<void> _manual(ScanDesk desk, Json pack, Json cp) async {
    final v = await askText(context, t('Yatri number'), t('Number on the card'), t('Mark present'), type: TextInputType.number);
    if (v == null || !mounted) return;
    final p = _list(pack['passengers']).where((x) => '${x['yatri_seq']}' == v || '${x['yatri_no']}'.toLowerCase() == v.toLowerCase()).firstOrNull;
    if (p == null) return snack(context, t('Not on your list'), bad: true);
    if (!await confirm(context, '${p['yatri_seq']}. ${p['full_name']}?', '${p['age']} ${t('years')}, ${t(nice(p['gender']))}', t('Mark present')) || !mounted) return;
    final r = await desk.manual(p, cp, duty: _duty(pack, cp));
    if (mounted) setState(() => res = r);
    unawaited(ref.read(syncProvider.notifier).run());
  }
}

class ResultBanner extends StatelessWidget {
  const ResultBanner(this.r, {super.key});
  final ScanResult r;
  @override
  Widget build(BuildContext context) {
    final (c, i) = switch (r.kind) { ScanKind.ok => (C.success, Icons.check_circle_rounded), ScanKind.duplicate => (C.warning, Icons.info_rounded), ScanKind.warning => (C.warning, Icons.warning_rounded), ScanKind.invalid => (C.error, Icons.cancel_rounded) };
    final p = r.passenger, detail = r.message == 'Wrong bus' ? '${t('Correct bus')}: ${r.detail}' : t(r.detail);
    return Semantics(liveRegion: true, child: Container(color: c, padding: const EdgeInsets.all(16), child: Row(children: [
      Icon(i, color: Colors.white, size: 44), const SizedBox(width: 14),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [Text(t(r.message), style: Theme.of(context).textTheme.titleLarge!.copyWith(color: Colors.white)), if (p != null) Text('${p['yatri_seq']}. ${p['full_name']}, ${p['age']}', style: const TextStyle(color: Colors.white, fontSize: 17)), if (detail.isNotEmpty) Text(detail, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600))])),
    ])));
  }
}

class PeopleTab extends ConsumerStatefulWidget {
  const PeopleTab({super.key});
  @override
  ConsumerState<PeopleTab> createState() => _PeopleState();
}

class _PeopleState extends ConsumerState<PeopleTab> {
  String q = '';
  bool missing = false;
  @override
  Widget build(BuildContext context) => Data(packPath, (_, d) {
        final pack = d as Json, cp = _checkpoint(ref, pack), desk = ref.watch(deskProvider);
        if (cp == null || desk == null) return Empty(Icons.groups_outlined, t('No yatris assigned to you'));
        final marks = ref.watch(marksProvider(cp['id'])).value ?? const {}, l = _expected(pack, cp).where((p) => (!missing || !marks.containsKey(p['id'])) && '${p['yatri_seq']} ${p['full_name']} ${p['yatri_no']} ${p['coach'] ?? ''}${p['berth'] == null ? '' : '-${p['berth']}'}'.toLowerCase().contains(q.toLowerCase())).toList()..sort((a, b) => (a['yatri_seq'] as int).compareTo(b['yatri_seq'] as int));
        return Column(children: [
          const SyncBar(),
          Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 4), child: Column(children: [CheckpointPicker(pack), const SizedBox(height: 10), TextField(onChanged: (v) => setState(() => q = v), decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: t('Yatri number or name')))])),
          Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: FilterChip(label: Text(t('Only people not marked')), selected: missing, onSelected: (v) => setState(() => missing = v)))),
          Expanded(child: ListView.separated(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), itemCount: l.length, separatorBuilder: (_, _) => const Divider(height: 1), itemBuilder: (_, i) {
            final p = l[i], m = marks[p['id']], bus = _list(p['buses']).where((b) => b['stay_id'] == cp['stay_id']).firstOrNull;
            return ListTile(contentPadding: EdgeInsets.zero, leading: CircleAvatar(backgroundColor: m == null ? C.sand : C.success, foregroundColor: m == null ? C.maroon : Colors.white, child: FittedBox(child: Padding(padding: const EdgeInsets.all(5), child: Text('${p['yatri_seq']}')))), title: Text('${p['full_name']}, ${p['age']}'), subtitle: Text([if (p['coach'] != null) '${p['coach'] ?? ''}${p['berth'] == null ? '' : '-${p['berth']}'}', if (bus != null) '${t('Bus')} ${bus['bus']}, ${bus['seat'] == null ? t('With family') : '${t('seat')} ${bus['seat']}'}', if (p['needs_assistance'] == true) t('Needs help while walking')].join('  •  ')), trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(tooltip: t('Call'), icon: const Icon(Icons.call_outlined), onPressed: () => call(context, p['phone'] ?? p['contact_phone'])),
              if (m == null) FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(48, 44), padding: const EdgeInsets.symmetric(horizontal: 12)), onPressed: () async { await desk.manual(p, cp, duty: _duty(pack, cp)); unawaited(ref.read(syncProvider.notifier).run()); }, child: Text(t('Present'))) else Icon(m.synced ? Icons.check_circle_rounded : Icons.schedule_send_rounded, color: C.success, semanticLabel: t(m.synced ? 'Present' : 'Waiting to be sent')),
            ]));
          })),
        ]);
      });
}
