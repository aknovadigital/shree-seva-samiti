import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../core/api.dart';
import '../core/i18n.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import 'cards.dart';
import 'find.dart';
import 'yatras.dart';

class YatriHome extends ConsumerWidget {
  const YatriHome({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).value?.me;
    if (me == null) return const _GuestHome();
    return Data('/my/bookings', (_, d) {
      final l = (d as List).cast<Json>();
      final active = l.where((b) => b['yatra_status'] == 'in_progress' && !const {'cancelled', 'waiting_list'}.contains(b['status'])).firstOrNull;
      if (active != null) return JourneyHome(active);
      final next = l.where((b) => b['yatra_status'] != 'completed' && b['status'] != 'cancelled').toList(), past = l.where((b) => b['yatra_status'] == 'completed').toList();
      final senior = ref.watch(settingsProvider).senior;
      return Body(onRefresh: () => ref.read(dataProvider('/my/bookings').notifier).refresh(), [
        Text('${t('Jai Shree Krishna')}, ${'${me['full_name']}'.split(' ').first}', style: Theme.of(context).textTheme.headlineSmall),
        for (final b in next) _Upcoming(b),
        if (next.isEmpty) ...[
          Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t('You have no upcoming yatra'), style: Theme.of(context).textTheme.titleLarge), const SizedBox(height: 6), Text(t('Choose a yatra to book for you and your family.')), const SizedBox(height: 14), FilledButton(onPressed: () => context.push('/yatras'), child: Text(t('See yatras')))])),
        ],
        if (next.any((b) => const {'confirmed', 'partially_cancelled'}.contains(b['status']))) const QuickFind(),
        if (!senior) Grid2([BigButton(Icons.checklist_rounded, t('Packing list'), () => context.push('/checklist')), BigButton(Icons.support_agent_rounded, t('Help'), () => context.push('/help'))]) else BigButton(Icons.support_agent_rounded, t('Help'), () => context.push('/help')),
        for (final b in past) Panel(title: '${b['yatra']}', trailing: const Status('completed'), onTap: () => context.push('/booking/${b['id']}'), child: Row(children: [Expanded(child: Text('${t('Completed on')} ${day(b['end_date'])}')), TextButton(onPressed: () => context.push('/feedback/${b['yatra_id']}'), child: Text(t('Give feedback')))])),
      ]);
    });
  }
}

class _GuestHome extends StatelessWidget {
  const _GuestHome();
  @override
  Widget build(BuildContext context) => Data('/public/yatras', (_, d) => Body([
        Panel(padding: EdgeInsets.zero, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const Scene('ayodhya', height: 150), Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Text(t('Travel together in seva and devotion'), style: Theme.of(context).textTheme.headlineSmall), const SizedBox(height: 6), Text(t('Log in to book, see your Yatri card and get live updates.')), const SizedBox(height: 14), FilledButton(onPressed: () => context.push('/login'), child: Text(t('Log in')))]))])),
        Text(t('Upcoming yatras'), style: Theme.of(context).textTheme.titleLarge),
        if ((d as List).isEmpty) Empty(Icons.temple_hindu_outlined, t('No yatra found')),
        for (final y in d.cast<Json>().where((y) => y['status'] != 'completed')) YatraCard(y),
      ]));
}

