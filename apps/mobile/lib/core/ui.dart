import 'dart:math';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'i18n.dart';
import 'state.dart';
import 'theme.dart';

final _whole = NumberFormat('#,##,##0', 'en_IN'), _dec = NumberFormat('#,##,##0.00', 'en_IN');
String money(num? paise) {
  final p = paise ?? 0, a = p.abs();
  return '${p < 0 ? '-' : ''}₹${a % 100 == 0 ? _whole.format(a ~/ 100) : _dec.format(a / 100)}';
}

/// Every date and time is shown in Indian time, whatever the phone is set to.
DateTime ist(String s) => s.length == 10 ? DateTime.parse(s) : DateTime.parse(s).toUtc().add(const Duration(hours: 5, minutes: 30));
String day(String? s) => s == null ? '' : DateFormat('d MMM yyyy', currentLang).format(ist(s));
String dayTime(String? s) => s == null ? '' : DateFormat('d MMM, h:mm a', currentLang == 'en' ? 'en' : currentLang).format(ist(s));
String clock(String? hhmm) {
  if (hhmm == null) return '';
  final p = hhmm.split(':').map(int.parse).toList();
  return DateFormat('h:mm a', 'en').format(DateTime(2000, 1, 1, p[0], p[1]));
}

void snack(BuildContext c, String m, {bool bad = false}) => ScaffoldMessenger.of(c)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(m), backgroundColor: bad ? C.error : C.text));

/// Runs a change and reports the result in plain words. Returns true when it worked.
Future<bool> act(BuildContext c, Future<void> Function() f, {String? done}) async {
  try {
    await f();
    if (c.mounted && done != null) snack(c, done);
    return true;
  } on ApiError catch (e) {
    if (c.mounted) snack(c, t(e.message), bad: true);
    return false;
  }
}

Future<bool> confirm(BuildContext c, String title, String text, String yes, {bool danger = false}) async =>
    await showDialog<bool>(
      context: c,
      builder: (x) => AlertDialog(title: Text(title), content: Text(text), actions: [
        TextButton(onPressed: () => Navigator.pop(x, false), child: Text(t('Go back'))),
        FilledButton(style: danger ? FilledButton.styleFrom(backgroundColor: C.error) : null, onPressed: () => Navigator.pop(x, true), child: Text(yes)),
      ]),
    ) ??
    false;

Future<String?> askText(BuildContext c, String title, String label, String yes, {TextInputType? type, String initial = '', int lines = 1}) {
  final ctl = TextEditingController(text: initial);
  return showDialog<String>(
    context: c,
    builder: (x) => AlertDialog(title: Text(title), content: TextField(controller: ctl, autofocus: true, maxLines: lines, keyboardType: type, decoration: InputDecoration(labelText: label)), actions: [
      TextButton(onPressed: () => Navigator.pop(x), child: Text(t('Go back'))),
      FilledButton(onPressed: () => ctl.text.trim().isEmpty ? null : Navigator.pop(x, ctl.text.trim()), child: Text(yes)),
    ]),
  );
}

Future<void> call(BuildContext c, String? phone) async {
  final ok = phone != null && await launchUrl(Uri(scheme: 'tel', path: phone.replaceAll(' ', ''))).catchError((_) => false);
  if (!ok && c.mounted) snack(c, '${t('Could not open the phone app')}: ${phone ?? ''}', bad: true);
}

Future<void> openPdf(BuildContext c, WidgetRef ref, String path, String name, {bool share = false}) => act(c, () async {
      final f = await ref.read(apiProvider).download(path, name);
      if (share) {
        await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: 'application/pdf')]));
        return;
      }
      final r = await OpenFilex.open(f.path, type: 'application/pdf');
      if (r.type != ResultType.done) throw ApiError('No app on this phone can open PDF files');
    });

final _tts = FlutterTts();
Future<void> speak(BuildContext c, String text) async {
  try {
    await _tts.stop();
    await _tts.setLanguage(const {'gu': 'gu-IN', 'hi': 'hi-IN'}[currentLang] ?? 'en-IN');
    await _tts.setSpeechRate(.42);
    await _tts.speak(text);
  } on PlatformException {
    if (c.mounted) snack(c, t('This phone has no voice for this language'), bad: true);
  }
}

