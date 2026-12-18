import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:field_log/features/visits/data/repository.dart';
import 'package:field_log/features/visits/sync_service.dart';
import 'package:field_log/features/visits/visit.dart';
import 'package:flutter_test/flutter_test.dart';

import 'memory_store.dart';

class TestRemote {
  final calls = <String>[];
  bool fail = true;
  Completer<void>? gate;
  Future<void> send(Visit visit) async {
    calls.add(visit.id);
    await gate?.future;
    if (fail) throw Exception('Unavailable');
  }
}

void main() {
  late MemoryStore store;
  late TestRemote remote;
  late VisitRepository repo;
  late SyncService sync;
  final start = DateTime.utc(2026, 12, 18);
  bool online = true;
  Visit getRow() => store.rows.values.first;

  setUp(() {
    online = true;
    store = MemoryStore();
    remote = TestRemote();
    repo = VisitRepository(store, remote.send, clock: () => start);
    sync = SyncService(
      repo,
      available: () => online,
      onStorageError: () => fail('Store error'),
    );
    store.rows['a'] = Visit(
      id: 'a',
      shop: 'Valley',
      outcome: Outcome.closed,
      note: 'Friday',
      created: start,
    );
  });
  tearDown(() async {
    await sync.dispose();
    await repo.close();
  });

  test(
    'failure retains the original record and persists retry details',
    () async {
      await sync.request();
      final row = getRow();
      expect(row.status, SyncStatus.failed);
      expect(row.shop, 'Valley');
      expect(row.note, 'Friday');
      expect(row.attempts, 1);
      expect(row.syncedAt, isNull);
      expect(row.error, contains('Unavailable'));
      expect(row.retryAt, start.add(const Duration(seconds: 2)));
    },
  );

  test(
    'manual retry bypasses backoff and clears error only after acknowledgement',
    () async {
      await sync.request();
      remote.fail = false;
      await sync.request(id: 'a');
      expect(remote.calls, ['a', 'a']);
      expect(getRow().status, SyncStatus.synced);
      expect(getRow().syncedAt, start);
      expect(getRow().retryAt, isNull);
      expect(getRow().error, isNull);
    },
  );

  test(
    'overlapping triggers coalesce and include new visits during upload',
    () async {
      remote
        ..fail = false
        ..gate = Completer<void>();
      final run = sync.request();
      await repo.changes.firstWhere(
        (_) => getRow().status == SyncStatus.syncing,
      );
      expect(getRow().syncedAt, isNull);
      await repo.save('Second', Outcome.order, '');
      final again = sync.request(forceAll: true);
      expect(sync.request(), same(run));
      remote.gate!.complete();
      await Future.wait([run, again]);
      expect(remote.calls, [...store.rows.keys]);
      expect(await repo.queue(), isEmpty);
    },
  );

  test('startup recovers interrupted uploads even offline', () async {
    await store.update(getRow().transition(SyncStatus.syncing));
    online = false;
    await sync.request();
    expect(getRow().status, SyncStatus.pending);
    expect(remote.calls, isEmpty);
    online = true;
    remote.fail = false;
    await sync.request();
    expect(getRow().status, SyncStatus.synced);
  });

  test('failed upload does not block the next visit', () async {
    await repo.save('Next', Outcome.order, '');
    await sync.request();
    expect(remote.calls, store.rows.keys.toList());
    expect(
      store.rows.values.every((v) => v.status == SyncStatus.failed),
      isTrue,
    );
  });

  test('scheduled retries wait for due times and cap at one minute', () {
    fakeAsync((time) {
      final timed = VisitRepository(
        store,
        remote.send,
        clock: () => start.add(time.elapsed),
      );
      final engine = SyncService(
        timed,
        available: () => true,
        onStorageError: () => fail('Store error'),
      );
      engine.request();
      time.flushMicrotasks();
      for (final delay in [2, 4, 8, 16, 32, 60, 60]) {
        final count = remote.calls.length;
        expect(getRow().retryAt, timed.now().add(Duration(seconds: delay)));
        engine.request();
        time.elapse(Duration(milliseconds: delay * 1000 - 1));
        expect(remote.calls.length, count);
        time.elapse(const Duration(milliseconds: 1));
        expect(remote.calls.length, count + 1);
      }
      remote.fail = false;
      time.elapse(const Duration(seconds: 60));
      expect(getRow().status, SyncStatus.synced);
      expect(time.nonPeriodicTimerCount, 0);
      engine.dispose();
      timed.close();
      time.flushMicrotasks();
    });
  });

  test('timeout retains visit for retry', () {
    fakeAsync((time) {
      remote.gate = Completer<void>();
      sync.request();
      time.elapse(const Duration(seconds: 10));
      expect(getRow().status, SyncStatus.failed);
      expect(getRow().error, contains('Timeout'));
    });
  });

  test('fake endpoint acknowledges repeated keys once', () async {
    final receipts = <String>{};
    final fake = FakeRemote((id) async {
      receipts.add(id);
    }, latency: Duration.zero);
    await fake.send(getRow());
    await fake.send(getRow());
    expect(receipts, {'a'});
  });

  test('local day uses adjacent calendar midnights', () {
    final (start, end) = dayBounds(DateTime(2026, 12, 31, 23, 59).toUtc());
    expect(start, DateTime(2026, 12, 31));
    expect(end, DateTime(2027));
  });
}
