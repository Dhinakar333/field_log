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
  bool _again = false, _disposed = false, _needsRecovery = true;
  final _manual = <String, int>{};

  Future<void> request({Iterable<Visit> retry = const []}) {
    if (_disposed) return Future.value();
    // Only bypass the deadline for the failure visible when Retry was tapped.
    for (final visit in retry) {
      if (visit.status == SyncStatus.failed) _manual[visit.id] = visit.attempts;
    }
    _again = true;
    // Install the shared future before even an offline pass can finish.
    return _running ??= Future.microtask(_drain);
  }

  Future<void> _drain() async {
    try {
      while (_again && !_disposed) {
        _again = false;
        _timer?.cancel();
        if (_needsRecovery) {
          await repo.recover();
          _needsRecovery = false;
        }
        final manual = Map.of(_manual);
        _manual.clear();
        if (!available()) continue;
        for (final visit in await repo.queue()) {
          if (_disposed || !available()) break;
          if (manual[visit.id] != visit.attempts &&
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
