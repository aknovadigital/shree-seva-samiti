import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api.dart';
import '../core/i18n.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import 'files.dart';
import 'cards.dart';

/// Destination to show: today's, else the next one.
Json? stayNow(Json card, Json? live) {
  final s = (card['stays'] as List).cast<Json>();
  if (s.isEmpty) return null;
  final d = live?['active'] == true && live?['yatra']?['id'] == card['yatra_id'] ? (live!['day'] as int) : 0;
  return s.firstWhere((x) => (x['to_day'] as int) >= d, orElse: () => s.last);
}

class _WithCard extends ConsumerWidget {
  const _WithCard(this.title, this.builder);
  final String title;
  final List<Widget> Function(BuildContext, WidgetRef, Json card, Json? live) builder;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Screen(
      title,
      Data('/my/cards', (_, d) {
        final cards = currentCards(d);
        if (cards.isEmpty) return Empty(Icons.confirmation_number_outlined, t('No confirmed booking yet'));
        final c = chosen(ref, cards), live = ref.watch(dataProvider('/live?yatra=${c['yatra_id']}')).value?.data as Json?;
        return Body(onRefresh: () => ref.read(dataProvider('/my/cards').notifier).refresh(), [PersonPicker(cards), ...builder(context, ref, c, live)]);
      }));
}

class VolunteerTile extends StatelessWidget {
  const VolunteerTile(this.v, {super.key});
  final Json? v;
  @override
  Widget build(BuildContext context) => v == null ? const SizedBox.shrink() : BigButton(Icons.call_rounded, '${t('Call volunteer')}: ${v!['name']}', () => call(context, v!['phone']), sub: '${v!['phone']}', color: C.success, ink: Colors.white);
}

class FindTrain extends StatelessWidget {
  const FindTrain({super.key});
  @override
  Widget build(BuildContext context) => _WithCard(t('Find my train'), (context, ref, c, live) {
        final tt = Theme.of(context).textTheme, order = (c['coach_order'] as List? ?? const []).cast<String>(), i = order.indexOf('${c['coach']}'), late = (c['delay_minutes'] ?? 0) as int;
        final time = c['departs_at'] == null ? null : ist(c['departs_at']).add(Duration(minutes: late));
        return [
          if (late > 0) Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: const Color(0xFFFDE8E8), borderRadius: BorderRadius.circular(12)), child: Text('${t('Train is late by')} $late ${t('min')}', style: tt.titleMedium!.copyWith(color: C.error))),
          Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${c['train_name'] ?? t('Train details will be shared soon')}', style: tt.titleLarge),
            if (c['train_number'] != null) Text('${t('Train number')} ${c['train_number']}', style: const TextStyle(color: C.muted)),
            const SizedBox(height: 10),
            Pair(t('Boarding station'), tn(c['station'])),
            Pair(t('Departure'), time == null ? null : '${day(c['departs_at'])}, ${clock('${time.hour}:${time.minute}')}'),
            Pair(t('Platform'), c['platform'] == null ? t('To be announced') : '${c['platform']}'),
          ])),
          if (c['coach'] == null)
            Panel(child: Text(t('Your berth has not been given yet. You will get a message.')))
          else ...[
            Panel(color: C.maroon, child: Row(children: [
              for (final (l, v) in [('Coach', c['coach']), ('Berth', c['berth'] ?? t('With family')), ('Type', c['berth_type'] ?? t(nice(c['ticket'])))]) Expanded(child: Column(children: [Text(t(l), style: const TextStyle(color: Color(0xFFF3DFC0))), FittedBox(child: Text('$v', style: tt.displaySmall!.copyWith(color: Colors.white)))])),
            ])),
            Text(t(const {'LB': 'Lower berth', 'MB': 'Middle berth', 'UB': 'Upper berth', 'SL': 'Side lower berth', 'SU': 'Side upper berth', 'SM': 'Side middle berth'}[c['berth_type']] ?? ''), textAlign: TextAlign.center, style: tt.titleMedium),
            if (i >= 0)
              Panel(title: '${t('Coach position')}: ${i + 1} ${t('from the engine')}', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _CoachStrip(order, i),
                const SizedBox(height: 8),
                Text(t('The order can change on the day. Follow the platform board.'), style: const TextStyle(color: C.muted)),
              ])),
          ],
          VolunteerTile(c['coach_volunteer'] as Json?),
        ];
      });
}

class _CoachStrip extends StatefulWidget {
  const _CoachStrip(this.order, this.at);
  final List<String> order;
  final int at;
  @override
  State<_CoachStrip> createState() => _CoachStripState();
}

