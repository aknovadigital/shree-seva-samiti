import 'package:share_plus/share_plus.dart';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../core/api.dart';
import '../core/i18n.dart';
import '../core/state.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import 'files.dart';
import 'booking.dart';
import 'cards.dart';
import 'onboarding.dart';

class SosPage extends ConsumerStatefulWidget {
  const SosPage({super.key});
  @override
  ConsumerState<SosPage> createState() => _SosState();
}

class _SosState extends ConsumerState<SosPage> {
  bool busy = false;
  Future<void> send(String kind, String label) async {
    if (!await confirm(context, '$label?', t('The control room and your volunteer will be told at once.'), t('Send now'), danger: true) || !mounted) return;
    final d = ref.read(dataProvider('/my/cards')).value?.data, cards = d == null ? <Json>[] : currentCards(d), person = ref.read(personProvider), id = newId();
    final op = {'kind': kind, 'detail': '', 'passenger_id': cards.isEmpty ? null : cards.firstWhere((c) => c['id'] == person, orElse: () => cards.first)['id'], 'op_id': id};
    setState(() => busy = true);
    try {
      await ref.read(apiProvider).post('/emergency', op);
      await ref.read(dataProvider('/my/emergencies').notifier).refresh();
      if (mounted) snack(context, t('Help is on the way. Stay where you are.'));
    } on ApiError catch (e) {
      if (e.offline) {
        // Kept on the phone and sent by itself when the network returns.
        await ref.read(dbProvider).enqueue(id, 'emergency', jsonEncode({...op, '_by': ref.read(sessionProvider).value?.me?['id']}));
        if (mounted) snack(context, t('No internet. Your request is saved and will be sent by itself. Please call now.'), bad: true);
      } else if (mounted) {
        snack(context, t(e.message), bad: true);
      }
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dataProvider('/my/cards')).value?.data, cards = d == null ? <Json>[] : currentCards(d), v = cards.isEmpty ? null : chosen(ref, cards)['coach_volunteer'] as Json?, s = ref.watch(dataProvider('/public/settings')).value?.data as Json?;
    return Screen(t('Emergency help'), Body([
      if (cards.length > 1) ...[Text(t('Who needs help?'), style: Theme.of(context).textTheme.titleLarge), PersonPicker(cards)],
      for (final (k, l, i) in [('medical', 'Medical help', Icons.medical_services_rounded), ('missing', 'Someone is missing', Icons.person_search_rounded), ('sos', 'I am in danger', Icons.sos_rounded), ('assistance', 'I need help to walk', Icons.accessible_rounded)]) BigButton(i, t(l), busy ? null : () => send(k, t(l)), color: k == 'assistance' ? C.warning : C.error, ink: Colors.white),
      if (v != null) BigButton(Icons.call_rounded, '${t('Call volunteer')}: ${v['name']}', () => call(context, v['phone']), sub: '${v['phone']}', color: C.success, ink: Colors.white),
      if (s != null) BigButton(Icons.support_agent_rounded, t('Call the office'), () => call(context, '${s['office_phone']}'), sub: '${s['office_phone']}'),
      if (isDemoBuild) Text(t('Demo: no real emergency service is contacted. In a real emergency call 112.'), textAlign: TextAlign.center, style: const TextStyle(color: C.muted)),
      Data('/my/emergencies', loading: const SizedBox.shrink(), (_, l) => Column(children: [for (final e in (l as List).cast<Json>().take(5)) EmergencyTile(e)])),
    ]));
  }
}

class EmergencyTile extends StatelessWidget {
  const EmergencyTile(this.e, {super.key, this.actions = const []});
  final Json e;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Panel(title: '${t(const {'sos': 'I am in danger', 'medical': 'Medical help', 'missing': 'Someone is missing', 'assistance': 'I need help to walk'}[e['kind']] ?? 'Emergency help')}, ${e['ref']}', trailing: Status(e['status']), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${e['passenger'] ?? ''}  ${dayTime(e['created_at'])}'), if (e['assignee'] != null) Text('${t('Helper')}: ${e['assignee']}'), if ('${e['detail'] ?? ''}'.isNotEmpty) Text('${e['detail']}'),
        if (actions.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Wrap(spacing: 8, runSpacing: 8, children: actions)),
      ])));
}

