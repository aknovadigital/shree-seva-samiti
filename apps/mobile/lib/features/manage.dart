import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../core/api.dart';
import '../core/i18n.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import 'help.dart';

class YatraPick extends Notifier<String?> {
  @override
  String? build() => ref.read(prefsProvider).getString('yatra');
  void pick(String id) {
    state = id;
    ref.read(prefsProvider).setString('yatra', id);
  }
}

final yatraPickProvider = NotifierProvider<YatraPick, String?>(YatraPick.new);

/// Builds with the yatra the person is working on.
class WithYatra extends ConsumerWidget {
  const WithYatra(this.builder, {super.key});
  final Widget Function(Json yatra, Widget picker) builder;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Data('/public/yatras', (_, d) {
        final l = (d as List).cast<Json>(), id = ref.watch(yatraPickProvider);
        if (l.isEmpty) return Empty(Icons.temple_hindu_outlined, t('No yatra found'));
        final y = l.where((y) => y['id'] == id).firstOrNull ?? l.where((y) => y['code'] == 'VAC27').firstOrNull ?? l.first;
        return builder(y, DropdownButtonFormField<String>(isExpanded: true, initialValue: y['id'], decoration: InputDecoration(labelText: t('Yatra')), items: [for (final x in l) DropdownMenuItem(value: x['id'], child: Text('${x['name']}', overflow: TextOverflow.ellipsis))], onChanged: (v) => ref.read(yatraPickProvider.notifier).pick(v!)));
      });
}

class ManageHome extends ConsumerWidget {
  const ManageHome({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final can = ref.watch(sessionProvider).value?.can ?? (_) => false, tt = Theme.of(context).textTheme;
    return WithYatra((y, picker) => Data('/dashboard?yatra=${y['id']}', key: ValueKey(y['id']), (_, d) {
      final c = d['counts'] as Json, m = d['money'] as Json?, a = d['allocation'] as Json;
      Widget stat(String l, Object? v, {String? to, Color? color}) => Panel(onTap: to == null ? null : () => context.push(to), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t(l), style: const TextStyle(color: C.muted)), FittedBox(child: Text('$v', style: tt.headlineSmall!.copyWith(color: color)))]));
      return Body(onRefresh: () => ref.read(dataProvider('/dashboard?yatra=${y['id']}').notifier).refresh(), [
        picker,
        if ((c['emergencies'] ?? 0) > 0 && can('emergency.view')) BigButton(Icons.sos_rounded, '${c['emergencies']} ${t('open emergencies')}', () => context.push('/emergencies'), color: C.error, ink: Colors.white),
        Grid2([
          stat('Yatris', c['full_tickets']), stat('Minors', c['minors']), stat('Children', c['children']), stat('Everyone', c['passengers']),
          stat('Bookings', c['bookings'], to: can('booking.view') ? '/find-bookings' : null), stat('Berths available', c['available']), stat('Waiting list', c['waiting']),
          stat('Senior citizens', c['seniors']), stat('Without a berth', ((a['eligible'] as int) - (a['train'] as int)).clamp(0, 1 << 30)),
        ]),
        if (m != null) Panel(title: t('Money'), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Pair(t('Total'), money(m['expected'])), Pair(t('Received'), money(m['collected']), color: C.success), Pair(t('To collect'), money(m['outstanding']), color: C.error), const SizedBox(height: 8), Progress((m['expected'] as int) == 0 ? 0 : (m['collected'] as int) / (m['expected'] as int))])),
        Grid2([
          if (can('booking.create')) BigButton(Icons.add_circle_outline_rounded, t('New booking'), () => context.push('/book/${y['id']}')),
          if (can('attendance.view')) BigButton(Icons.monitor_heart_outlined, t('Control room'), () => context.push('/control')),
          if (can('announcement.create')) BigButton(Icons.campaign_outlined, t('Send a message'), () => context.push('/announce')),
          if (can('emergency.view')) BigButton(Icons.sos_rounded, t('Emergencies'), () => context.push('/emergencies')),
        ]),
      ]);
    }));
  }
}

class SearchTab extends ConsumerStatefulWidget {
  const SearchTab({super.key});
  @override
  ConsumerState<SearchTab> createState() => _SearchState();
}

