import 'dart:async';
import 'dart:math';

import 'data/repository.dart';
import 'visit.dart';

class SyncService {
  SyncService(
    this.repo, {
    required this.available,
    required this.onStorageError,
    this.timeout = const Duration(seconds: 10),
  });
  final VisitRepository repo;
  final bool Function() available;
  final void Function() onStorageError;
  final Duration timeout;
  Timer? _timer;
  Future<void>? _running;
  bool _again = false, _disposed = false, _all = false, _needsRecovery = true;
  final _manual = <String>{};

  Future<void> request({bool forceAll = false, String? id}) {
    if (_disposed) return Future.value();
    _all |= forceAll;
    if (id != null) _manual.add(id);
    _again = true;
    if (_running != null) return _running!;
    final completer = Completer<void>();
    _running = completer.future;
    unawaited(_drain(completer));
    return completer.future;
  }

  Future<void> _drain(Completer<void> completer) async {
    try {
      while (_again && !_disposed) {
        _again = false;
        _timer?.cancel();
        if (_needsRecovery) {
          await repo.recover();
          _needsRecovery = false;
        }
        final all = _all;
        final manual = Set.of(_manual);
        _all = false;
        _manual.clear();
        if (!available()) continue;
        for (final visit in await repo.queue()) {
          if (_disposed || !available()) break;
          if (!all &&
              !manual.contains(visit.id) &&
              (visit.retryAt?.isAfter(repo.now()) ?? false)) {
            continue;
          }
          await _send(visit);
        }
        if (!_disposed && available() && !_again) {
          final queue = await repo.queue();
          if (queue.isNotEmpty && !_disposed) {
            final next = queue
                .map((v) => v.retryAt ?? repo.now())
                .reduce((a, b) => a.isBefore(b) ? a : b);
            _timer = Timer(next.difference(repo.now()), request);
          }
        }
      }
    } catch (_) {
      // A local write may have failed after the server accepted the ID.
      _needsRecovery = true;
      if (!_disposed) {
        onStorageError();
        _timer = Timer(const Duration(seconds: 5), request);
      }
    } finally {
      _running = null;
      completer.complete();
    }
  }

  Future<void> _send(Visit visit) async {
    await repo.mark(visit.transition(SyncStatus.syncing));
    try {
      await repo.upload(visit).timeout(timeout);
    } catch (error) {
      final seconds = min(60, 2 << min(visit.attempts, 5));
      await repo.mark(
        visit.transition(
          SyncStatus.failed,
          error: error.toString(),
          retryAt: repo.now().toUtc().add(Duration(seconds: seconds)),
        ),
      );
      return;
    }
    await repo.mark(
      visit.transition(SyncStatus.synced, syncedAt: repo.now().toUtc()),
    );
  }

  Future<void> dispose() async {
    _disposed = true;
    _timer?.cancel();
    await _running;
  }
}