class NoticesTab extends ConsumerWidget {
  const NoticesTab({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(sessionProvider).value?.me == null) return Empty(Icons.notifications_none_rounded, t('Log in to see updates'));
    Future<void> mark(Json n, String what) async {
      await act(context, () async { await ref.read(apiProvider).post('/my/notices/${n['id']}/$what'); await ref.read(dataProvider('/my/notices').notifier).refresh(); });
    }

    return Data('/my/notices', (_, d) {
      final l = (d as List).cast<Json>();
      return Body(onRefresh: () => ref.read(dataProvider('/my/notices').notifier).refresh(), [
        if (l.isEmpty) Empty(Icons.notifications_none_rounded, t('No updates yet')),
        for (final n in l)
          Card(clipBehavior: Clip.antiAlias, color: n['read_at'] == null ? const Color(0xFFFFF3E6) : null, child: ExpansionTile(shape: const Border(), initiallyExpanded: n['needs_ack'] == true && n['ack_at'] == null, onExpansionChanged: (o) { if (o && n['read_at'] == null) mark(n, 'read'); },
            leading: Icon(n['priority'] == 'emergency' || n['priority'] == 'urgent' ? Icons.warning_amber_rounded : n['pinned'] == true ? Icons.push_pin_outlined : Icons.campaign_outlined, color: n['priority'] == 'emergency' || n['priority'] == 'urgent' ? C.error : C.maroon),
            title: Text(tr(n, 'title'), style: Theme.of(context).textTheme.titleMedium!.copyWith(fontWeight: n['read_at'] == null ? FontWeight.w600 : FontWeight.w500)), subtitle: Text(dayTime(n['sent_at'])), childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14), expandedCrossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr(n, 'body'), style: const TextStyle(height: 1.5)), FileList(((n['files'] as List?) ?? const []).cast<Json>()),
              Row(children: [SpeakButton('${tr(n, 'title')}. ${tr(n, 'body')}'), if (n['needs_ack'] == true) n['ack_at'] == null ? FilledButton(onPressed: () => mark(n, 'ack'), child: Text(t('I have read this'))) : Text(t('Confirmed'), style: const TextStyle(color: C.success, fontWeight: FontWeight.w600))]),
            ])),
      ]);
    });
  }
}

class HelpPage extends StatelessWidget {
  const HelpPage({super.key});
  @override
  Widget build(BuildContext context) => Screen(t('Help'), Data('/public/settings', (_, s) => Body([
        BigButton(Icons.call_rounded, t('Call the office'), () => call(context, '${s['office_phone']}'), sub: '${s['office_phone']}, ${s['support_hours']}', color: C.success, ink: Colors.white),
        BigButton(Icons.sos_rounded, t('Emergency help'), () => context.push('/sos'), color: C.error, ink: Colors.white),
        BigButton(Icons.quiz_outlined, t('Common questions'), () => context.push('/faq')),
        BigButton(Icons.chat_bubble_outline_rounded, t('Questions and complaints'), () => context.push('/tickets')),
        BigButton(Icons.luggage_outlined, t('Lost and found'), () => context.push('/lost-found')),
        BigButton(Icons.photo_library_outlined, t('Gallery'), () => context.push('/gallery')),
      ])));
}

const faqs = [
  ('How do I get my Yatri card?', 'Your card appears under My card when your booking is confirmed. It also works without internet.'),
  ('Where do I see my berth?', 'Open Home and tap My train. You will get a message when berths are given.'),
  ('Can I pay in parts?', 'Yes. Open your booking and tap Pay now. You can pay any amount before the last date.'),
  ('Can I cancel for one person only?', 'Yes. Open the booking, tap the three dots next to the person and choose Ask to cancel. Everyone else stays booked.'),
  ('I am lost. What should I do?', 'Stay where you are and tap Emergency help. Show your Yatri card to any volunteer.'),
  ('What if my phone has no internet?', 'Your card, berth, bus and hotel stay saved on the phone. Emergency requests are sent when the network returns.'),
];