class _SearchState extends ConsumerState<SearchTab> {
  String q = '';
  @override
  Widget build(BuildContext context) => WithYatra((y, _) => Column(children: [
        Padding(padding: const EdgeInsets.all(16), child: TextField(autofocus: false, textInputAction: TextInputAction.search, onSubmitted: (v) => setState(() => q = v.trim()), decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: t('Yatri number, form, name or mobile')))),
        Expanded(child: q.isEmpty ? Empty(Icons.person_search_outlined, t('Find any yatri or booking')) : Data('/search?yatra=${y['id']}&q=${Uri.encodeQueryComponent(q)}', key: ValueKey(q), (_, d) => (d as List).isEmpty ? Empty(Icons.search_off_rounded, t('Nothing found')) : ListView(padding: const EdgeInsets.symmetric(horizontal: 16), children: [for (final r in d.cast<Json>()) ListTile(contentPadding: EdgeInsets.zero, title: Text('${r['title']}', style: const TextStyle(fontWeight: FontWeight.w600)), subtitle: Text('${t('${r['type']}')}  •  ${r['sub']}'), trailing: const Icon(Icons.chevron_right_rounded), onTap: () => context.push('/booking/${r['id']}'))]))),
      ]));
}

class FindBookings extends StatelessWidget {
  const FindBookings({super.key});
  @override
  Widget build(BuildContext context) => Screen(t('Bookings'), WithYatra((y, picker) => Data('/list/bookings?yatra=${y['id']}&size=100', key: ValueKey(y['id']), (_, d) => Body([picker, for (final b in (d['rows'] as List).cast<Json>()) Panel(title: '${t('Form No.')} ${b['form_no']}: ${b['contact_name']}', trailing: Status(b['status']), onTap: () => context.push('/booking/${b['id']}'), child: Text(['${b['pax']} ${t('yatris')}', t('${b['category']}'), if (b['balance_paise'] != null) '${t('Balance')} ${money(b['balance_paise'])}'].join('  •  ')))]))));
}