class SpeakButton extends StatelessWidget {
  const SpeakButton(this.text, {super.key, this.color});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) => IconButton(tooltip: t('Read aloud'), icon: Icon(Icons.volume_up_rounded, color: color ?? C.maroon), onPressed: () => speak(context, text));
}

const _good = {'confirmed', 'paid', 'verified', 'approved', 'present', 'resolved', 'registration_open', 'in_progress', 'active', 'done', 'parked', 'returned'};
const _bad = {'unpaid', 'cancelled', 'rejected', 'reversed', 'failed', 'open', 'delayed', 'reported_missing', 'unavailable'};

class Status extends StatelessWidget {
  const Status(this.s, {super.key});
  final String? s;
  @override
  Widget build(BuildContext context) {
    final c = _good.contains(s) ? C.success : _bad.contains(s) ? C.error : C.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: c.withValues(alpha: .1), borderRadius: BorderRadius.circular(8)),
      child: Text(t(nice(s)), style: TextStyle(color: c, fontWeight: FontWeight.w600, fontSize: 13)),
    );
  }
}

String nice(String? s) {
  final x = (s ?? '').replaceAll('_', ' ');
  return x == 'upi' ? 'UPI' : x == 'sos' ? 'SOS' : x.isEmpty ? '' : x[0].toUpperCase() + x.substring(1);
}

/// Shows server data with its three real states: waiting, problem, and saved copy while offline.
class Data extends ConsumerWidget {
  const Data(this.path, this.builder, {super.key, this.sliverless = true, this.loading});
  final String path;
  final Widget Function(BuildContext, dynamic) builder;
  final bool sliverless;
  final Widget? loading;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(dataProvider(path));
    final d = v.value;
    if (d != null) return d.stale ? Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [OfflineNote(d.at), Flexible(fit: FlexFit.loose, child: builder(context, d.data))]) : builder(context, d.data);
    if (v.hasError) return Problem(v.error is ApiError ? (v.error as ApiError).message : 'Something went wrong', () => ref.invalidate(dataProvider(path)));
    return loading ?? const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()));
  }
}

class OfflineNote extends StatelessWidget {
  const OfflineNote(this.at, {super.key});
  final DateTime at;
  @override
  Widget build(BuildContext context) => Container(
      width: double.infinity,
      color: const Color(0xFFFBE9CF),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text('${t('No internet. Showing saved details from')} ${DateFormat('d MMM, h:mm a', currentLang).format(at)}', style: const TextStyle(color: C.warning, fontWeight: FontWeight.w600)));
}

class Problem extends StatelessWidget {
  const Problem(this.message, this.retry, {super.key});
  final String message;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) => Empty(Icons.cloud_off_rounded, t(message), action: OutlinedButton(onPressed: retry, child: Text(t('Try again'))));
}

class Empty extends StatelessWidget {
  const Empty(this.icon, this.title, {super.key, this.text, this.action});
  final IconData icon;
  final String title;
  final String? text;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Center(
      child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 52, color: C.gold),
            const SizedBox(height: 12),
            Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
            if (text != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(text!, textAlign: TextAlign.center, style: const TextStyle(color: C.muted))),
            if (action != null) Padding(padding: const EdgeInsets.only(top: 18), child: action),
          ])));
}

class Panel extends StatelessWidget {
  const Panel({super.key, this.title, this.trailing, required this.child, this.onTap, this.padding = const EdgeInsets.all(16), this.color});
  final String? title;
  final Widget? trailing;
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final Color? color;
  @override
  Widget build(BuildContext context) => Card(
      clipBehavior: Clip.antiAlias,
      color: color,
      child: InkWell(
          onTap: onTap,
          child: Padding(
              padding: padding,
              child: title == null
                  ? child
                  : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(children: [Expanded(child: Text(title!, style: Theme.of(context).textTheme.titleMedium)), ?trailing]),
                      const SizedBox(height: 10),
                      child,
                    ]))));
}

class Pair extends StatelessWidget {
  const Pair(this.label, this.value, {super.key, this.strong = false, this.color});
  final String label;
  final String? value;
  final bool strong;
  final Color? color;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: 4, child: Text(label, style: const TextStyle(color: C.muted))),
        const SizedBox(width: 8),
        Expanded(flex: 6, child: Text(value == null || value!.isEmpty ? '-' : value!, textAlign: TextAlign.end, style: TextStyle(fontWeight: FontWeight.w600, fontSize: strong ? 18 : null, color: color))),
      ]));
}

