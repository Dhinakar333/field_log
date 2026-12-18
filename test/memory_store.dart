import 'package:field_log/features/visits/data/visit_store.dart';
import 'package:field_log/features/visits/visit.dart';

class MemoryStore implements VisitStore {
  final rows = <String, Visit>{};
  bool failWrites = false;
  @override
  Future<void> insert(Visit visit) async {
    if (failWrites) throw StateError('Disk full');
    rows[visit.id] = visit;
  }

  @override
  Future<void> update(Visit visit) => insert(visit);
  @override
  Future<List<Visit>> today(DateTime now) async {
    final (start, end) = dayBounds(now);
    return rows.values
        .where((v) => !v.created.isBefore(start) && v.created.isBefore(end))
        .toList();
  }

  @override
  Future<List<Visit>> outstanding() async =>
      rows.values.where((v) => v.status != SyncStatus.synced).toList();
  @override
  Future<void> recover() async {
    for (final v in rows.values.toList()) {
      if (v.status == SyncStatus.syncing) {
        await update(v.transition(SyncStatus.pending));
      }
    }
  }
}
