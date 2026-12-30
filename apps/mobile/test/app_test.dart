import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shree_seva_samiti/core/api.dart';
import 'package:shree_seva_samiti/core/db.dart';
import 'package:shree_seva_samiti/core/i18n.dart';
import 'package:shree_seva_samiti/core/scan.dart';
import 'package:shree_seva_samiti/core/state.dart';
import 'package:shree_seva_samiti/core/ui.dart';
import 'package:shree_seva_samiti/features/booking.dart';
import 'package:shree_seva_samiti/features/cards.dart';
import 'package:shree_seva_samiti/features/onboarding.dart';

const token = 'SSS1.abcdefghijklmnopqrstuvwx';
Json card({String ticket = 'full'}) => {'id': 'p1', 'ticket': ticket, 'yatri_seq': 101, 'yatri_no': 'SSS-2027-000002-01', 'full_name': 'Demo Yatri', 'age': ticket == 'full' ? 46 : 7, 'gender': 'male', 'token': token, 'yatra': 'Demo Yatra', 'start_date': '2027-01-10', 'end_date': '2027-01-20', 'coach': 'S4', 'berth': ticket == 'full' ? 21 : null, 'berth_type': ticket == 'full' ? 'LB' : null, 'booking_status': 'confirmed'};

void main() {
  setUpAll(() => initializeDateFormatting());
  tearDown(() => currentLang = 'en');

  test('every phrase in the app has Gujarati and Hindi', () {
    final missing = <String>{}, lit = RegExp(r"\bt\('((?:[^'\\$]|\\.)*)'\)");
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      for (final m in lit.allMatches(f.readAsStringSync())) {
        if (!phrases.containsKey(m[1]!.replaceAll(r"\'", "'"))) missing.add(m[1]!);
      }
    }
    expect(missing, isEmpty);
    expect(phrases.entries.where((e) => e.value.$1.isEmpty || e.value.$2.isEmpty), isEmpty);
    final gu = RegExp('[\u0A80-\u0AFF]'), hi = RegExp('[\u0900-\u097F]');
    for (final e in phrases.entries) {
      expect(hi.hasMatch(e.value.$1.replaceAll('।', '')), isFalse, reason: 'Hindi letters in the Gujarati of "${e.key}"');
      expect(gu.hasMatch(e.value.$2), isFalse, reason: 'Gujarati letters in the Hindi of "${e.key}"');
    }
  });

  test('language changes at once', () {
    currentLang = 'gu';
    expect(t('My train'), 'મારી ટ્રેન');
    currentLang = 'hi';
    expect(t('My train'), 'मेरी ट्रेन');
  });

  test('money uses Indian grouping', () => expect(money(12500000), contains('1,25,000')));

  test('child under 5, minor 5 to 9, full ticket from 10', () {
    final y = {'child_max_age': 4, 'minor_max_age': 9}, cat = {'child_paise': 1, 'minor_paise': 2, 'adult_paise': 3};
    expect([0, 4, 5, 9, 10, 70].map((a) => fareFor(y, cat, a)), [1, 1, 2, 2, 3, 3]);
  });

  test('a yatra without coaches or stations cannot be booked yet', () {
    expect(canBook({'categories': [], 'stations': [1]}), isFalse);
    expect(canBook({'categories': [1], 'stations': []}), isFalse);
    expect(canBook({'categories': [1], 'stations': [1]}), isTrue);
  });

  test('scanning works without internet, once per person, and is kept to send later', () async {
    final db = AppDb(NativeDatabase.memory()), p = {'id': 'p1', 'full_name': 'Demo', 'token_hash': sha256.convert(utf8.encode(token)).toString(), 'buses': [{'stay_id': 's1', 'trip_id': 't1', 'bus': '4'}]};
    final desk = ScanDesk(db, {'passengers': [p]}, 'v1'), cp = {'id': 'c1', 'kind': 'bus', 'stay_id': 's1'};
    expect((await desk.scan(token, cp, duty: {'trip_id': 't1'})).kind, ScanKind.ok);
    expect((await desk.scan(token, cp, duty: {'trip_id': 't1'})).kind, ScanKind.duplicate);
    expect((await desk.scan('https://example.com', cp)).kind, ScanKind.invalid);
    expect((await desk.scan(token, {...cp, 'id': 'c2'}, duty: {'trip_id': 't2'})).message, 'Wrong bus');
    final waiting = await db.pending('attendance');
    expect(waiting, hasLength(2));
    expect(waiting.map((w) => (jsonDecode(w.json) as Map)['op_id']).toSet(), hasLength(2));
    await db.close();
  });

  test('a late refusal of an older request does not end a new login', () async {
    HttpOverrides.global = null;
    final sv = await HttpServer.bind('127.0.0.1', 0);
    sv.listen((r) async {
      if (r.uri.path.endsWith('/slow')) await Future<void>.delayed(const Duration(milliseconds: 150));
      r.response.statusCode = 401;
      await r.response.close();
    });
    var out = 0;
    final api = Api(server: 'http://127.0.0.1:${sv.port}', onSignedOut: () => out++);
    final slow = expectLater(api.get('/slow'), throwsA(isA<ApiError>()));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    api.token = 'new';
    await slow;
    expect(out, 0);
    await expectLater(api.get('/now'), throwsA(isA<ApiError>()));
    expect(out, 1);
    await sv.close(force: true);
  });

  Future<void> show(WidgetTester w, Widget child, {double scale = 1}) async {
    w.view.physicalSize = const Size(360 * 3, 780 * 3);
    w.view.devicePixelRatio = 3;
    addTearDown(w.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance(), db = AppDb(NativeDatabase.memory());
    addTearDown(db.close);
    await w.pumpWidget(ProviderScope(overrides: [prefsProvider.overrideWithValue(prefs), dbProvider.overrideWithValue(db)], child: MaterialApp(home: MediaQuery(data: MediaQueryData(size: const Size(360, 780), textScaler: TextScaler.linear(scale)), child: Scaffold(body: SingleChildScrollView(child: child))))));
    await w.pump();
  }

  for (final lang in ['en', 'gu', 'hi']) {
    testWidgets('Yatri card fits a small phone with large letters ($lang)', (w) async {
      currentLang = lang;
      await show(w, YatriCard(card()), scale: 1.5);
      expect(find.text('101'), findsOneWidget);
      expect(find.text('21'), findsOneWidget);
      expect(w.takeException(), isNull);
    });
  }

  testWidgets('a minor is shown with the family, without a berth', (w) async {
    await show(w, YatriCard(card(ticket: 'minor')));
    expect(find.text('With family'), findsOneWidget);
    expect(find.text('S4'), findsOneWidget);
    expect(find.text('null'), findsNothing);
  });

  test('onboarding is part of the build', () => expect(LoginPage.new, isNotNull));
}