class ApprovalsTab extends ConsumerWidget {
  const ApprovalsTab({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final can = ref.watch(sessionProvider).value?.can ?? (_) => false, api = ref.read(apiProvider);
    return WithYatra((y, picker) {
      final q = 'yatra=${y['id']}&size=50';
      Widget group(String title, String path, Widget Function(Json) row) => Data(path, (_, d) {
            final l = (d['rows'] as List).cast<Json>();
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Text('${t(title)} (${l.length})', style: Theme.of(context).textTheme.titleLarge), const SizedBox(height: 8), if (l.isEmpty) Text(t('Nothing waiting'), style: const TextStyle(color: C.muted)), for (final x in l) Padding(padding: const EdgeInsets.only(bottom: 10), child: row(x))]);
          });
      Widget buttons(String base, String list, String yes) => Padding(padding: const EdgeInsets.only(top: 12), child: Row(children: [
            Expanded(child: OutlinedButton(onPressed: () async { if (await confirm(context, t('Reject this?'), '', t('Reject'), danger: true) && context.mounted) await act(context, () async { await api.post('$base/reject'); await ref.read(dataProvider(list).notifier).refresh(); }, done: t('Saved')); }, child: Text(t('Reject')))), const SizedBox(width: 10),
            Expanded(child: FilledButton(onPressed: () async { if (await confirm(context, '$yes?', '', yes) && context.mounted) await act(context, () async { await api.post('$base/${base.startsWith('/payments') ? 'verify' : 'approve'}'); await ref.read(dataProvider(list).notifier).refresh(); }, done: t('Saved')); }, child: Text(yes))),
          ]));
      final req = '/list/change_requests?$q&f.status=pending', exp = '/list/expenses?$q&f.status=pending', pay = '/list/payments?$q&f.status=pending', bk = '/list/bookings?$q&f.status=pending_verification';
      return Body(key: ValueKey(y['id']), [
        picker,
        if (can('booking.approve') && can('booking.view')) ...[
          group('Bookings to confirm', bk, (x) => Panel(title: '${x['contact_name']}', onTap: () => context.push('/booking/${x['id']}'), trailing: const Icon(Icons.chevron_right_rounded), child: Text('${t('Form No.')} ${x['form_no']}, ${x['pax']} ${t('yatris')}'))),
          group('Yatri requests', req, (x) => Panel(title: '${t(nice(x['kind']))}: ${x['full_name'] ?? x['ref']}', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${x['detail'] ?? ''}'), buttons('/requests/${x['id']}', req, t('Approve'))]))),
        ],
        if (can('payment.view') && can('payment.approve')) group('Payments to check', pay, (x) => Panel(title: '${money(x['amount_paise'])}, ${x['contact_name']}', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${t(nice(x['method']))} ${x['txn_ref'] ?? ''}'), buttons('/payments/${x['id']}', pay, t('Payment cleared'))]))),
        if (can('expense.view') && can('expense.approve')) group('Expenses to approve', exp, (x) => Panel(title: '${money(x['amount_paise'])}, ${x['category']}', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${x['description'] ?? ''}, ${x['submitted_by'] ?? ''}'), buttons('/expenses/${x['id']}', exp, t('Approve'))]))),
        if (!can('booking.approve') && !can('payment.approve') && !can('expense.approve')) Empty(Icons.task_alt_rounded, t('Nothing to approve with this login')),
      ]);
    });
  }
}

class EmergenciesPage extends ConsumerWidget {
  const EmergenciesPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const path = '/list/emergencies?size=50';
    final can = ref.watch(sessionProvider).value?.can ?? (_) => false;
    return Screen(t('Emergencies'), Data(path, (_, d) => Body(onRefresh: () => ref.read(dataProvider(path).notifier).refresh(), [
      if ((d['rows'] as List).isEmpty) Empty(Icons.verified_user_outlined, t('No emergencies')),
      for (final e in (d['rows'] as List).cast<Json>()) EmergencyTile({...e, 'passenger': e['full_name'] ?? e['passenger']}, actions: [
        if (e['phone'] != null) OutlinedButton.icon(onPressed: () => call(context, e['phone']), icon: const Icon(Icons.call_rounded), label: Text(t('Call'))),
        if (can('emergency.assign') && e['status'] != 'resolved') OutlinedButton.icon(icon: const Icon(Icons.person_add_alt_1_outlined), label: Text(t('Send a volunteer')), onPressed: () async {
          final people = <Json>[];
          await act(context, () async => people.addAll(((await ref.read(apiProvider).get('/refs/volunteer_people')) as List).cast<Json>()));
          if (people.isEmpty || !context.mounted) return;
          final who = await showModalBottomSheet<String>(context: context, isScrollControlled: true, builder: (x) => SafeArea(child: SizedBox(height: MediaQuery.sizeOf(x).height * .7, child: ListView(children: [Padding(padding: const EdgeInsets.all(16), child: Text(t('Send a volunteer'), style: Theme.of(x).textTheme.titleLarge)), for (final p in people) ListTile(minTileHeight: 52, title: Text('${p['label']}'), onTap: () => Navigator.pop(x, '${p['value']}'))]))));
          if (who != null && context.mounted) await act(context, () async { await ref.read(apiProvider).patch('/emergency/${e['id']}', {'assigned_to': who}); await ref.read(dataProvider(path).notifier).refresh(); }, done: t('Saved'));
        }),
        if (can('emergency.edit') && e['status'] != 'resolved') FilledButton(onPressed: () async {
          final open = e['status'] == 'open', note = open ? '' : await askText(context, t('Is this fully solved?'), t('What was done'), t('Mark as solved'));
          if (note != null && context.mounted) await act(context, () async { await ref.read(apiProvider).patch('/emergency/${e['id']}', {'status': open ? 'acknowledged' : 'resolved', if (!open) 'note': note}); await ref.read(dataProvider(path).notifier).refresh(); }, done: t('Saved'));
        }, child: Text(t(e['status'] == 'open' ? 'I have seen this' : 'Mark as solved'))),
      ]),
    ])));
  }
}

class ControlPage extends StatelessWidget {
  const ControlPage({super.key});
  @override
  Widget build(BuildContext context) => Screen(t('Control room'), WithYatra((y, picker) => Data('/control-room?yatra=${y['id']}', key: ValueKey(y['id']), (_, d) {
        final l = d['live'] as Json, tt = Theme.of(context).textTheme, total = d['passengers'] as int;
        return Body([
          picker,
          Panel(color: C.deep, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(l['active'] == true ? '${t('Day')} ${l['day']} ${t('of')} ${l['total_days']}' : t('Not started'), style: const TextStyle(color: Color(0xFFF3DFC0))), Text(l['today'] == null ? '${y['name']}' : tr(l['today'], 'title'), style: tt.headlineSmall!.copyWith(color: Colors.white)), if (l['current'] != null) Text('${t('Now')}: ${tr(l['current'], 'title')}', style: const TextStyle(color: Colors.white))])),
          Panel(title: t('Attendance today'), child: Column(children: [for (final c in (d['checkpoints'] as List).cast<Json>()) Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Row(children: [Expanded(child: Text(tn(c['name']))), Text('${c['present']} / $total', style: const TextStyle(fontWeight: FontWeight.w600))]), const SizedBox(height: 5), Progress(total == 0 ? 0 : c['present'] / total, color: C.success)])), if ((d['checkpoints'] as List).isEmpty) Text(t('Nothing planned today'))])),
          Pair(t('Volunteers on duty'), '${d['volunteers']}'),
          for (final e in (d['emergencies'] as List).cast<Json>()) EmergencyTile({...e, 'passenger': e['full_name'] ?? e['passenger']}),
        ]);
      })));
}