class _CoachStripState extends State<_CoachStrip> {
  late final ctl = ScrollController(initialScrollOffset: (widget.at * 58.0 - 80).clamp(0, double.infinity));
  @override
  Widget build(BuildContext context) => SizedBox(
      height: 54,
      child: ListView(controller: ctl, scrollDirection: Axis.horizontal, children: [
        Container(width: 72, alignment: Alignment.center, decoration: const BoxDecoration(color: C.deep, borderRadius: BorderRadius.horizontal(left: Radius.circular(26), right: Radius.circular(6))), child: Text(t('Engine'), style: const TextStyle(color: Colors.white, fontSize: 12))),
        for (final (j, k) in widget.order.indexed) Container(width: 54, margin: const EdgeInsets.only(left: 4), alignment: Alignment.center, decoration: BoxDecoration(color: j == widget.at ? C.saffron : C.sand, borderRadius: BorderRadius.circular(6), border: Border.all(color: j == widget.at ? C.saffronInk : C.line)), child: Text(k, style: TextStyle(fontWeight: FontWeight.w600, color: C.text, fontSize: j == widget.at ? 17 : 14))),
      ]));
}

class _StayPicker extends StatelessWidget {
  const _StayPicker(this.stays, this.now, this.pick);
  final List<Json> stays;
  final Json now;
  final void Function(String) pick;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [for (final s in stays) Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(materialTapTargetSize: MaterialTapTargetSize.padded, label: Text(tr(s, 'destination')), selected: s['stay_id'] == now['stay_id'], onSelected: (_) => pick(s['stay_id'])))]));
}

class FindBus extends StatefulWidget {
  const FindBus({super.key});
  @override
  State<FindBus> createState() => _FindBusState();
}

class _FindBusState extends State<FindBus> {
  String? stay;
  @override
  Widget build(BuildContext context) => _WithCard(t('Find my bus'), (context, ref, c, live) {
        final all = (c['stays'] as List).cast<Json>(), tt = Theme.of(context).textTheme, s = all.where((x) => x['stay_id'] == stay).firstOrNull ?? stayNow(c, live);
        if (s == null) return [Empty(Icons.directions_bus_outlined, t('Bus details will be shared soon'))];
        final b = s['bus'] as Json?;
        return [
          _StayPicker(all, s, (v) => setState(() => stay = v)),
          if (s['bus_provided'] == false)
            Empty(Icons.directions_walk_rounded, t('No bus here'), text: t('A bus is not part of the yatra at this place. Follow the volunteer.'))
          else if (b == null)
            Empty(Icons.directions_bus_outlined, t('Bus details will be shared soon'))
          else ...[
            Panel(color: C.maroon, child: Row(children: [
              for (final (l, v) in [('Bus number', b['number']), ('Seat', b['seat'] ?? t('With family'))]) Expanded(child: Column(children: [Text(t(l), style: const TextStyle(color: Color(0xFFF3DFC0))), Text('$v', style: tt.displaySmall!.copyWith(color: Colors.white, fontSize: 44))])),
            ])),
            if (b['photo'] != null) Picture('/attachment/${b['photo']}/file', label: '${t('Bus')} ${b['number']}'),
            Panel(child: Column(children: [
              Row(children: [Expanded(child: Text(t('Bus status'), style: const TextStyle(color: C.muted))), Status(b['tracking'])]),
              Pair(t('Vehicle number'), '${b['registration']}'), Pair(t('Pickup'), tn(b['pickup'])), Pair(t('Parking'), '${b['parking'] ?? ''}'), Pair(t('Departure'), dayTime(b['departs_at'])),
            ])),
            if (live?['today']?['stay_id'] == s['stay_id'] && live?['active'] == true) _BusMap(b['trip_id'], live!['today'] as Json),
            VolunteerTile(b['volunteer'] as Json?),
          ],
        ];
      });
}

class _BusMap extends ConsumerStatefulWidget {
  const _BusMap(this.trip, this.place);
  final String trip;
  final Json place;
  @override
  ConsumerState<_BusMap> createState() => _BusMapState();
}