class FaqPage extends StatelessWidget {
  const FaqPage({super.key});
  @override
  Widget build(BuildContext context) => Screen(t('Common questions'), Body([for (final (q, a) in faqs) Card(clipBehavior: Clip.antiAlias, child: ExpansionTile(shape: const Border(), title: Text(t(q), style: Theme.of(context).textTheme.titleMedium), childrenPadding: const EdgeInsets.fromLTRB(16, 0, 8, 12), children: [Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: Text(t(a), style: const TextStyle(height: 1.5))), SpeakButton(t(a))])]))]));
}

class TicketsPage extends ConsumerWidget {
  const TicketsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Screen(t('Questions and complaints'), Data('/my/tickets', (_, d) => Body(onRefresh: () => ref.read(dataProvider('/my/tickets').notifier).refresh(), [
        if ((d as List).isEmpty) Empty(Icons.chat_bubble_outline_rounded, t('Nothing sent yet')),
        for (final k in d.cast<Json>()) Panel(title: '${k['subject']}', trailing: Status(k['status']), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${k['ref']}, ${dayTime(k['created_at'])}', style: const TextStyle(color: C.muted)), if ('${k['body']}'.isNotEmpty) Text('${k['body']}'), if (k['reply'] != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('${t('Reply')}: ${k['reply']}', style: const TextStyle(fontWeight: FontWeight.w600)))])),
      ])), bottom: FilledButton(onPressed: () async {
        final r = await formSheet(context, t('Write to the office'), [('subject', t('Subject'), 1, true), ('body', t('Details'), 4, false)], toggle: ('kind', {'support': t('Question'), 'complaint': t('Complaint')}));
        if (r != null && context.mounted) await act(context, () async { await ref.read(apiProvider).post('/my/tickets', r); await ref.read(dataProvider('/my/tickets').notifier).refresh(); }, done: t('Sent to the office'));
      }, child: Text(t('Write to the office'))));
}

class LostFoundPage extends ConsumerWidget {
  const LostFoundPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Screen(t('Lost and found'), Data('/my/lost-found', (_, d) => Body([
        if ((d as List).isEmpty) Empty(Icons.luggage_outlined, t('Nothing reported')),
        for (final k in d.cast<Json>()) Panel(title: '${k['item']}', trailing: Status(k['status']), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${t(k['kind'] == 'found' ? 'Found' : 'Lost')}, ${dayTime(k['created_at'])}', style: const TextStyle(color: C.muted)), Text([k['detail'], k['location']].where((x) => '${x ?? ''}'.isNotEmpty).join(', '))])),
      ])), bottom: FilledButton(onPressed: () async {
        final r = await formSheet(context, t('Report an item'), [('item', t('What is it?'), 1, true), ('detail', t('Colour, brand or other details'), 2, false), ('location', t('Where?'), 1, false)], toggle: ('kind', {'lost': t('I lost it'), 'found': t('I found it')}));
        if (r != null && context.mounted) await act(context, () async { await ref.read(apiProvider).post('/my/lost-found', r); await ref.read(dataProvider('/my/lost-found').notifier).refresh(); }, done: t('Reported'));
      }, child: Text(t('Report an item'))));
}

/// Small form in a bottom sheet. Returns the values, or null when closed.
Future<Json?> formSheet(BuildContext context, String title, List<(String, String, int, bool)> fields, {(String, Map<String, String>)? toggle, TextInputType? type}) {
  final key = GlobalKey<FormState>(), v = <String, dynamic>{if (toggle != null) toggle.$1: toggle.$2.keys.first};
  return showModalBottomSheet<Json>(context: context, isScrollControlled: true, builder: (x) => StatefulBuilder(builder: (x, set) => SafeArea(child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.viewInsetsOf(x).bottom), child: Form(key: key, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: Theme.of(x).textTheme.titleLarge), const SizedBox(height: 14),
        if (toggle != null) Padding(padding: const EdgeInsets.only(bottom: 14), child: Wrap(spacing: 8, children: [for (final e in toggle.$2.entries) ChoiceChip(label: Text(e.value), selected: v[toggle.$1] == e.key, onSelected: (_) => set(() => v[toggle.$1] = e.key))])),
        for (final (k, l, n, must) in fields) Padding(padding: const EdgeInsets.only(bottom: 12), child: TextFormField(maxLines: n, keyboardType: k == 'amount' ? const TextInputType.numberWithOptions(decimal: true) : n > 1 ? TextInputType.multiline : null, decoration: InputDecoration(labelText: l), validator: (s) => must && (s ?? '').trim().isEmpty ? t('Please fill this') : null, onSaved: (s) => v[k] = s!.trim())),
        FilledButton(onPressed: () { if (key.currentState!.validate()) { key.currentState!.save(); Navigator.pop(x, v); } }, child: Text(t('Send'))),
      ]))))));
}

