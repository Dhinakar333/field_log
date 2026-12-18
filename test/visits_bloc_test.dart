import 'dart:async';

import 'package:field_log/features/visits/bloc/visits/visits_bloc.dart';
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
    'demo events and a manual retry sync a saved visit exactly once',
    () async {
      const channel = MethodChannel('dev.fluttercommunity.plus/connectivity');
      const events = MethodChannel(
        'dev.fluttercommunity.plus/connectivity_status',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (_) async => ['wifi']);
      messenger.setMockMethodCallHandler(events, (_) async => null);
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        messenger.setMockMethodCallHandler(events, null);
      });
      final uploads = <String>[];
      final remote = FakeRemote((id) async {
        uploads.add(id);
      }, latency: Duration.zero);
      final repo = VisitRepository(
        MemoryStore(),
        remote.send,
        clock: () => DateTime.utc(2026, 12, 18),
      );
      final bloc = VisitsBloc(repo, remote);
      addTearDown(bloc.close);
      Future<VisitsState> waitFor(bool Function(VisitsState) match) =>
          bloc.stream.firstWhere(match).timeout(const Duration(seconds: 2));
      bloc.add(const DemoModeChanged(DemoMode.offline));
      await waitFor((s) => s.mode == DemoMode.offline && s.connected == true);
      await repo.save('Example', Outcome.closed, '');
      bloc.add(const VisitsSyncRequested());
      await waitFor((s) => s.waiting == 1);
      expect(uploads, isEmpty);
      bloc.add(const DemoModeChanged(DemoMode.failNext));
      final failed = await waitFor((s) => s.failed == 1);
      expect(uploads, isEmpty);
      bloc.add(VisitsSyncRequested(retry: failed.failures));
      await waitFor((s) => s.waiting == 0);
      expect(uploads, [failed.failures.single.id]);
    },
  );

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
      final bloc = VisitsBloc(repo, remote);
      await repo.save('Counter', Outcome.closed, '');
      bloc.add(const VisitsSyncRequested());
      await Future<void>.delayed(Duration.zero);
      expect(uploads, isEmpty);
      check.complete(['none']);
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.connected, isFalse);
      expect(bloc.state.waiting, 1);
      expect(bloc.state.visits!.single.status, SyncStatus.pending);
      final synced = bloc.stream.firstWhere(
        (state) => state.visits?.single.status == SyncStatus.synced,
      );
      bloc.add(const VisitsResumed());
      await synced.timeout(const Duration(seconds: 2));
      expect(uploads, hasLength(1));
      expect(bloc.state.waiting, 0);
      expect(bloc.state.visits!.single.status, SyncStatus.synced);
      await bloc.close();
      expect(bloc.isClosed, isTrue);
      expect(eventsSeen, ['listen', 'cancel']);
      expect(checks, 2);
    },
  );
}
