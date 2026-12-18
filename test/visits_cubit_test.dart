import 'dart:async';

import 'package:field_log/features/visits/cubit/visits_cubit.dart';
import 'package:field_log/features/visits/data/repository.dart';
import 'package:field_log/features/visits/visit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'memory_store.dart';

void main() {
  test('local midnight is inclusive, next midnight excluded, older uploads retained', () async {
    final start = DateTime(2026, 12, 31);
    final next = DateTime(2027);
    final store = MemoryStore();
    var now = start.subtract(const Duration(milliseconds: 1));
    final repo = VisitRepository(store, (_) async {}, clock: () => now.toUtc());
    addTearDown(repo.close);
    await repo.save('Yesterday', Outcome.closed, '');
    now = start;
    await repo.save('First', Outcome.closed, '');
    now = next.subtract(const Duration(milliseconds: 1));
    await repo.save('Last', Outcome.closed, '');
    now = next;
    await repo.save('Tomorrow', Outcome.closed, '');
    now = start;
    final view = await repo.snapshot();
    expect(view.today.map((v) => v.shop), unorderedEquals(['First', 'Last']));
    expect(view.queue, hasLength(4));
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'offline startup holds uploads, resume syncs once, close cancels listener',
    () async {
      const channel = MethodChannel('dev.fluttercommunity.plus/connectivity');
      const events = MethodChannel(
        'dev.fluttercommunity.plus/connectivity_status',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final check = Completer<List<String>>();
      var checks = 0;
      final eventsSeen = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (checks++ == 0) return check.future;
        return ['wifi'];
      });
      messenger.setMockMethodCallHandler(events, (call) async {
        eventsSeen.add(call.method);
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        messenger.setMockMethodCallHandler(events, null);
      });
      final uploads = <String>[];
      final remote = FakeRemote((id) async {
        uploads.add(id);
      }, latency: Duration.zero);
      final repo = VisitRepository(MemoryStore(), remote.send);
      final cubit = VisitsCubit(repo, remote);
      await repo.save('Counter', Outcome.closed, '');
      cubit.trigger();
      await Future<void>.delayed(Duration.zero);
      expect(uploads, isEmpty);
      check.complete(['none']);
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.connected, isFalse);
      expect(cubit.state.waiting, 1);
      expect(cubit.state.visits!.single.status, SyncStatus.pending);
      final synced = cubit.stream.firstWhere(
        (state) => state.visits?.single.status == SyncStatus.synced,
      );
      await cubit.resume();
      await synced.timeout(const Duration(seconds: 2));
      expect(uploads, hasLength(1));
      expect(cubit.state.waiting, 0);
      expect(cubit.state.visits!.single.status, SyncStatus.synced);
      await cubit.close();
      await cubit.resume();
      expect(eventsSeen, ['listen', 'cancel']);
      expect(checks, 2);
    },
  );
}