class AnnouncePage extends ConsumerStatefulWidget {
  const AnnouncePage({super.key});
  @override
  ConsumerState<AnnouncePage> createState() => _AnnounceState();
}

class _AnnounceState extends ConsumerState<AnnouncePage> {
  final c = {for (final k in ['title', 'body', 'title_gu', 'body_gu', 'title_hi', 'body_hi']) k: TextEditingController()};
  bool urgent = false, ack = false, langs = false;
  @override
  Widget build(BuildContext context) {
    final can = ref.watch(sessionProvider).value?.can ?? (_) => false;
    Widget f(String k, String l, [int n = 1]) => TextField(controller: c[k], maxLines: n, decoration: InputDecoration(labelText: l));
    return Screen(t('Send a message'), WithYatra((y, picker) => Body([
      picker, f('title', t('Title')), f('body', t('Message'), 4),
      SwitchListTile(contentPadding: EdgeInsets.zero, value: langs, onChanged: (v) => setState(() => langs = v), title: Text(t('Also write in Gujarati and Hindi'))),
      if (langs) ...[f('title_gu', 'શીર્ષક'), f('body_gu', 'સંદેશ', 3), f('title_hi', 'शीर्षक'), f('body_hi', 'संदेश', 3)],
      SwitchListTile(contentPadding: EdgeInsets.zero, value: urgent, onChanged: (v) => setState(() => urgent = v), title: Text(t('Urgent'))),
      SwitchListTile(contentPadding: EdgeInsets.zero, value: ack, onChanged: (v) => setState(() => ack = v), title: Text(t('Ask people to confirm they read it'))),
      FilledButton(onPressed: !can('announcement.publish') ? null : () async {
        if (c['title']!.text.trim().isEmpty || c['body']!.text.trim().isEmpty) return snack(context, t('Write a title and a message'), bad: true);
        final api = ref.read(apiProvider);
        Json? n;
        if (!await act(context, () async => n = await api.post('/announcements/audience', {'yatra_id': y['id'], 'target_type': 'yatra', 'target_id': y['id']}) as Json) || !context.mounted) return;
        if (!await confirm(context, t('Send now?'), '${n!['accounts']} ${t('app accounts will get this message.')}', t('Send now')) || !context.mounted) return;
        final ok = await act(context, () async {
          final r = await api.post('/announcements', {'yatra_id': y['id'], 'target_type': 'yatra', 'target_id': y['id'], 'channels': ['inapp'], 'priority': urgent ? 'urgent' : 'normal', 'needs_ack': ack, 'pinned': false, for (final e in c.entries) e.key: e.value.text.trim().isEmpty ? null : e.value.text.trim()}) as Json;
          await api.post('/announcements/${r['id']}/send');
        }, done: t('Message sent'));
        if (ok && context.mounted) context.pop();
      }, child: Text(t('Send now'))),
    ])));
  }
}