class GalleryPage extends StatelessWidget {
  const GalleryPage({super.key});
  @override
  Widget build(BuildContext context) => Screen(t('Gallery'), Data('/public/gallery', (_, d) => Body([if ((d as List).isEmpty) Empty(Icons.photo_library_outlined, t('No photos yet')), for (final g in d.cast<Json>()) Panel(padding: EdgeInsets.zero, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [if (g['has_file'] == true && g['media_type'] == 'image') Picture('/public/gallery/${g['id']}/file', label: '${g['caption'] ?? g['album']}', instead: Scene(g['motif'], height: 180)) else Scene(g['motif'], height: 180), Padding(padding: const EdgeInsets.all(12), child: Text('${g['caption'] ?? g['album']}', style: Theme.of(context).textTheme.titleMedium)), if (g['has_file'] == true && g['media_type'] == 'video') Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: Consumer(builder: (context, ref, _) => OutlinedButton.icon(onPressed: () => openAny(context, ref, '/public/gallery/${g['id']}/file', '${g['id']}', 'video/mp4'), icon: const Icon(Icons.play_circle_outline_rounded), label: Text(t('Play video')))))]))])));
}

const packing = ['Photo identity card', 'Yatri card', 'Medicines for all days', 'Doctor prescription', 'Warm clothes', 'Comfortable shoes', 'Water bottle', 'Bedsheet for the train', 'Torch', 'Phone charger', 'Some cash', 'Plate, bowl and spoon'];

class ChecklistPage extends ConsumerStatefulWidget {
  const ChecklistPage({super.key});
  @override
  ConsumerState<ChecklistPage> createState() => _ChecklistState();
}

class _ChecklistState extends ConsumerState<ChecklistPage> {
  late final done = {...?ref.read(prefsProvider).getStringList('packed')};
  late final mine = [...?ref.read(prefsProvider).getStringList('packing')];
  void save() { final p = ref.read(prefsProvider); p.setStringList('packed', done.toList()); p.setStringList('packing', mine); }
  @override
  Widget build(BuildContext context) => Screen(t('Packing list'), Body(gap: 4, [
        Text('${done.length} ${t('of')} ${packing.length + mine.length} ${t('packed')}'), Progress(done.length / (packing.length + mine.length)),
        for (final x in [...packing, ...mine]) CheckboxListTile(controlAffinity: ListTileControlAffinity.leading, value: done.contains(x), title: Text(t(x)), onChanged: (v) => setState(() { v! ? done.add(x) : done.remove(x); save(); }), secondary: mine.contains(x) ? IconButton(tooltip: t('Remove'), icon: const Icon(Icons.close_rounded), onPressed: () => setState(() { mine.remove(x); done.remove(x); save(); })) : null),
      ]), bottom: OutlinedButton.icon(onPressed: () async { final v = await askText(context, t('Add an item'), t('Item'), t('Add')); if (v != null && mounted && !mine.contains(v)) setState(() { mine.add(v); save(); }); }, icon: const Icon(Icons.add_rounded), label: Text(t('Add an item'))));
}

class FeedbackPage extends ConsumerStatefulWidget {
  const FeedbackPage(this.yatra, {super.key});
  final String yatra;
  @override
  ConsumerState<FeedbackPage> createState() => _FeedbackState();
}