class _Upcoming extends StatelessWidget {
  const _Upcoming(this.b);
  final Json b;
  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme, days = DateTime.parse(b['start_date']).difference(DateUtils.dateOnly(DateTime.now())).inDays, due = b['balance_paise'] as int, wait = b['status'] == 'waiting_list';
    return Panel(
        padding: EdgeInsets.zero,
        onTap: () => context.push('/booking/${b['id']}'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Stack(children: [
            Scene(b['cover'], height: 136),
            if (days > 0) Positioned(left: 12, top: 12, child: Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6), decoration: BoxDecoration(color: C.deep, borderRadius: BorderRadius.circular(12)), child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [Text('$days', style: tt.headlineSmall!.copyWith(color: Colors.white)), const SizedBox(width: 6), Text(t('days to go'), style: const TextStyle(color: Color(0xFFF3DFC0)))]))),
          ]),
          Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${b['yatra']}', style: tt.titleLarge),
                const SizedBox(height: 4),
                Text('${day(b['start_date'])}  •  ${b['pax']} ${t('yatris')}  •  ${t('${b['category']}')}'),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [Status(b['status']), if (!wait) Status(b['payment_status'])]),
                if (wait) Padding(padding: const EdgeInsets.only(top: 10), child: Text(t('You will get a message when seats are available.'))),
                if (!wait && due > 0) ...[const SizedBox(height: 14), Progress((b['received_paise'] as int) / (b['net_paise'] as int)), const SizedBox(height: 8), Text('${money(due)} ${t('to pay by')} ${day(b['payment_deadline'])}', style: const TextStyle(fontWeight: FontWeight.w600)), const SizedBox(height: 10), FilledButton(onPressed: () => context.push('/pay/${b['id']}'), child: Text(t('Pay now')))],
              ])),
        ]));
  }
}

class QuickFind extends ConsumerWidget {
  const QuickFind({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dataProvider('/my/cards')).value?.data;
    if (d == null) return const SizedBox.shrink();
    final cards = currentCards(d);
    if (cards.isEmpty) return const SizedBox.shrink();
    final c = chosen(ref, cards), live = ref.watch(dataProvider('/live?yatra=${c['yatra_id']}')).value?.data as Json?, s = stayNow(c, live), b = s?['bus'] as Json?, h = s?['hotel'] as Json?;
    return Column(children: [
      if (cards.length > 1) Padding(padding: const EdgeInsets.only(bottom: 10), child: Align(alignment: Alignment.centerLeft, child: PersonPicker(cards))),
      Grid2([
        BigButton(Icons.train_rounded, t('My train'), () => context.push('/train'), sub: c['coach'] == null ? t('Not given yet') : '${c['coach']}, ${c['berth'] == null ? t('With family') : '${t('berth')} ${c['berth']}'}'),
        BigButton(Icons.directions_bus_rounded, t('My bus'), () => context.push('/bus'), sub: s?['bus_provided'] == false ? t('No bus here') : b == null ? t('Not given yet') : '${t('Bus')} ${b['number']}, ${b['seat'] == null ? t('With family') : '${t('seat')} ${b['seat']}'}'),
        BigButton(Icons.hotel_rounded, t('My hotel'), () => context.push('/hotel'), sub: h == null ? t('Not given yet') : '${t('Room')} ${h['room']}'),
        BigButton(Icons.badge_outlined, t('My card'), () => context.push('/card'), sub: '${t('Yatri No.')} ${c['yatri_seq']}'),
      ]),
    ]);
  }
}

