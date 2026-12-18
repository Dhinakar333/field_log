import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/repository.dart';
import '../../sync_service.dart';
import '../../visit.dart';

part 'visits_event.dart';
part 'visits_state.dart';

class VisitsBloc extends Bloc<VisitsEvent, VisitsState> {
  VisitsBloc(this.repo, this.remote) : super(const VisitsState()) {
    on<VisitsResumed>(_resume);
    on<_NetworkChanged>((event, emit) => _setNetwork(event.result));
    on<DemoModeChanged>((event, emit) {
      remote.mode = event.mode;
      _dispatch(const VisitsSyncRequested());
    });
    on<VisitsSyncRequested>((event, emit) {
      if (_closing) return;
      _dispatch(const _VisitsChanged());
      unawaited(sync.request(retry: event.retry));
    });
    on<_VisitsChanged>(_refresh);
    on<_StorageFailed>((event, emit) => _error(emit));
    sync = SyncService(
      repo,
      available: () => !_checkingNetwork && remote.available,
      onStorageError: () => _dispatch(const _StorageFailed()),
    );
    _changes = repo.changes.listen((_) => _dispatch(const _VisitsChanged()));
    _network = Connectivity().onConnectivityChanged.listen(
      (result) => _dispatch(_NetworkChanged(result)),
      onError: (_) => _dispatch(const _NetworkChanged(null)),
    );
    add(const VisitsResumed());
  }

  void _dispatch(VisitsEvent event) {
    if (!_closing && !isClosed) add(event);
  }

  final VisitRepository repo;
  final FakeRemote remote;
  late final SyncService sync;
  late final StreamSubscription<void> _changes;
  late final StreamSubscription<List<ConnectivityResult>> _network;
  Timer? _midnight;
  int _revision = 0, _networkRevision = 0;
  bool _closing = false, _checkingNetwork = true;

  Future<void> _resume(VisitsResumed event, Emitter<VisitsState> emit) async {
    if (_closing) return;
    _checkingNetwork = true;
    _midnight?.cancel();
    final now = repo.now();
    _midnight = Timer(
      dayBounds(now).$2.difference(now),
      () => _dispatch(const VisitsResumed()),
    );
    _dispatch(const _VisitsChanged());
    final revision = ++_networkRevision;
    try {
      final result = await Connectivity().checkConnectivity().timeout(
        const Duration(seconds: 3),
      );
      if (revision == _networkRevision) _setNetwork(result);
    } catch (_) {
      if (revision == _networkRevision) _setNetwork(null);
    }
  }

  void _setNetwork(List<ConnectivityResult>? result) {
    if (_closing) return;
    _networkRevision++;
    _checkingNetwork = false;
    remote.connected = result?.any((c) => c != ConnectivityResult.none);
    _dispatch(const VisitsSyncRequested());
  }

  void _error(Emitter<VisitsState> emit) {
    if (!_closing) {
      _revision++;
      emit(
        VisitsState(
          visits: state.visits,
          date: state.date,
          connected: remote.connected,
          mode: remote.mode,
          storageError: true,
          waiting: state.waiting,
          failures: state.failures,
        ),
      );
    }
  }

  Future<void> _refresh(_VisitsChanged event, Emitter<VisitsState> emit) async {
    if (_closing) return;
    final token = ++_revision;
    try {
      final snapshot = await repo.snapshot();
      final queue = snapshot.queue;
      if (!_closing && token == _revision) {
        emit(
          VisitsState(
            visits: snapshot.today,
            date: snapshot.date,
            connected: remote.connected,
            mode: remote.mode,
            waiting: queue.length,
            failures: queue
                .where((v) => v.status == SyncStatus.failed)
                .toList(),
          ),
        );
      }
    } catch (_) {
      if (token == _revision) _error(emit);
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
