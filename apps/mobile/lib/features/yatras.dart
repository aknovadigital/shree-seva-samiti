import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import '../core/api.dart';
import '../core/i18n.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import 'booking.dart' show canBook;
import 'onboarding.dart' show orgName;

class YatrasTab extends ConsumerStatefulWidget {
  const YatrasTab({super.key});
  @override
  ConsumerState<YatrasTab> createState() => _YatrasState();
}

class _YatrasState extends ConsumerState<YatrasTab> {
  String f = 'All', q = '';
  @override
  Widget build(BuildContext context) => Data('/public/yatras', (_, d) {
        final all = (d as List).cast<Json>();
        final l = all.where((y) => switch (f) { 'Open' => y['status'] == 'registration_open', 'Completed' => y['status'] == 'completed', _ => true } && '${y['name']} ${(y['stops'] as List? ?? []).join(' ')}'.toLowerCase().contains(q.toLowerCase())).toList();
        return Body(onRefresh: () => ref.read(dataProvider('/public/yatras').notifier).refresh(), [
          TextField(onChanged: (v) => setState(() => q = v), decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: t('Search yatra or place'))),
          Wrap(spacing: 8, children: [for (final x in ['All', 'Open', 'Completed']) ChoiceChip(label: Text(t(x)), selected: f == x, onSelected: (_) => setState(() => f = x))]),
          if (l.isEmpty) Empty(Icons.temple_hindu_outlined, t('No yatra found')),
          for (final y in l) YatraCard(y),
        ]);
      });
}

class YatraCard extends StatelessWidget {
  const YatraCard(this.y, {super.key});
  final Json y;
  @override
  Widget build(BuildContext context) => Panel(
      padding: EdgeInsets.zero,
      onTap: () => context.push('/yatra/${y['id']}'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Scene(y['cover'], height: 128),
        Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${y['name']}', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 4),
              Text('${day(y['start_date'])} - ${day(y['end_date'])}', style: const TextStyle(color: C.muted)),
              const SizedBox(height: 4),
              Text((y['stops'] as List? ?? []).map(tn).join(', '), maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 12),
              Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Status(y['status']),
                if (y['from_paise'] != null) Text('${t('From')} ${money(y['from_paise'])}', style: const TextStyle(fontWeight: FontWeight.w600)),
                if (y['status'] == 'registration_open' && y['from_paise'] != null) Text('${y['available']} ${t('seats left')}', style: const TextStyle(color: C.success, fontWeight: FontWeight.w600)),
              ]),
            ])),
      ]));
}

