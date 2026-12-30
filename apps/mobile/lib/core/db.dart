import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'db.g.dart';

/// Last good copy of everything the person has opened. Private data is cleared on logout.
class CacheEntries extends Table {
  TextColumn get key => text()();
  TextColumn get json => text()();
  DateTimeColumn get savedAt => dateTime()();
  @override
  Set<Column> get primaryKey => {key};
}

/// Actions made without internet. They stay here until the server confirms them.
class PendingOps extends Table {
  TextColumn get id => text()();
  TextColumn get kind => text()(); // attendance, emergency
  TextColumn get json => text()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get error => text().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}

/// Attendance known on this phone, whether or not it has reached the server.
class Marks extends Table {
  TextColumn get checkpointId => text()();
  TextColumn get passengerId => text()();
  TextColumn get status => text()();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();
  @override
  Set<Column> get primaryKey => {checkpointId, passengerId};
}

@DriftDatabase(tables: [CacheEntries, PendingOps, Marks])
class AppDb extends _$AppDb {
  AppDb([QueryExecutor? e]) : super(e ?? driftDatabase(name: 'shree_seva_samiti'));
  @override
  int get schemaVersion => 1;

  Future<CacheEntry?> cached(String k) => (select(cacheEntries)..where((t) => t.key.equals(k))).getSingleOrNull();
  Future<void> save(String k, String json) => into(cacheEntries).insertOnConflictUpdate(CacheEntriesCompanion.insert(key: k, json: json, savedAt: DateTime.now()));
  Future<void> forget(String k) => (delete(cacheEntries)..where((t) => t.key.equals(k))).go();
  Future<List<PendingOp>> pending([String? kind]) => (select(pendingOps)..where((t) => kind == null ? const Constant(true) : t.kind.equals(kind))..orderBy([(t) => OrderingTerm(expression: t.createdAt)])).get();
  Stream<int> watchPending() => (selectOnly(pendingOps)..addColumns([pendingOps.id.count()])).map((r) => r.read(pendingOps.id.count()) ?? 0).watchSingle();
  Future<void> enqueue(String id, String kind, String json) => into(pendingOps).insertOnConflictUpdate(PendingOpsCompanion.insert(id: id, kind: kind, json: json, createdAt: DateTime.now()));
  Future<void> done(String id) => (delete(pendingOps)..where((t) => t.id.equals(id))).go();
  Future<void> failed(String id, String error) => (update(pendingOps)..where((t) => t.id.equals(id))).write(PendingOpsCompanion(error: Value(error)));
  Stream<List<Mark>> watchMarks(String cp) => (select(marks)..where((t) => t.checkpointId.equals(cp))).watch();
  Future<Mark?> mark(String cp, String pax) => (select(marks)..where((t) => t.checkpointId.equals(cp) & t.passengerId.equals(pax))).getSingleOrNull();
  Future<void> setMark(String cp, String pax, String status, {bool synced = false}) => into(marks).insertOnConflictUpdate(MarksCompanion.insert(checkpointId: cp, passengerId: pax, status: status, synced: Value(synced)));
  Future<void> dropMark(String cp, String pax) => (delete(marks)..where((t) => t.checkpointId.equals(cp) & t.passengerId.equals(pax))).go();

  /// Replaces server-confirmed marks, keeping anything still waiting to be sent.
  Future<void> loadServerMarks(List<Map<String, dynamic>> rows) => transaction(() async {
        await (delete(marks)..where((t) => t.synced.equals(true))).go();
        final waiting = {for (final m in await select(marks).get()) '${m.checkpointId}${m.passengerId}'};
        await batch((b) => b.insertAll(marks, [
              for (final r in rows)
                if (!waiting.contains('${r['checkpoint_id']}${r['passenger_id']}')) MarksCompanion.insert(checkpointId: r['checkpoint_id'], passengerId: r['passenger_id'], status: r['status'], synced: const Value(true)),
            ], mode: InsertMode.insertOrReplace));
      });

  /// Logout keeps unsent attendance; everything else about the person is erased.
  Future<void> clearPrivate() async {
    await (delete(cacheEntries)..where((t) => t.key.like('/public/%').not())).go();
    await (delete(marks)..where((t) => t.synced.equals(true))).go();
  }
}