class _FeedbackState extends ConsumerState<FeedbackPage> {
  int stars = 0;
  final text = TextEditingController();
  @override
  Widget build(BuildContext context) => Screen(t('Give feedback'), Body([
        Text(t('How was your yatra?'), style: Theme.of(context).textTheme.headlineSmall),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (var i = 1; i <= 5; i++) IconButton(iconSize: 44, tooltip: '$i', onPressed: () => setState(() => stars = i), icon: Icon(i <= stars ? Icons.star_rounded : Icons.star_outline_rounded, color: C.saffron))]),
        TextField(controller: text, maxLines: 5, decoration: InputDecoration(labelText: t('What was good? What can be better?'))),
      ]), bottom: FilledButton(onPressed: stars == 0 ? null : () async { if (await act(context, () => ref.read(apiProvider).post('/my/feedback', {'yatra_id': widget.yatra, 'rating': stars, 'comment': text.text}), done: t('Thank you')) && context.mounted) context.pop(); }, child: Text(t('Send'))));
}

class FamilyPage extends ConsumerWidget {
  const FamilyPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> edit(Json x) async {
      final r = await Navigator.of(context).push<Json>(MaterialPageRoute(builder: (_) => PersonForm(x, family: true)));
      if (r != null && context.mounted) await act(context, () async { await ref.read(apiProvider).post('/my/family', r); await ref.read(dataProvider('/my/family').notifier).refresh(); }, done: t('Saved'));
    }

    return Screen(t('Saved family'), Data('/my/family', (_, d) => Body([
      Text(t('Saved people can be added to a booking with one tap.'), style: const TextStyle(color: C.muted)),
      for (final p in (d as List).cast<Json>()) Panel(onTap: () => edit(p), child: Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${p['full_name']}', style: Theme.of(context).textTheme.titleMedium), Text([p['relation'], day(p['dob'])].where((x) => x != null).join(', '), style: const TextStyle(color: C.muted))])), IconButton(tooltip: t('Remove'), icon: const Icon(Icons.delete_outline_rounded), onPressed: () async { if (await confirm(context, '${t('Remove')} ${p['full_name']}?', t('Existing bookings do not change.'), t('Remove'), danger: true) && context.mounted) await act(context, () async { await ref.read(apiProvider).delete('/my/family/${p['id']}'); await ref.read(dataProvider('/my/family').notifier).refresh(); }); })])),
    ])), bottom: FilledButton.icon(onPressed: () => edit({}), icon: const Icon(Icons.person_add_alt_rounded), label: Text(t('Add a person'))));
  }
}

class BookingsPage extends ConsumerWidget {
  const BookingsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Screen(t('My bookings'), Data('/my/bookings', (_, d) => Body(onRefresh: () => ref.read(dataProvider('/my/bookings').notifier).refresh(), [
        if ((d as List).isEmpty) Empty(Icons.receipt_long_outlined, t('No bookings yet')),
        for (final b in d.cast<Json>()) Panel(title: '${b['yatra']}', onTap: () => context.push('/booking/${b['id']}'), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${b['ref']}, ${day(b['start_date'])}'), const SizedBox(height: 8), Wrap(spacing: 8, children: [Status(b['status']), Status(b['payment_status'])])])),
      ])));
}

class PlanTab extends ConsumerWidget {
  const PlanTab(this.yatra, {super.key});
  final String yatra;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = ref.watch(dataProvider('/live?yatra=$yatra')).value?.data as Json?;
    return Data('/public/yatras/$yatra', (_, y) => Body([for (final d in (y['days'] as List).cast<Json>()) Card(clipBehavior: Clip.antiAlias, child: ExpansionTile(shape: const Border(), initiallyExpanded: d['day_no'] == live?['day'], title: Text('${t('Day')} ${d['day_no']}: ${tr(d, 'title')}', style: Theme.of(context).textTheme.titleMedium), subtitle: Text(d['day_no'] == live?['day'] ? t('Today') : day(d['date'])), childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 12), children: [for (final a in (d['activities'] as List).cast<Json>()) TimeRowLite(a), if ((d['activities'] as List).isEmpty) Text(t('Timetable will be shared soon'))]))]));
  }
}

