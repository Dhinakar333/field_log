import 'dart:async';

import 'package:uuid/uuid.dart';

import '../visit.dart';
import 'visit_store.dart';

enum DemoMode { normal, offline, failNext }

abstract interface class Remote {
  Future<void> send(Visit visit);
}

class FakeRemote implements Remote {
  FakeRemote({this.latency = const Duration(milliseconds: 1200)});
  final Duration latency;
  DemoMode mode = DemoMode.normal;
  bool? connected;
  bool get available => connected != false && mode != DemoMode.offline;
  final _accepted = <String>{};
  int get acceptedCount => _accepted.length;

  @override
  Future<void> send(Visit visit) async {
    await Future<void>.delayed(latency);
    if (!available) throw Exception('Service unreachable');
    if (_accepted.contains(visit.id)) return;
    if (mode == DemoMode.failNext) {
      mode = DemoMode.normal;
      throw Exception('Temporary service failure');
    }
    _accepted.add(visit.id);
  }
}

class VisitRepository {
  VisitRepository(this.store, this.remote, {DateTime Function()? clock})
    : now = clock ?? DateTime.now;
  final VisitStore store;
  final Remote remote;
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
  Future<void> upload(Visit visit) => remote.send(visit);
}
