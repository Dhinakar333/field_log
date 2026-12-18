enum Outcome {
  order('Order placed'),
  followUp('Follow-up needed'),
  declined('Not interested'),
  closed('Shop closed');

  const Outcome(this.label);
  final String label;
}

enum SyncStatus { pending, syncing, synced, failed }

class Visit {
  const Visit({
    required this.id,
    required this.shop,
    required this.outcome,
    required this.note,
    required this.created,
    this.status = SyncStatus.pending,
    this.attempts = 0,
    this.error,
    this.retryAt,
    this.syncedAt,
  });

  final String id, shop, note;
  final Outcome outcome;
  final DateTime created;
  final SyncStatus status;
  final int attempts;
  final String? error;
  final DateTime? retryAt, syncedAt;

  Visit transition(
    SyncStatus status, {
    String? error,
    DateTime? retryAt,
    DateTime? syncedAt,
  }) => Visit(
    id: id,
    shop: shop,
    outcome: outcome,
    note: note,
    created: created,
    status: status,
    attempts: attempts + (status == SyncStatus.failed ? 1 : 0),
    error: error,
    retryAt: retryAt,
    syncedAt: syncedAt,
  );
}

(DateTime, DateTime) dayBounds(DateTime now) {
  final local = now.toLocal();
  return (
    DateTime(local.year, local.month, local.day),
    DateTime(local.year, local.month, local.day + 1),
  );
}
