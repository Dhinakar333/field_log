import 'dart:async';

import 'package:uuid/uuid.dart';

import '../visit.dart';
import 'visit_store.dart';

enum DemoMode { normal, offline, failNext }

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
    if (!available) throw Exception('Service unreachable');
    if (mode == DemoMode.failNext) {
      mode = DemoMode.normal;
      throw Exception('Temporary service failure');
    }
    await acceptOnce(visit.id);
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
    _changes.add(null);
  }

  Future<void> mark(Visit visit) async {
    await store.update(visit);
    _changes.add(null);
  }

  Future<void> recover() async {
    await store.recover();
    _changes.add(null);
  }

  Future<List<Visit>> today() => store.today(now());
  Future<List<Visit>> queue() => store.outstanding();
}