class YatraPage extends ConsumerWidget {
  const YatraPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final y = ref.watch(dataProvider('/public/yatras/$id')).value?.data as Json?, tt = Theme.of(context).textTheme;
    final open = y?['status'] == 'registration_open' && (ref.watch(sessionProvider).value?.role ?? Role.guest) != Role.volunteer;
    return Screen(t('Yatra details'), Data('/public/yatras/$id', (_, _) => Body([
      ClipRRect(borderRadius: BorderRadius.circular(14), child: Scene(y!['cover'], height: 170)),
      Text('${y['name']}', style: tt.headlineSmall),
      Text('${day(y['start_date'])} - ${day(y['end_date'])}  •  ${(y['days'] as List).length} ${t('days')}'),
      if ('${y['description'] ?? ''}'.isNotEmpty) Text('${y['description']}', style: const TextStyle(height: 1.5)),
      Panel(title: t('Travel category and price'), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if ((y['categories'] as List).isEmpty) Text(t('Prices will be shared soon')),
        for (final c in (y['categories'] as List).cast<Json>()) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t('${c['name']}'), style: tt.titleMedium), Text('${t('Minor')} (${y['child_max_age'] + 1}-${y['minor_max_age']}): ${money(c['minor_paise'])}\n${t('Child')} (0-${y['child_max_age']}): ${money(c['child_paise'])}', style: const TextStyle(color: C.muted))])),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text(money(c['adult_paise']), style: tt.titleMedium), if (open) Text(c['available'] > 0 ? '${c['available']} ${t('seats left')}' : t('Waiting list'), style: TextStyle(color: c['available'] > 0 ? C.success : C.warning))]),
        ])),
      ])),
      if ((y['stops'] as List).isNotEmpty) Panel(title: t('Places'), child: Column(children: [
        for (final s in (y['stops'] as List).cast<Json>()) ListTile(contentPadding: EdgeInsets.zero, leading: CircleAvatar(backgroundColor: C.sand, foregroundColor: C.maroon, child: Text('${s['seq']}')), title: Text(tr(s, 'name')), subtitle: Text('${t('Day')} ${s['from_day']}${s['to_day'] > s['from_day'] ? ' - ${s['to_day']}' : ''}  •  ${s['bus_provided'] == false ? t('No bus here') : t('Bus included')}${s['overnight'] == true ? '  •  ${t('Hotel stay')}' : ''}')),
      ])),
      Text(t('Day by day'), style: tt.titleLarge),
      Card(clipBehavior: Clip.antiAlias, child: Column(children: [
        for (final d in (y['days'] as List).cast<Json>()) ExpansionTile(shape: const Border(), title: Text('${t('Day')} ${d['day_no']}: ${tr(d, 'title')}', style: tt.titleMedium), subtitle: Text(day(d['date'])), childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12), children: [
          for (final a in (d['activities'] as List).cast<Json>()) TimeRow(a),
          if ((d['activities'] as List).isEmpty) Text(t('Timetable will be shared soon')),
        ]),
      ])),
      if ((y['stations'] as List).isNotEmpty) Panel(title: t('Boarding stations'), child: Column(children: [for (final s in (y['stations'] as List).cast<Json>()) Pair(tn(s['name']), dayTime(s['departs_at']))])),
      if ((y['included'] as List).isNotEmpty) Panel(title: t('Included'), child: _Bullets(y['included'], Icons.check_circle_outline_rounded, C.success)),
      if ((y['excluded'] as List).isNotEmpty) Panel(title: t('Not included'), child: _Bullets(y['excluded'], Icons.remove_circle_outline_rounded, C.muted)),
      Panel(title: t('If you cancel'), child: Column(children: [for (final r in (y['cancellation_rules'] as List).cast<Json>()) Pair('${r['days_before']} ${t('days or more before departure')}', '${r['percent']}% ${t('charge')}')])),
      if (y['instructions'] != null) Panel(title: t('Instructions'), child: Text('${y['instructions']}')),
    ])), actions: [
      IconButton(tooltip: t('Share'), icon: const Icon(Icons.share_outlined), onPressed: y == null ? null : () => SharePlus.instance.share(ShareParams(text: '${orgName()}\n${y['name']}\n${day(y['start_date'])} - ${day(y['end_date'])}\n${(y['stops'] as List).map((s) => tr(s, 'name')).join(', ')}${(y['categories'] as List).isEmpty ? '' : '\n${t('From')} ${money((y['categories'] as List).map((c) => c['adult_paise'] as int).reduce((a, b) => a < b ? a : b))}'}'))),
    ], bottom: !open || y == null ? null : !canBook(y) ? Text(t('Booking will start soon'), textAlign: TextAlign.center, style: tt.titleMedium) : FilledButton(onPressed: () => ref.read(sessionProvider).value?.me == null ? context.push('/login') : context.push('/book/$id'), child: Text(t('Book this yatra'))));
  }
}



class _Bullets extends StatelessWidget {
  const _Bullets(this.list, this.icon, this.color);
  final dynamic list;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Column(children: [for (final x in (list as List)) Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, size: 20, color: color), const SizedBox(width: 10), Expanded(child: Text(t('$x')))]))]);
}

const kindIcons = {'boarding': Icons.directions_walk_rounded, 'train': Icons.train_rounded, 'breakfast': Icons.free_breakfast_outlined, 'lunch': Icons.lunch_dining_outlined, 'dinner': Icons.dinner_dining_outlined, 'bus': Icons.directions_bus_rounded, 'hotel': Icons.hotel_outlined, 'darshan': Icons.temple_hindu_outlined};

class TimeRow extends StatelessWidget {
  const TimeRow(this.a, {super.key, this.now = false});
  final Json a;
  final bool now;
  @override
  Widget build(BuildContext context) => Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      decoration: BoxDecoration(color: now ? const Color(0xFFFBE0CB) : null, borderRadius: BorderRadius.circular(10)),
      child: Row(children: [
        Icon(kindIcons[a['kind']] ?? Icons.schedule_rounded, color: C.maroon, size: 22),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(tr(a, 'title'), style: const TextStyle(fontWeight: FontWeight.w600)), if (a['location'] != null) Text('${a['location']}', style: const TextStyle(color: C.muted))])),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text(clock(a['time']), style: const TextStyle(fontWeight: FontWeight.w600)), if ((a['delay_minutes'] ?? 0) > 0) Text('${t('Late by')} ${a['delay_minutes']} ${t('min')}', style: const TextStyle(color: C.error))]),
      ]));
}