/// Large tap target with an icon, used for the most common actions.
class BigButton extends StatelessWidget {
  const BigButton(this.icon, this.label, this.onTap, {super.key, this.sub, this.color, this.ink});
  final IconData icon;
  final String label;
  final String? sub;
  final VoidCallback? onTap;
  final Color? color, ink;
  @override
  Widget build(BuildContext context) {
    final k = ink ?? C.text;
    return Semantics(
        button: true,
        child: Material(
            color: color ?? Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: color ?? C.line)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
                onTap: onTap,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 72),
                    child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(children: [
                          Icon(icon, size: 30, color: ink ?? C.maroon),
                          const SizedBox(width: 12),
                          Expanded(
                              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(label, style: Theme.of(context).textTheme.titleMedium!.copyWith(color: k)),
                            if (sub != null && sub!.isNotEmpty) Text(sub!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: ink ?? C.muted)),
                          ])),
                        ]))))));
  }
}

/// Two columns when there is room for the text, one when there is not (large letters, small phones).
class Grid2 extends StatelessWidget {
  const Grid2(this.children, {super.key, this.min = 158});
  final List<Widget> children;
  final double min;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (c, b) {
        final n = b.maxWidth / MediaQuery.textScalerOf(c).scale(1) >= min * 2 + 10 ? 2 : 1, w = (b.maxWidth - 10 * (n - 1)) / n;
        final rows = <Widget>[];
        for (var i = 0; i < children.length; i += n) {
          rows.add(Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
              child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (var j = 0; j < n; j++) ...[if (j > 0) const SizedBox(width: 10), SizedBox(width: w, child: i + j < children.length ? children[i + j] : null)]
              ]))));
        }
        return Column(children: rows);
      });
}

class Body extends StatelessWidget {
  const Body(this.children, {super.key, this.onRefresh, this.gap = 14});
  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  final double gap;
  @override
  Widget build(BuildContext context) {
    final list = ListView.separated(physics: const AlwaysScrollableScrollPhysics(), padding: EdgeInsets.fromLTRB(16, 12, 16, 28 + MediaQuery.paddingOf(context).bottom), itemCount: children.length, separatorBuilder: (_, _) => SizedBox(height: gap), itemBuilder: (_, i) => children[i]);
    return onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, child: list);
  }
}

class Screen extends StatelessWidget {
  const Screen(this.title, this.body, {super.key, this.actions, this.bottom, this.fab});
  final String title;
  final Widget body;
  final List<Widget>? actions;
  final Widget? bottom, fab;
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: Text(title), actions: actions), body: SafeArea(bottom: bottom != null, child: body), bottomNavigationBar: bottom == null ? null : SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 12), child: bottom)), floatingActionButton: fab);
}

/// A saffron tilak-like strip: how far something has come.
class Progress extends StatelessWidget {
  const Progress(this.value, {super.key, this.color = C.saffron, this.back = C.sand});
  final double value;
  final Color color, back;
  @override
  Widget build(BuildContext context) => ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: value.isNaN ? 0 : value.clamp(0, 1), minHeight: 9, color: color, backgroundColor: back));
}

/// Drawn temple scene for each destination. Replaced by approved photos later.
class Scene extends StatelessWidget {
  const Scene(this.motif, {super.key, this.height = 150});
  final String? motif;
  final double height;
  @override
  Widget build(BuildContext context) => Semantics(image: true, label: t('Temple illustration'), child: SizedBox(height: height, width: double.infinity, child: CustomPaint(painter: _ScenePainter(motif ?? 'puri'))));
}

