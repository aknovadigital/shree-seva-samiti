import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'api.dart';
import 'db.dart';
import 'state.dart';

enum ScanKind { ok, duplicate, warning, invalid }

class ScanResult {
  const ScanResult(this.kind, this.message, {this.passenger, this.detail = ''});
  final ScanKind kind;
  final String message, detail;
  final Json? passenger;
}

/// Decides on the phone itself, so scanning is instant and works without internet.
/// The server checks every scan again when it arrives.
class ScanDesk {
  ScanDesk(this.db, this.pack, this.userId, {DateTime Function()? now}) : _now = now ?? DateTime.now {
    for (final p in (pack['passengers'] as List).cast<Json>()) {
      _byHash[p['token_hash'] as String] = p;
    }
  }
  final AppDb db;
  final Json pack;
  final String userId;
  final DateTime Function() _now;
  final _byHash = <String, Json>{};

  Future<ScanResult> scan(String raw, Json checkpoint, {Json? duty}) async {
    final token = raw.trim();
    if (!RegExp(r'^SSS1\.[A-Za-z0-9_-]{16,64}$').hasMatch(token)) return const ScanResult(ScanKind.invalid, 'This is not a Yatri card');
    final p = _byHash[sha256.convert(utf8.encode(token)).toString()];
    if (p == null) {
      await _queue({'token': token, 'method': 'qr'}, checkpoint, duty, null);
      return const ScanResult(ScanKind.warning, 'Not on your list', detail: 'Sent to the office for checking');
    }
    return _mark(p, checkpoint, duty, {'token': token, 'method': 'qr'});
  }

  Future<ScanResult> manual(Json p, Json checkpoint, {Json? duty, String status = 'present'}) => _mark(p, checkpoint, duty, {'passenger_id': p['id'], 'method': 'manual', 'status': status}, status: status);

  Future<ScanResult> _mark(Json p, Json cp, Json? duty, Json op, {String status = 'present'}) async {
    if (await db.mark(cp['id'], p['id']) != null) return ScanResult(ScanKind.duplicate, 'Already marked', passenger: p);
    await db.transaction(() async {
      await db.setMark(cp['id'], p['id'], status);
      await _queue(op, cp, duty, p['id'] as String);
    });
    final bus = (p['buses'] as List? ?? const []).cast<Json>().where((b) => b['stay_id'] == cp['stay_id']).firstOrNull;
    if ('${cp['kind']}'.startsWith('bus') && duty?['trip_id'] != null && bus != null && bus['trip_id'] != duty!['trip_id']) {
      return ScanResult(ScanKind.warning, 'Wrong bus', passenger: p, detail: '${bus['bus']}');
    }
    return ScanResult(ScanKind.ok, 'Present', passenger: p);
  }

  Future<void> _queue(Json op, Json cp, Json? duty, String? pax) {
    final id = newId();
    return db.enqueue(id, 'attendance', jsonEncode({...op, 'op_id': id, 'checkpoint_id': cp['id'], 'trip_id': duty?['trip_id'], 'scanned_at': _now().toUtc().toIso8601String(), 'offline': true, '_pax': pax, '_by': userId}));
  }
}

final deskProvider = Provider.autoDispose<ScanDesk?>((ref) {
  final p = ref.watch(dataProvider('/volunteer/pack')).value, id = ref.watch(sessionProvider).value?.me?['id'];
  return p == null || id == null ? null : ScanDesk(ref.watch(dbProvider), p.data as Json, id as String);
});
final marksProvider = StreamProvider.autoDispose.family<Map<String, Mark>, String>((ref, cp) => ref.watch(dbProvider).watchMarks(cp).map((l) => {for (final m in l) m.passengerId: m}));
