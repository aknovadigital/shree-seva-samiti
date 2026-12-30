import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'db.dart';
import 'i18n.dart';

String newId() {
  final r = Random.secure(), b = List.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

final prefsProvider = Provider<SharedPreferences>((_) => throw UnimplementedError());
final dbProvider = Provider<AppDb>((ref) {
  final d = AppDb();
  ref.onDispose(d.close);
  return d;
});

abstract class TokenStore {
  Future<String?> read();
  Future<void> write(String? t);
}

class SecureTokenStore implements TokenStore {
  static const _s = FlutterSecureStorage();
  @override
  Future<String?> read() => _s.read(key: 'token').catchError((_) => null);
  @override
  Future<void> write(String? t) => t == null ? _s.delete(key: 'token') : _s.write(key: 'token', value: t);
}

final tokenStoreProvider = Provider<TokenStore>((_) => SecureTokenStore());

class Settings {
  const Settings({required this.lang, required this.senior, required this.onboarded, required this.server});
  final String lang, server;
  final bool senior, onboarded;
  Settings copy({String? lang, bool? senior, bool? onboarded, String? server}) => Settings(lang: lang ?? this.lang, senior: senior ?? this.senior, onboarded: onboarded ?? this.onboarded, server: server ?? this.server);
}

class SettingsNotifier extends Notifier<Settings> {
  SharedPreferences get _p => ref.read(prefsProvider);
  @override
  Settings build() {
    final s = Settings(lang: _p.getString('lang') ?? 'en', senior: _p.getBool('senior') ?? false, onboarded: _p.getBool('onboarded') ?? false, server: _p.getString('server') ?? defaultServer);
    currentLang = s.lang;
    return s;
  }

  Future<void> set({String? lang, bool? senior, bool? onboarded, String? server, bool remote = true}) async {
    currentLang = lang ?? state.lang;
    state = state.copy(lang: lang, senior: senior, onboarded: onboarded, server: server);
    await _p.setString('lang', state.lang);
    await _p.setBool('senior', state.senior);
    await _p.setBool('onboarded', state.onboarded);
    await _p.setString('server', state.server);
    if (remote && (lang != null || senior != null) && ref.read(sessionProvider).value?.me != null) {
      // A missing connection only delays this preference; it is already saved on the phone.
      await ref.read(apiProvider).patch('/me', {'lang': state.lang, 'senior_mode': state.senior}).catchError((_) => null);
    }
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, Settings>(SettingsNotifier.new);

final apiProvider = Provider<Api>((ref) {
  final a = Api(server: ref.watch(settingsProvider.select((s) => s.server)));
  a.device = ref.read(prefsProvider).getString('device');
  return a;
});

enum Role { guest, yatri, volunteer, management }

class Session {
  const Session({this.me});
  final Json? me;
  bool can(String p) => ((me?['permissions'] as List?) ?? const []).contains(p);
  List<String> get roles => ((me?['roles'] as List?) ?? const []).cast<String>();
  Role get role {
    if (me == null) return Role.guest;
    if (me!['is_staff'] != true) return Role.yatri;
    return roles.any((r) => const {'volunteer', 'coach_incharge', 'bus_incharge', 'hotel_incharge'}.contains(r)) ? Role.volunteer : Role.management;
  }
}

class SessionNotifier extends AsyncNotifier<Session> {
  @override
  Future<Session> build() async {
    final api = ref.watch(apiProvider), db = ref.read(dbProvider);
    api.onSignedOut = () => unawaited(signOut(expired: true));
    api.token = await ref.read(tokenStoreProvider).read();
    if (api.token == null) return const Session();
    try {
      final me = await api.get('/me') as Json;
      await db.save('/me', jsonEncode(me));
      return Session(me: me);
    } on ApiError catch (e) {
      final c = e.offline ? await db.cached('/me') : null;
      return Session(me: c == null ? null : jsonDecode(c.json) as Json);
    }
  }

  /// The office can switch features on or off at any time. Saved copies of pages that are now closed are removed.
  Future<void> refreshAccess() async {
    final old = state.value?.me;
    if (old == null) return;
    try {
      final api = ref.read(apiProvider), db = ref.read(dbProvider), me = await api.get('/me') as Json;
      final was = {...(old['permissions'] as List)}, now = {...(me['permissions'] as List)};
      if (!ref.mounted || was.length == now.length && was.containsAll(now)) return;
      if (was.difference(now).isNotEmpty) await db.clearPrivate();
      await db.save('/me', jsonEncode(me));
      if (ref.mounted) state = AsyncData(Session(me: me));
    } on ApiError {
      // Tried again when the connection returns; the server blocks closed features meanwhile.
    }
  }

  Future<void> signIn({String? key, String? phone, required String otp}) async {
    final api = ref.read(apiProvider), r = await api.post('/demo/login', {'key': ?key, 'phone': ?phone, 'otp': otp, 'device': 'Android'}) as Json;
    api.token = r['token'] as String;
    await ref.read(tokenStoreProvider).write(api.token);
    final me = await api.get('/me') as Json;
    await ref.read(dbProvider).save('/me', jsonEncode(me));
    await ref.read(settingsProvider.notifier).set(lang: me['lang'] as String?, senior: me['senior_mode'] as bool?, remote: false);
    state = AsyncData(Session(me: me));
  }

  Future<void> signOut({bool expired = false}) async {
    final api = ref.read(apiProvider);
    if (api.token == null) return;
    if (!expired) await api.post('/logout').catchError((_) => null);
    api.token = null;
    await ref.read(tokenStoreProvider).write(null);
    await ref.read(dbProvider).clearPrivate();
    state = const AsyncData(Session());
  }
}

final sessionProvider = AsyncNotifierProvider<SessionNotifier, Session>(SessionNotifier.new);

class Cached {
  const Cached(this.data, this.at, {this.error});
  final dynamic data;
  final DateTime at;
  final ApiError? error;
  bool get stale => error != null;
}

/// Which server topics refresh which pages.
const _topics = {
  'live': ['/live', '/my/cards', '/my/bookings', '/control-room', '/bus/'],
  'cards': ['/my/cards', '/volunteer/pack'],
  'allocations': ['/my/cards', '/bookings/', '/volunteer/pack'],
  'bookings': ['/my/bookings', '/bookings/', '/public/yatras', '/dashboard', '/list/'],
  'payments': ['/my/bookings', '/bookings/', '/dashboard', '/list/'],
  'announcements': ['/my/notices'],
  'emergency': ['/my/emergencies', '/control-room', '/list/emergencies'],
  'attendance': ['/control-room', '/my/cards', '/attendance'],
  'dashboard': ['/dashboard'],
  'tickets': ['/my/tickets'],
  'lost_found': ['/my/lost-found'],
  'volunteers': ['/volunteer/pack'],
};

/// Shows the saved copy at once, then the fresh one. Without internet the saved copy stays, marked with its time.
class DataNotifier extends AsyncNotifier<Cached> {
  DataNotifier(this.path);
  final String path;
  bool _busy = false, _again = false;
  @override
  Future<Cached> build() async {
    ref.watch(sessionProvider.select((s) => s.value?.me?['id']));
    ref.listen(eventsProvider, (_, e) {
      final t = e.value;
      if (t != null && (t.$1 == '*' || (_topics[t.$1] ?? const []).any(path.startsWith))) refresh();
    });
    final c = await ref.read(dbProvider).cached(path);
    if (c != null) {
      Future.microtask(refresh);
      return Cached(jsonDecode(c.json), c.savedAt);
    }
    return _load();
  }

  Future<Cached> _load() async {
    final d = await ref.read(apiProvider).get(path);
    await ref.read(dbProvider).save(path, jsonEncode(d));
    return Cached(d, DateTime.now());
  }

  Future<void> refresh() async {
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    try {
      final v = await _load();
      if (ref.mounted) state = AsyncData(v);
    } on ApiError catch (e, st) {
      if (!ref.mounted) return;
      final old = state.value;
      state = old != null && e.status != 403 && e.status != 404 ? AsyncData(Cached(old.data, old.at, error: e)) : AsyncError(e, st);
    } finally {
      _busy = false;
    }
    if (_again && ref.mounted) {
      _again = false;
      await refresh();
    }
  }
}

final dataProvider = AsyncNotifierProvider.autoDispose.family<DataNotifier, Cached, String>(DataNotifier.new, retry: (_, _) => null);

/// True while the live connection to the server is up.
class OnlineNotifier extends Notifier<bool> {
  @override
  bool build() => true;
  void set(bool v) => state = v;
}

final onlineProvider = NotifierProvider<OnlineNotifier, bool>(OnlineNotifier.new);

final eventsProvider = StreamProvider<(String, int)>((ref) async* {
  final api = ref.watch(apiProvider);
  final id = ref.watch(sessionProvider.select((s) => s.value?.me?['id']));
  if (id == null) return;
  var n = 0, wait = 1;
  while (ref.mounted) {
    try {
      await for (final t in api.events()) {
        if (t == 'hello') {
          ref.read(onlineProvider.notifier).set(true);
          wait = 1;
          unawaited(ref.read(syncProvider.notifier).run());
          unawaited(ref.read(sessionProvider.notifier).refreshAccess());
          yield ('*', ++n);
        } else if (t == 'access') {
          await ref.read(sessionProvider.notifier).refreshAccess();
          yield ('*', ++n);
        } else if (t != 'ping') {
          yield (t, ++n);
        }
      }
    } catch (_) {
      // Lost connection: shown to the person as "offline", then retried below.
    }
    if (!ref.mounted) return;
    ref.read(onlineProvider.notifier).set(false);
    await Future<void>.delayed(Duration(seconds: wait));
    wait = min(wait * 2, 20);
  }
}, retry: (_, _) => null);

/// Sends everything recorded without internet. Safe to run any number of times.
class SyncNotifier extends Notifier<bool> {
  @override
  bool build() => false;
  Future<List<Json>> run() async {
    if (state) return const [];
    state = true;
    final db = ref.read(dbProvider), api = ref.read(apiProvider), problems = <Json>[];
    try {
      final me = ref.read(sessionProvider).value?.me?['id'];
      final ops = (await db.pending()).where((o) => jsonDecode(o.json)['_by'] == me).toList();
      for (final o in ops.where((o) => o.kind == 'emergency')) {
        await api.post('/emergency', (jsonDecode(o.json) as Json)..remove('_by'));
        await db.done(o.id);
      }
      final scans = ops.where((o) => o.kind == 'attendance').toList();
      for (var i = 0; i < scans.length; i += 200) {
        final part = scans.skip(i).take(200).toList();
        final res = (await api.post('/attendance/sync', {'ops': [for (final o in part) (jsonDecode(o.json) as Json)..remove('_by')..remove('_pax')]}) as List).cast<Json>();
        for (final r in res) {
          final op = part.firstWhere((o) => o.id == r['op_id']), j = jsonDecode(op.json) as Json;
          if (r['result'] == 'recorded' || r['result'] == 'duplicate') {
            if (j['_pax'] != null) await db.setMark(j['checkpoint_id'], j['_pax'], j['status'] ?? 'present', synced: true);
          } else {
            problems.add({...r, 'pax': j['_pax']});
            if (j['_pax'] != null) await db.dropMark(j['checkpoint_id'], j['_pax']);
          }
          await db.done(op.id);
        }
      }
    } on ApiError catch (e) {
      if (!e.offline) for (final o in await db.pending()) { await db.failed(o.id, e.message); }
    } finally {
      state = false;
    }
    return problems;
  }
}

final syncProvider = NotifierProvider<SyncNotifier, bool>(SyncNotifier.new);
final pendingProvider = StreamProvider<int>((ref) => ref.watch(dbProvider).watchPending());

/// Real notifications on this phone while the app is running.
class Notices {
  static final _p = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static Future<void> init() async {
    try {
      await _p.initialize(settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));
      _ready = true;
    } on PlatformException {
      _ready = false;
    }
  }

  static Future<bool> ask() async => await _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission() ?? false;
  static Future<void> show(String title, String body, {bool urgent = false}) async {
    if (!_ready) return;
    await _p.show(id: title.hashCode & 0x7fffffff, title: title, body: body, notificationDetails: NotificationDetails(android: AndroidNotificationDetails(urgent ? 'urgent' : 'updates', urgent ? 'Emergency updates' : 'Yatra updates', importance: urgent ? Importance.max : Importance.high, priority: Priority.high)));
  }
}
