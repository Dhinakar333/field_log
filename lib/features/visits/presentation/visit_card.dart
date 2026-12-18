import 'package:flutter/material.dart';

import '../visit.dart';

class VisitCard extends StatelessWidget {
  const VisitCard(this.visit, {super.key, required this.retry});
  final Visit visit;
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final (icon, label, color) = switch (visit.status) {
      SyncStatus.synced => (Icons.cloud_done_outlined, 'Synced', c.primary),
      SyncStatus.syncing => (Icons.sync, 'Syncing', c.tertiary),
      SyncStatus.pending => (Icons.schedule, 'Pending', c.onSurfaceVariant),
      SyncStatus.failed => (Icons.error_outline, 'Failed', c.error),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    visit.shop,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  TimeOfDay.fromDateTime(visit.created.toLocal())
                      .format(context),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: c.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(visit.outcome.label, style: theme.textTheme.labelLarge),
            if (visit.note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  visit.note,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.onSurfaceVariant),
                ),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.labelLarge?.copyWith(color: color),
                  ),
                ),
                if (visit.status == SyncStatus.failed)
                  TextButton.icon(
                    onPressed: retry,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
