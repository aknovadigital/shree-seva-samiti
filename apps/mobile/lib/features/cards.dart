import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../core/api.dart';
import '../core/i18n.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import 'photo.dart';

/// Cards of the yatra that matters now: the running one, else the next one.
List<Json> currentCards(dynamic data) {
  final l = (data as List).cast<Json>();
  if (l.isEmpty) return l;
  final first = l.firstWhere((c) => c['yatra_status'] == 'in_progress', orElse: () => l.first);
  return l.where((c) => c['yatra_id'] == first['yatra_id']).toList();
}

/// The family member the person last chose, shared by card, train, bus and hotel pages.
class PersonNotifier extends Notifier<String?> {
  @override
  String? build() => null;
  void pick(String id) => state = id;
}

final personProvider = NotifierProvider<PersonNotifier, String?>(PersonNotifier.new);

class PersonPicker extends ConsumerWidget {
  const PersonPicker(this.cards, {super.key});
  final List<Json> cards;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = ref.watch(personProvider) ?? cards.first['id'];
    if (cards.length < 2) return const SizedBox.shrink();
    return SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [for (final c in cards) Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(materialTapTargetSize: MaterialTapTargetSize.padded, label: Text('${c['yatri_seq']}. ${'${c['full_name']}'.split(' ').first}'), selected: c['id'] == id, onSelected: (_) => ref.read(personProvider.notifier).pick(c['id'])))]));
  }
}

Json chosen(WidgetRef ref, List<Json> cards) {
  final id = ref.watch(personProvider);
  return cards.firstWhere((c) => c['id'] == id, orElse: () => cards.first);
}

class CardsTab extends ConsumerWidget {
  const CardsTab({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(sessionProvider).value?.me == null) return Empty(Icons.badge_outlined, t('Log in to see your Yatri card'));
    final at = ref.watch(dataProvider('/my/cards')).value?.at;
    return Data('/my/cards', (_, d) {
      final cards = currentCards(d);
      if (cards.isEmpty) return Empty(Icons.badge_outlined, t('No Yatri card yet'), text: t('Your card appears here when a booking is confirmed.'));
      final c = chosen(ref, cards);
      return Body(onRefresh: () => ref.read(dataProvider('/my/cards').notifier).refresh(), [
        PersonPicker(cards),
        GestureDetector(onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => FullCard(c))), child: YatriCard(c)),
        FilledButton.icon(onPressed: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => FullCard(c))), icon: const Icon(Icons.fullscreen_rounded), label: Text(t('Show full screen'))),
        PhotoButton(c),
        Row(children: [
          Expanded(child: OutlinedButton.icon(onPressed: () => openPdf(context, ref, '/passengers/${c['id']}/card.pdf', 'yatri-card-${c['yatri_seq']}.pdf'), icon: const Icon(Icons.picture_as_pdf_outlined), label: Text(t('Open PDF')))),
          const SizedBox(width: 10),
          Expanded(child: OutlinedButton.icon(onPressed: () => openPdf(context, ref, '/passengers/${c['id']}/card.pdf', 'yatri-card-${c['yatri_seq']}.pdf', share: true), icon: const Icon(Icons.share_outlined), label: Text(t('Share')))),
        ]),
        if (at != null) Text('${t('Saved on this phone, works without internet. Updated')} ${DateFormat('d MMM, h:mm a', currentLang).format(at)}', textAlign: TextAlign.center, style: const TextStyle(color: C.muted)),
      ]);
    });
  }
}

class YatriCard extends StatelessWidget {
  const YatriCard(this.c, {super.key, this.qr = 190});
  final Json c;
  final double qr;
  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    Widget cell(String l, Object? v) => Expanded(child: Column(children: [Text(l, style: const TextStyle(color: C.muted, fontSize: 13)), FittedBox(child: Text('${v ?? '-'}', style: tt.headlineSmall))]));
    return Card(
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          Container(
              color: C.maroon,
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Image.asset('assets/logo-flat.png', width: 50),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Shree Seva Samiti', style: tt.titleLarge!.copyWith(color: Colors.white)), const Text('श्री सेवा समिति · શ્રી સેવા સમિતિ', style: TextStyle(color: Color(0xFFF3DFC0), fontSize: 13))])),
              ])),
          Container(height: 4, color: C.saffron),
          Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (c['photo_at'] != null) Padding(padding: const EdgeInsets.only(right: 12), child: YatriPhoto(c, width: 76, height: 96)),
                  Semantics(
                      label: '${t('Yatri number')} ${c['yatri_seq']}',
                      excludeSemantics: true,
                      child: Container(constraints: const BoxConstraints(minWidth: 76), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), decoration: BoxDecoration(color: C.sand, borderRadius: BorderRadius.circular(12)), child: Column(children: [Text(t('Yatri No.'), style: const TextStyle(color: C.muted, fontSize: 12)), Text('${c['yatri_seq']}', style: tt.headlineMedium!.copyWith(color: C.maroon))]))),
                  const SizedBox(width: 14),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${c['full_name']}', style: tt.titleLarge), Text('${c['age']} ${t('years')}, ${t(nice(c['gender']))}'), Text('${c['yatri_no']}', style: const TextStyle(color: C.maroon, fontWeight: FontWeight.w600))])),
                ]),
                const SizedBox(height: 14),
                Row(children: [cell(t('Coach'), c['coach']), if ((c['ticket'] ?? 'full') == 'full') ...[cell(t('Berth'), c['berth']), cell(t('Type'), c['berth_type'])] else cell(t(nice(c['ticket'])), c['coach'] == null ? t('No berth') : t('With family'))]),
                const SizedBox(height: 14),
                QrImageView(data: '${c['token']}', size: qr, backgroundColor: Colors.white, semanticsLabel: t('Yatri card QR code')),
                const SizedBox(height: 8),
                Text('${c['yatra']}', textAlign: TextAlign.center, style: tt.titleMedium),
                Text('${day(c['start_date'])} - ${day(c['end_date'])}', style: const TextStyle(color: C.muted)),
                if (c['booking_status'] == 'awaiting_payment') Padding(padding: const EdgeInsets.only(top: 8), child: Status(c['booking_status'])),
              ])),
        ]));
  }
}

class FullCard extends StatelessWidget {
  const FullCard(this.c, {super.key});
  final Json c;
  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context);
    return Scaffold(backgroundColor: Colors.white, appBar: AppBar(backgroundColor: Colors.white, title: Text(t('Yatri card'))), body: SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.all(12), child: YatriCard(c, qr: (w.width - 90).clamp(180, 340)))));
  }
}