const _sky = {'puri': (0xFFF6B26B, 0xFFFCE3BF), 'gangasagar': (0xFFE58E5A, 0xFFF9D9B4), 'baidyanath': (0xFFD98A4E, 0xFFF8E0BC), 'kashi': (0xFFC8683F, 0xFFF7C98F), 'ayodhya': (0xFFEDA25A, 0xFFFBE6C6), 'chhapiya': (0xFFE9B872, 0xFFFDF0D8), 'vaishnodevi': (0xFF8FA9BC, 0xFFE9E4D6), 'tirupati': (0xFFE0A04F, 0xFFFBE7C2), 'mathura': (0xFFDE8F5F, 0xFFFBE0C6), 'rameshwaram': (0xFF7FA7AE, 0xFFEFE6D0), 'kanyakumari': (0xFFD9774A, 0xFFF8CE9B)};
const _water = {'puri', 'gangasagar', 'kashi', 'ayodhya', 'rameshwaram', 'kanyakumari'};

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.motif);
  final String motif;
  @override
  void paint(Canvas c, Size z) {
    c.clipRect(Offset.zero & z);
    final (a, b) = _sky[motif] ?? _sky['puri']!;
    final r = Offset.zero & z, p = Paint(), h = z.height, g = h * .86, m = z.width / 2;
    c.drawRect(r, p..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(a), Color(b)]).createShader(r));
    p.shader = null;
    c.drawCircle(Offset(m + h * .95, h * .36), h * .17, p..color = const Color(0xDDFFF3DA));
    if (motif == 'vaishnodevi') {
      c.drawPath(Path()..addPolygon([Offset(0, g), Offset(z.width * .2, h * .3), Offset(z.width * .34, h * .65), Offset(m, h * .08), Offset(z.width * .7, h * .6), Offset(z.width * .86, h * .3), Offset(z.width, g)], true), p..color = const Color(0xFF6D7F86));
    }
    void spire(double x, double t, double w, Color k, {bool flag = true}) {
      final y = g - t;
      c.drawPath(Path()..moveTo(x - w / 2, g)..lineTo(x - w / 2, g - t * .3)..cubicTo(x - w / 2, g - t * .72, x - w * .12, g - t * .85, x, y)..cubicTo(x + w * .12, g - t * .85, x + w / 2, g - t * .72, x + w / 2, g - t * .3)..lineTo(x + w / 2, g)..close(), p..color = k);
      c.drawCircle(Offset(x, y - 2), w * .07, p);
      if (flag) {
        c.drawRect(Rect.fromLTWH(x - .8, y - h * .12, 1.6, h * .12), p);
        c.drawPath(Path()..addPolygon([Offset(x, y - h * .12), Offset(x + h * .08, y - h * .09), Offset(x, y - h * .06)], true), p..color = C.saffron);
      }
    }

    for (final (dx, t, w) in [(-1.5, .38, .27), (1.6, .42, .29), (-1.05, .3, .22), (2.3, .3, .24), (-2.2, .33, .25)]) {
      spire(m + dx * h, h * t, h * w, const Color(0x739A4A3A), flag: false);
    }
    spire(m - h * .36, h * .48, h * .34, C.maroon);
    spire(m + h * .36, h * .48, h * .34, C.maroon);
    spire(m, h * .66, h * .46, C.deep);
    c.drawRect(Rect.fromLTRB(m - h * .62, g - h * .14, m + h * .62, g), p..color = C.maroon);
    c.drawRRect(RRect.fromRectAndCorners(Rect.fromLTRB(m - h * .065, g - h * .16, m + h * .065, g), topLeft: Radius.circular(h * .065), topRight: Radius.circular(h * .065)), p..color = const Color(0xFFF6C26B));
    c.drawRect(Rect.fromLTRB(0, g, z.width, h), p..color = _water.contains(motif) ? const Color(0xFF9C5A42) : const Color(0xFF8A5A36));
    if (_water.contains(motif)) {
      for (var i = 0; i < 6; i++) {
        c.drawLine(Offset(z.width * (.04 + i * .17), g + h * (.05 + i % 2 * .04)), Offset(z.width * (.12 + i * .17), g + h * (.05 + i % 2 * .04)), p..color = const Color(0x99FFE3B8)..strokeWidth = 1.6);
      }
    }
  }

  @override
  bool shouldRepaint(_ScenePainter o) => o.motif != motif;
}

class DemoStrip extends StatelessWidget {
  const DemoStrip({super.key});
  @override
  Widget build(BuildContext context) => isDemoBuild ? Container(width: double.infinity, color: C.gold, padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 8), child: Text(t('DEMO MODE: all details are fictional'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: C.text))) : const SizedBox.shrink();
}

double seniorScale(double system, bool senior) => min(senior ? max(system, 1) * 1.2 : system, 2);