class TimeRowLite extends StatelessWidget {
  const TimeRowLite(this.a, {super.key});
  final Json a;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8), child: Row(children: [Expanded(child: Text(tr(a, 'title'), style: const TextStyle(fontWeight: FontWeight.w600))), Text(clock(a['time']))]));
}

class ProfileTab extends ConsumerWidget {
  const ProfileTab({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider), ses = ref.watch(sessionProvider).value ?? const Session(), me = ses.me, pend = ref.watch(pendingProvider).value ?? 0;
    Widget link(IconData i, String l, VoidCallback f) => ListTile(minTileHeight: 56, leading: Icon(i, color: C.maroon), title: Text(t(l)), trailing: const Icon(Icons.chevron_right_rounded), onTap: f);
    return Body([
      Panel(child: Row(children: [CircleAvatar(radius: 26, backgroundColor: C.sand, foregroundColor: C.maroon, child: const Icon(Icons.person_rounded, size: 30)), const SizedBox(width: 14), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(me == null ? t('Guest') : '${me['full_name']}', style: Theme.of(context).textTheme.titleLarge), if (me != null) Text(ses.role == Role.yatri ? '${me['phone']}' : t(nice(ses.roles.firstOrNull)))])), if (me == null) FilledButton(onPressed: () => context.push('/login'), child: Text(t('Log in')))])),
      Panel(title: t('Language'), child: const LanguagePicker()),
      Card(clipBehavior: Clip.antiAlias, child: SwitchListTile(value: s.senior, onChanged: (v) => ref.read(settingsProvider.notifier).set(senior: v), title: Text(t('Senior Citizen Mode')), subtitle: Text(t('Large letters, simple home, read aloud')))),
      Card(clipBehavior: Clip.antiAlias, child: Column(children: [
        if (ses.role == Role.yatri) ...[link(Icons.receipt_long_outlined, 'My bookings', () => context.push('/bookings')), link(Icons.groups_outlined, 'Saved family', () => context.push('/family'))],
        link(Icons.share_outlined, 'Invite family and friends', () => SharePlus.instance.share(ShareParams(text: '${orgName()}\n${t('Travel together in seva and devotion')}'))),
        link(Icons.support_agent_rounded, 'Help', () => context.push('/help')), link(Icons.privacy_tip_outlined, 'Privacy policy', () => context.push('/privacy')), link(Icons.notifications_active_outlined, 'Turn on notifications', () async { final ok = await Notices.ask(); if (context.mounted) snack(context, t(ok ? 'Notifications are on' : 'Notifications are off. Turn them on in phone settings.')); }),
        if (ses.role == Role.yatri) link(Icons.person_remove_outlined, 'Ask to delete my account', () async { if (await confirm(context, t('Ask to delete my account'), t('The office will contact you before anything is deleted.'), t('Send request'), danger: true) && context.mounted) await act(context, () => ref.read(apiProvider).post('/my/tickets', {'kind': 'account_deletion', 'subject': 'Account deletion request', 'body': ''}), done: t('Request sent to the office')); }),
      ])),
      if (me != null) OutlinedButton.icon(onPressed: () async { if (await confirm(context, t('Log out?'), pend > 0 ? '$pend ${t('scans are not sent yet. They stay on this phone until you log in again.')}' : t('Your saved card will be removed from this phone.'), t('Log out')) ) { await ref.read(sessionProvider.notifier).signOut(); if (context.mounted) context.go('/login'); } }, icon: const Icon(Icons.logout_rounded), label: Text(t('Log out'))),
    ]);
  }
}

class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});
  @override
  Widget build(BuildContext context) => Screen(t('Privacy policy'), Data('/public/settings', (_, s) => Body([Text('${s['privacy_policy']}', style: const TextStyle(height: 1.6)), Text(t('Your QR code holds only a random code. It never contains your name, phone or health details.'), style: const TextStyle(height: 1.6))])));
}