class JourneyHome extends ConsumerWidget {
  const JourneyHome(this.b, {super.key});
  final Json b;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = '/live?yatra=${b['yatra_id']}', tt = Theme.of(context).textTheme, senior = ref.watch(settingsProvider).senior;
    return Data(path, (_, d) {
      final l = d as Json, today = l['today'] as Json?, cur = l['current'] as Json?, next = l['next'] as Json?, stop = l['next_destination'] as Json?;
      final place = today == null ? '' : (today['destination'] == null ? tr(today, 'title') : tr(today, 'destination'));
      final say = '${t('Day')} ${l['day']}. $place. ${cur == null ? '' : '${t('Now')}: ${tr(cur, 'title')}.'} ${next == null ? '' : '${t('Next')}: ${tr(next, 'title')}, ${clock(next['time'])}.'}';
      return Body(onRefresh: () => ref.read(dataProvider(path).notifier).refresh(), [
        Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: C.deep, borderRadius: BorderRadius.circular(16)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Scene(today?['motif'], height: senior ? 90 : 124),
              Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [Expanded(child: Text('${t('Day')} ${l['day']} ${t('of')} ${l['total_days']}  •  ${clock(l['now'])}', style: const TextStyle(color: Color(0xFFF3DFC0), fontWeight: FontWeight.w600))), SpeakButton(say, color: Colors.white)]),
                    Text(place, style: tt.headlineMedium!.copyWith(color: Colors.white)),
                    const SizedBox(height: 10),
                    if (cur != null) Text('${t('Now')}: ${tr(cur, 'title')}', style: tt.titleLarge!.copyWith(color: Colors.white)),
                    if (next != null) Text('${t('Next')}: ${tr(next, 'title')}, ${clock(next['time'])}${(next['delay_minutes'] ?? 0) > 0 ? ' (${t('Late by')} ${next['delay_minutes']} ${t('min')})' : ''}', style: const TextStyle(color: Color(0xFFF3DFC0), fontSize: 16)),
                  ])),
            ])),
        BigButton(Icons.sos_rounded, t('Emergency help'), () => context.push('/sos'), color: C.error, ink: Colors.white),
        const QuickFind(),
        if (!senior) ...[
          Panel(title: t("Today's plan"), child: Column(children: [for (final a in (l['activities'] as List).cast<Json>()) TimeRow(a, now: a['id'] == cur?['id']), if ((l['activities'] as List).isEmpty) Text(t('Timetable will be shared soon'))])),
          Grid2([BigButton(Icons.groups_rounded, t('My family'), () => context.push('/family-status')), BigButton(Icons.support_agent_rounded, t('Help'), () => context.push('/help')), BigButton(Icons.checklist_rounded, t('Packing list'), () => context.push('/checklist')), BigButton(Icons.receipt_long_outlined, t('My booking'), () => context.push('/booking/${b['id']}'))]),
          if (stop != null) Text('${t('Next place')}: ${tr(stop, 'name')}, ${t('Day')} ${stop['from_day']}', textAlign: TextAlign.center, style: const TextStyle(color: C.muted)),
        ] else
          BigButton(Icons.support_agent_rounded, t('Help'), () => context.push('/help')),
        if (l['simulated'] == true) Text(t('Practice journey. Time and place are simulated.'), textAlign: TextAlign.center, style: const TextStyle(color: C.muted)),
      ]);
    });
  }
}

class FamilyStatus extends ConsumerWidget {
  const FamilyStatus({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Screen(t('My family'), Data('/my/cards', (_, d) {
        final cards = currentCards(d);
        if (cards.isEmpty) return Empty(Icons.groups_outlined, t('No confirmed booking yet'));
        final live = ref.watch(dataProvider('/live?yatra=${cards.first['yatra_id']}')).value?.data as Json?;
        return Body(onRefresh: () => ref.read(dataProvider('/my/cards').notifier).refresh(), [
          for (final c in cards)
            Builder(builder: (_) {
              final a = c['last_attendance'] as Json?, s = stayNow(c, live), b = s?['bus'] as Json?, h = s?['hotel'] as Json?;
              return Panel(title: '${c['yatri_seq']}. ${c['full_name']}', trailing: a == null ? null : Status(a['status']), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(a == null ? t('Not checked in yet') : '${t('Last seen')}: ${a['name']}, ${dayTime(a['at'])}'),
                const SizedBox(height: 6),
                Text([if (c['coach'] != null) '${c['coach']}${c['berth'] == null ? '' : '-${c['berth']}'}', if (b != null) '${t('Bus')} ${b['number']}, ${b['seat'] == null ? t('With family') : '${t('seat')} ${b['seat']}'}', if (h != null) '${t('Room')} ${h['room']}'].join('  •  '), style: const TextStyle(color: C.muted)),
              ]));
            }),
          Text(t('This is from volunteer card scans, not live location.'), textAlign: TextAlign.center, style: const TextStyle(color: C.muted)),
        ]);
      }));
}
