import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/repository.dart';
import '../sync_service.dart';
import '../visit.dart';

class VisitsState {
  const VisitsState({
    this.visits,
    this.connected,
    this.mode = DemoMode.normal,
    this.waiting = 0,
    this.failed = 0,
    this.storageError = false,
  });
  final List<Visit>? visits;
  final bool? connected;
  final DemoMode mode;
  final int waiting, failed;
  final bool storageError;
  bool get offline => connected == false || mode == DemoMode.offline;
}

class VisitsCubit extends Cubit<VisitsState> {
  VisitsCubit(this.repo, this.remote) : super(const VisitsState()) {
    sync = SyncService(
      repo,
      available: () => remote.available,
      onStorageError: _error,
    );
    _changes = repo.changes.listen((_) => refresh());
    _network = Connectivity().onConnectivityChanged.listen(
      _setNetwork,
      onError: (_) => _unknown(),
    );
    resume();
  }
  final VisitRepository repo;
  final FakeRemote remote;
  late final SyncService sync;
  late final StreamSubscription<void> _changes;
  late final StreamSubscription<List<ConnectivityResult>> _network;
  Timer? _midnight;
  int _revision = 0, _networkRevision = 0;
  bool _closing = false;

  Future<void> resume() async {
    _midnight?.cancel();
    final now = repo.now();
    _midnight = Timer(dayBounds(now).$2.difference(now), resume);
    unawaited(refresh());
    final revision = ++_networkRevision;
    try {
      final result = await Connectivity().checkConnectivity().timeout(
        const Duration(seconds: 3),
      );
      if (revision == _networkRevision) _setNetwork(result);
    } catch (_) {
      if (revision == _networkRevision) _unknown();
    }
  }

  void _unknown() => _setNetwork(null);
  void _setNetwork(List<ConnectivityResult>? result) {
    if (_closing) return;
    _networkRevision++;
    remote.connected = result?.any((c) => c != ConnectivityResult.none);
    trigger();
  }

  void demo(DemoMode mode) {
    remote.mode = mode;
    trigger();
  }

  void trigger({String? id, bool all = false}) {
    unawaited(refresh());
    unawaited(sync.request(forceAll: all, id: id));
  }

  void _error() {
    if (!_closing) {
      emit(
        VisitsState(
          visits: state.visits,
          connected: remote.connected,
          mode: remote.mode,
          storageError: true,
          waiting: state.waiting,
          failed: state.failed,
        ),
      );
    }
  }

  Future<void> refresh() async {
    final token = ++_revision;
    try {
      final visits = await repo.today();
      final queue = await repo.queue();
      if (!_closing && token == _revision) {
        emit(
          VisitsState(
            visits: visits,
            connected: remote.connected,
            mode: remote.mode,
            waiting: queue.length,
            failed: queue.where((v) => v.status == SyncStatus.failed).length,
          ),
        );
      }
    } catch (_) {
      if (token == _revision) _error();
    }
  }

  @override
  Future<void> close() async {
    _closing = true;
    _midnight?.cancel();
    await _network.cancel();
    await _changes.cancel();
    await sync.dispose();
    await repo.close();
    return super.close();
  }
}