class _BusMapState extends ConsumerState<_BusMap> {
  late final Timer timer = Timer.periodic(const Duration(seconds: 6), (_) => ref.read(dataProvider('/bus/${widget.trip}/position').notifier).refresh());
  @override
  void initState() {
    super.initState();
    timer;
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Panel(
      title: t('Where is the bus'),
      child: Data('/bus/${widget.trip}/position', (_, d) => d == null || d['lat'] == null
          ? Text(t('Location is not available now'))
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ClipRRect(borderRadius: BorderRadius.circular(10), child: SizedBox(height: 180, width: double.infinity, child: CustomPaint(painter: _MapPainter(((d['lng'] - widget.place['lng']) / .035).toDouble(), ((d['lat'] - widget.place['lat']) / .035).toDouble(), '${d['number']}')))),
              const SizedBox(height: 8),
              Text('${t('Practice location, not real GPS. Time')} ${clock(d['at'])}', style: const TextStyle(color: C.muted)),
            ])));
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.dx, this.dy, this.no);
  final double dx, dy;
  final String no;
  @override
  void paint(Canvas c, Size z) {
    final m = z.center(Offset.zero), p = Paint()..color = C.sand;
    c.drawRect(Offset.zero & z, p);
    final road = Paint()..color = C.line..strokeWidth = 7..style = PaintingStyle.stroke;
    c..drawLine(Offset(0, m.dy), Offset(z.width, m.dy), road)..drawLine(Offset(m.dx, 0), Offset(m.dx, z.height), road)..drawLine(Offset(0, z.height), Offset(z.width, z.height * .1), road);
    c.drawCircle(m, 9, p..color = C.maroon);
    final b = Offset((m.dx + dx * z.width * .42).clamp(16, z.width - 16), (m.dy - dy * z.height * .42).clamp(16, z.height - 16));
    c..drawCircle(b, 15, p..color = Colors.white)..drawCircle(b, 13, p..color = C.saffron);
    final t = TextPainter(text: TextSpan(text: no, style: const TextStyle(color: C.text, fontWeight: FontWeight.w600, fontSize: 13)), textDirection: TextDirection.ltr)..layout();
    t.paint(c, b - Offset(t.width / 2, t.height / 2));
  }

  @override
  bool shouldRepaint(_MapPainter o) => o.dx != dx || o.dy != dy;
}

class FindHotel extends StatefulWidget {
  const FindHotel({super.key});
  @override
  State<FindHotel> createState() => _FindHotelState();
}

class _FindHotelState extends State<FindHotel> {
  String? stay;
  @override
  Widget build(BuildContext context) => _WithCard(t('Find my hotel'), (context, ref, c, live) {
        final all = (c['stays'] as List).cast<Json>(), tt = Theme.of(context).textTheme, s = all.where((x) => x['stay_id'] == stay).firstOrNull ?? stayNow(c, live);
        if (s == null) return [Empty(Icons.hotel_outlined, t('Hotel details will be shared soon'))];
        final h = s['hotel'] as Json?;
        return [
          _StayPicker(all, s, (v) => setState(() => stay = v)),
          if (h == null)
            Empty(Icons.hotel_outlined, s['overnight'] == false ? t('Day visit, no hotel stay here') : t('Hotel details will be shared soon'))
          else ...[
            Panel(color: C.maroon, child: Row(children: [
              for (final (l, v) in [('Room', h['room']), ('Floor', h['floor'] == 0 ? t('Ground') : h['floor'])]) Expanded(child: Column(children: [Text(t(l), style: const TextStyle(color: Color(0xFFF3DFC0))), FittedBox(child: Text('$v', style: tt.displaySmall!.copyWith(color: Colors.white)))])),
            ])),
            if (h['photo'] != null) Picture('/attachment/${h['photo']}/file', label: '${h['name']}'),
            Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${h['name']}', style: tt.titleLarge),
              Text('${h['address'] ?? ''}'),
              const SizedBox(height: 8),
              Pair(t('Room type'), '${tn(h['room_type'])}${h['ac'] == true ? ', AC' : ''}'), Pair(t('Lift'), t(h['has_lift'] == true ? 'Yes' : 'No')), Pair(t('Check-in'), dayTime(h['check_in'])), Pair(t('Check-out'), dayTime(h['check_out'])),
              if (h['instructions'] != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('${h['instructions']}')),
            ])),
            Grid2([
              BigButton(Icons.call_outlined, t('Call reception'), () => call(context, h['reception_phone'])),
              BigButton(Icons.directions_outlined, t('Directions'), h['lat'] == null ? null : () async {
                final ok = await launchUrl(Uri.parse('geo:${h['lat']},${h['lng']}?q=${h['lat']},${h['lng']}')).catchError((_) => false);
                if (!ok && context.mounted) snack(context, t('No map app on this phone'), bad: true);
              }),
            ]),
            VolunteerTile(h['volunteer'] as Json?),
          ],
        ];
      });
}
