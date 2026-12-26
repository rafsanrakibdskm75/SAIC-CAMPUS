import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// Non-credential metadata/cache table only (SRS §6.2: zero passwords or auth tokens in Drift).
class CacheEntries extends Table {
  TextColumn get cacheKey => text()();
  TextColumn get payloadJson => text()();
  DateTimeColumn get cachedAtUtc => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {cacheKey};
}

@DriftDatabase(tables: [CacheEntries])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'saic_campus_cache'));

  @override
  int get schemaVersion => 1;

  Future<void> upsertCacheEntry({
    required String cacheKey,
    required String payloadJson,
    required DateTime cachedAtUtc,
  }) async {
    await into(cacheEntries).insertOnConflictUpdate(
      CacheEntriesCompanion.insert(
        cacheKey: cacheKey,
        payloadJson: payloadJson,
        cachedAtUtc: cachedAtUtc.toUtc(),
      ),
    );
  }

  Future<CacheEntry?> readCacheEntry(String cacheKey) {
    return (select(
      cacheEntries,
    )..where((tbl) => tbl.cacheKey.equals(cacheKey))).getSingleOrNull();
  }

  static String scopedKey(String userId, String resource) =>
      'v1:$userId:$resource';

  Future<CacheEntry?> readValidCacheEntry(
    String cacheKey, {
    required Duration ttl,
    DateTime? nowUtc,
  }) async {
    final entry = await readCacheEntry(cacheKey);
    if (entry == null) return null;
    final now = (nowUtc ?? DateTime.now()).toUtc();
    if (now.difference(entry.cachedAtUtc.toUtc()) > ttl) {
      await (delete(
        cacheEntries,
      )..where((tbl) => tbl.cacheKey.equals(cacheKey))).go();
      return null;
    }
    return entry;
  }

  Future<int> purgeExpiredEntries({
    required Duration maxAge,
    DateTime? nowUtc,
  }) {
    final cutoff = (nowUtc ?? DateTime.now()).toUtc().subtract(maxAge);
    return (delete(
      cacheEntries,
    )..where((tbl) => tbl.cachedAtUtc.isSmallerThanValue(cutoff))).go();
  }

  Future<int> clearUserCache(String userId) {
    return (delete(
      cacheEntries,
    )..where((tbl) => tbl.cacheKey.like('v1:$userId:%'))).go();
  }
}
