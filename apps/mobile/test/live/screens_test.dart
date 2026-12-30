// Opens every screen of the real app against a running demo server and saves a picture of each.
// SERVER=http://localhost:8787 SHOTS=/some/folder flutter test test/live
import 'dart:io';
import 'dart:ui' as ui;
import 'package:drift/native.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shree_seva_samiti/core/db.dart';
import 'package:shree_seva_samiti/core/i18n.dart';
import 'package:shree_seva_samiti/core/state.dart';
import 'package:shree_seva_samiti/main.dart';

class MemoryToken implements TokenStore {
  String? v;
  @override
  Future<String?> read() async => v;
  @override
  Future<void> write(String? t) async => v = t;
}

final server = Platform.environment['SERVER'], shots = Platform.environment['SHOTS'], only = Platform.environment['ONLY'];

void main() {
  final binding = LiveTestWidgetsFlutterBinding();
  for (final c in ['method', 'event', 'deviceOrientation']) {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel('dev.steenbakker.mobile_scanner/scanner/$c'), (_) async => null);
  }
  HttpOverrides.global = null;
  setUpAll(() async {
    await initializeDateFormatting();
    for (final (n, files) in [('Inter', ['Inter-Regular', 'Inter-SemiBold']), ('Poppins', ['Poppins-Medium', 'Poppins-SemiBold']), ('NotoGujarati', ['NotoSansGujarati-Regular', 'NotoSansGujarati-SemiBold']), ('NotoDevanagari', ['NotoSansDevanagari-Regular', 'NotoSansDevanagari-SemiBold'])]) {
      final l = FontLoader(n);
      for (final f in files) { l.addFont(rootBundle.load('assets/fonts/$f.ttf')); }
      await l.load();
    }
    await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  Future<void> run(WidgetTester w, String who, {String? lang, bool? senior, List<String> pages = const [], bool tabs = true, bool book = false}) async {
    if (server == null) return markTestSkipped('Set SERVER to run this');
    final bad = <String>[], english = <String>{}, old = FlutterError.onError;
    await w.binding.setSurfaceSize(const Size(360, 740));
    SharedPreferences.setMockInitialValues({'onboarded': true, 'server': server!, 'device': 'test'});
    final prefs = await SharedPreferences.getInstance(), db = AppDb(NativeDatabase.memory()), key = GlobalKey();
    final box = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs), dbProvider.overrideWithValue(db), tokenStoreProvider.overrideWithValue(MemoryToken())]);
    var at = 'start';
    // There is no camera on a test computer.
    FlutterError.onError = (d) => d.exception is MissingPluginException ? null : bad.add('$who $at: ${d.exceptionAsString().split('\n').first}');
    await w.pumpWidget(UncontrolledProviderScope(container: box, child: RepaintBoundary(key: key, child: const SevaApp())));
    Future<void> snap(String name) async {
      for (var i = 0; i < 12; i++) {
        await w.pump(const Duration(milliseconds: 120));
        if (i > 3 && find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
      }
      final texts = find.byType(Text).evaluate().map((e) => (e.widget as Text).data ?? '').join(' | ');
      if (RegExp(r'\bnull\b|Instance of|undefined').hasMatch(texts)) bad.add('$who $name shows a raw value: ${RegExp(r'.{0,40}(null|Instance of|undefined).{0,20}').firstMatch(texts)?.group(0)}');
      if (RegExp('Something went wrong|No connection to the server').hasMatch(texts)) bad.add('$who $name shows an error');
      if (lang == 'gu') english.addAll(texts.split(' | ').where((x) => RegExp(r'[A-Za-z]{3}').hasMatch(x)));
      if (shots != null) {
        final img = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 1);
        final data = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$shots/$who-${name.replaceAll('/', '_')}.png').writeAsBytesSync(data!.buffer.asUint8List());
      }
    }

    try {
    await box.read(sessionProvider.future);
    if (who != 'guest') await box.read(sessionProvider.notifier).signIn(key: who, otp: '123456');
    if (lang != null || senior != null) await box.read(settingsProvider.notifier).set(lang: lang, senior: senior, remote: false);
    final go = box.read(routerProvider);
    go.go('/');
    await snap('home');
    if (tabs) {
      final n = w.widget<NavigationBar>(find.byType(NavigationBar)).destinations.length;
      for (var i = 1; i < n; i++) {
        at = 'tab$i';
        w.widget<NavigationBar>(find.byType(NavigationBar)).onDestinationSelected!(i);
        await snap('tab$i');
      }
    }
    final api = box.read(apiProvider), yatras = (await api.get('/public/yatras') as List), y = (yatras.where((y) => y['code'] == 'VAC27').firstOrNull ?? yatras.firstOrNull)?['id'];
    final mine = who == 'guest' ? const [] : (await api.get('/my/bookings') as List), b = mine.where((b) => b['yatra_id'] == y).firstOrNull?['id'];
    for (final p in pages) {
      at = p;
      if (p.contains(':b') && b == null && y == null) continue;
      if (p.contains(':b') && b == null) { bad.add('$who has no booking for $p'); continue; }
      go.go('/');
      if (p.contains(':y') && y == null || p.contains(':b') && b == null) continue; // an empty database
      go.push(p.replaceAll(':y', '$y').replaceAll(':b', '$b'));
      await snap(p);
    }
    if (book && y != null) {
      // Taps through a real booking and a practice payment, the way a yatri does.
      Future<void> tap(String text) async {
        at = 'tap "$text"';
        final f = find.text(text).last;
        await w.ensureVisible(f);
        for (var i = 0; i < 6; i++) { await w.pump(const Duration(milliseconds: 120)); } // let scrolling settle
        await w.tap(f);
        await snap('flow-${text.replaceAll(RegExp('[^A-Za-z]'), '')}');
      }
      go.go('/');
      go.push('/yatra/$y');
      await snap('flow-details');
      await tap('Book this yatra');
      await tap('Continue');
      await tap('Add a person');
      await w.enterText(find.byType(TextFormField).first, 'Phone Yatri');
      await tap('Choose');
      await tap('OK');
      await tap('Save');
      await tap('Continue');
      await tap('I accept the terms and cancellation charges');
      await tap('Confirm booking');
      await tap('Pay now');
      await tap(find.textContaining('Full ').evaluate().map((e) => (e.widget as Text).data!).last);
      await tap('Continue');
      await tap('Payment succeeds');
      await snap('flow-paid');
      if (find.text('Payment received').evaluate().isEmpty) bad.add('the payment was not received');
      final l = (await api.get('/my/bookings') as List).where((b) => b['yatra_id'] == y);
      if (l.isEmpty || l.first['balance_paise'] != 0) bad.add('the booking is not fully paid: $l');
    }
    } catch (e, st) {
      bad.add('$who $at stopped: $e\n${st.toString().split('\n').take(6).join('\n')}');
    }
    await w.pumpWidget(const SizedBox());
    box.dispose();
    await w.pump(const Duration(milliseconds: 100));
    await db.close();
    currentLang = 'en';
    FlutterError.onError = old;
    if (shots != null && english.isNotEmpty) File('$shots/english-$who.txt').writeAsStringSync((english.toList()..sort()).join('\n'));
    expect(bad, isEmpty);
  }

  const yatri = ['/yatras', '/yatra/:y', '/book/:y', '/booking/:b', '/pay/:b', '/bookings', '/card', '/train', '/bus', '/hotel', '/family-status', '/sos', '/help', '/faq', '/tickets', '/lost-found', '/gallery', '/checklist', '/feedback/:y', '/family', '/privacy'];
  bool on(String n) => only == null || only!.split(',').contains(n);
  if (on('guest')) testWidgets('guest', (w) => run(w, 'guest', pages: ['/welcome', '/login', '/yatra/:y', '/help']), timeout: const Timeout(Duration(minutes: 3)));
  if (on('family')) testWidgets('family owner', (w) => run(w, 'family_owner', lang: 'en', pages: yatri), timeout: const Timeout(Duration(minutes: 3)));
  if (on('book')) testWidgets('book and pay', (w) => run(w, 'yatri', lang: 'en', tabs: false, book: true), timeout: const Timeout(Duration(minutes: 3)));
  if (on('gu')) testWidgets('yatri in Gujarati', (w) => run(w, 'yatri', lang: 'gu', pages: yatri), timeout: const Timeout(Duration(minutes: 3)));
  if (on('senior')) testWidgets('senior in Hindi', (w) => run(w, 'senior_yatri', lang: 'hi', senior: true, pages: yatri), timeout: const Timeout(Duration(minutes: 3)));
  if (on('team')) {
    testWidgets('coach in-charge', (w) => run(w, 'coach_incharge', pages: ['/help', '/emergencies']), timeout: const Timeout(Duration(minutes: 3)));
    testWidgets('bus in-charge', (w) => run(w, 'bus_incharge', lang: 'gu'), timeout: const Timeout(Duration(minutes: 3)));
    testWidgets('management', (w) => run(w, 'org_admin', pages: ['/find-bookings', '/emergencies', '/control', '/announce', '/book/:y']), timeout: const Timeout(Duration(minutes: 3)));
  }
}
