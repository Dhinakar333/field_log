import 'dart:async';

import 'package:uuid/uuid.dart';

import '../visit.dart';
import 'visit_store.dart';

enum DemoMode { normal, offline, failNext, unreachable, loseAck }

class FakeRemote {
  final Future<void> Function(String) acceptOnce;
  FakeRemote(
    this.acceptOnce, {
    this.latency = const Duration(milliseconds: 1200),
  });
  final Duration latency;
  DemoMode mode = DemoMode.normal;
  bool? connected;
  bool get available => connected != false && mode != DemoMode.offline;

  Future<void> send(Visit visit) async {
    await Future<void>.delayed(latency);
    if (!available || mode == DemoMode.unreachable) {
      throw Exception('Service unreachable');
    }
    if (mode == DemoMode.failNext) {
      mode = DemoMode.normal;
      throw Exception('Temporary service failure');
    }
    final loseAck = mode == DemoMode.loseAck;
    await acceptOnce(visit.id);
    if (loseAck) {
      // Leave a visible window to force-stop between the two commits.
      await Future<void>.delayed(const Duration(seconds: 6));
      if (mode == DemoMode.loseAck) mode = DemoMode.normal;
      throw TimeoutException('Acknowledgement lost');
    }
  }
}

class VisitRepository {
  VisitRepository(this.store, this.upload, {DateTime Function()? clock})
    : now = clock ?? DateTime.now;
  final VisitStore store;
  final Future<void> Function(Visit) upload;
  final DateTime Function() now;
  final _changes = StreamController<void>.broadcast();
  Stream<void> get changes => _changes.stream;
  Future<void> close() => _changes.close();

  void _notify() {
    // A committed write remains successful if the screen was disposed mid-write.
    if (!_changes.isClosed) _changes.add(null);
  }

  Future<void> save(String shop, Outcome outcome, String note) async {
    await store.insert(
      Visit(
        id: const Uuid().v4(),
        shop: shop,
        outcome: outcome,
        note: note,
        created: now().toUtc(),
      ),
    );
    _notify();
  }

  Future<void> mark(Visit visit) async {
    await store.update(visit);
    _notify();
  }

  Future<void> recover() async {
    await store.recover();
    _notify();
  }

  Future<({DateTime date, List<Visit> today, List<Visit> queue})>
  snapshot() async {
    final date = now().toLocal();
    final (start, end) = dayBounds(date);
    final rows = await store.screenRows(date);
    return (
      date: date,
      today: rows
          .where((v) => !v.created.isBefore(start) && v.created.isBefore(end))
          .toList(),
      queue: rows.where((v) => v.status != SyncStatus.synced).toList(),
    );
  }

  Future<List<Visit>> queue() => store.outstanding();
}
