import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/visits/visits_bloc.dart';
import '../bloc/visit_form/visit_form_bloc.dart';
import '../data/repository.dart';
import '../visit.dart';
import 'log_visit_screen.dart';
import 'visit_card.dart';

class VisitsScreen extends StatefulWidget {
  const VisitsScreen({super.key});
  @override
  State<VisitsScreen> createState() => _VisitsScreenState();
}

class _VisitsScreenState extends State<VisitsScreen> {
  late final AppLifecycleListener lifecycle;
  final scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    lifecycle = AppLifecycleListener(
      onResume: () => context.read<VisitsBloc>().add(const VisitsResumed()),
    );
  }

  @override
  void dispose() {
    lifecycle.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> _log() async {
    final bloc = context.read<VisitsBloc>();
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => BlocProvider(
          create: (_) => VisitFormBloc(
            bloc.repo,
            () => bloc.add(const VisitsSyncRequested()),
          ),
          child: const LogVisitScreen(),
        ),
      ),
    );
    if (saved == true && mounted) {
      if (scroll.hasClients) scroll.jumpTo(0);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Visit saved on this device.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<VisitsBloc, VisitsState>(
    builder: (context, state) {
      final theme = Theme.of(context);
      final c = theme.colorScheme;
      final visits = state.visits;
      final bloc = context.read<VisitsBloc>();
      final connected = state.connected;
      return Scaffold(
        appBar: AppBar(
          titleSpacing: 20,
          title: Row(
            children: [
              Icon(Icons.fact_check_outlined, color: c.primary, size: 30),
              const SizedBox(width: 8),
              Text(
                'FieldLog',
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: c.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          actions: [
            Icon(switch (connected) {
              true => Icons.wifi,
              false => Icons.wifi_off,
              null => Icons.help_outline,
            }, size: 18),
            const SizedBox(width: 5),
            Text(switch (connected) {
              true => 'Online',
              false => 'Offline',
              null => 'Unknown',
            }),
            PopupMenuButton<DemoMode>(
              tooltip: 'Sync demo controls',
              initialValue: state.mode,
              onSelected: (mode) => bloc.add(DemoModeChanged(mode)),
              itemBuilder: (_) => [
                for (final mode in DemoMode.values)
                  CheckedPopupMenuItem(
                    value: mode,
                    checked: state.mode == mode,
                    child: Text(switch (mode) {
                      DemoMode.normal => 'Normal',
                      DemoMode.offline => 'Simulate offline',
                      DemoMode.failNext => 'Fail next sync',
                      DemoMode.unreachable => 'Server unreachable',
                      DemoMode.loseAck => 'Lose next acknowledgement',
                    }),
                  ),
              ],
            ),
          ],
        ),
        body: SafeArea(
          child: visits == null
              ? Center(
                  child: state.storageError
                      ? FilledButton(
                          onPressed: () =>
                              bloc.add(const VisitsSyncRequested()),
                          child: const Text('Unable to load visits. Retry'),
                        )
                      : const CircularProgressIndicator(),
                )
              : ListView(
                  controller: scroll,
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 110),
                  children: [
                    Text(
                      'Your fieldwork, always saved.',
                      style: TextStyle(color: c.onSurfaceVariant),
                    ),
                    const SizedBox(height: 26),
                    Text(
                      "Today's visits",
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      MaterialLocalizations.of(context)
                          .formatFullDate(state.date!),
                      style: TextStyle(color: c.onSurfaceVariant),
                    ),
                    const SizedBox(height: 18),
                    _Summary(visits),
                    const SizedBox(height: 12),
                    _Banner(state),
                    const SizedBox(height: 18),
                    if (visits.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 44),
                        child: Column(
                          children: [
                            CircleAvatar(
                              radius: 38,
                              backgroundColor: c.primaryContainer,
                              child: Icon(
                                Icons.storefront_outlined,
                                size: 38,
                                color: c.onPrimaryContainer,
                              ),
                            ),
                            const SizedBox(height: 18),
                            Text(
                              'No visits yet today',
                              style: theme.textTheme.titleLarge,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Tap Log visit after your first stop.',
                              style: TextStyle(color: c.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    for (final visit in visits)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: VisitCard(
                          visit,
                          retry: state.offline
                              ? null
                              : () => bloc.add(
                                  VisitsSyncRequested(retry: [visit]),
                                ),
                        ),
                      ),
                  ],
                ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _log,
          icon: const Icon(Icons.add),
          label: const Text('Log visit'),
        ),
      );
    },
  );
}

class _Summary extends StatelessWidget {
  const _Summary(this.visits);
  final List<Visit> visits;
  @override
  Widget build(BuildContext context) {
    final synced = visits.where((v) => v.status == SyncStatus.synced).length;
    final theme = Theme.of(context);
    Widget count(int n, String label) => Expanded(
      child: Column(
        children: [
          Text(
            '$n',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.primary,
            ),
          ),
          Text(label, style: theme.textTheme.labelMedium),
        ],
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(
          children: [
            count(visits.length, 'Total'),
            count(synced, 'Synced'),
            count(visits.length - synced, 'Unsynced'),
          ],
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner(this.state);
  final VisitsState state;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final count = state.waiting;
    final (icon, text) = switch (state) {
      VisitsState(storageError: true) => (
        Icons.warning_amber,
        'Storage unavailable. Check device storage.',
      ),
      VisitsState(mode: DemoMode.offline) => (
        Icons.cloud_off,
        'Simulated offline · Sync paused',
      ),
      VisitsState(connected: false) => (
        Icons.cloud_off,
        'Offline · You can still log visits.',
      ),
      VisitsState(mode: DemoMode.unreachable) => (
        Icons.cloud_off,
        state.failed > 0
            ? 'Demo · Server unreachable. Saved locally.'
            : 'Demo · Server unreachable',
      ),
      VisitsState(mode: DemoMode.loseAck) => (
        Icons.science_outlined,
        'Demo · Next upload will lose its acknowledgement',
      ),
      VisitsState(mode: DemoMode.failNext) => (
        Icons.science_outlined,
        'Demo · Next sync will fail',
      ),
      VisitsState(failed: > 0) => (
        Icons.error_outline,
        'Sync failed. Visits are safe on this device.',
      ),
      VisitsState(waiting: > 0) => (
        Icons.sync,
        '$count ${count == 1 ? "visit" : "visits"} waiting to sync',
      ),
      _ => (
        Icons.cloud_done_outlined,
        state.visits!.isEmpty
            ? 'Ready to log visits offline or online.'
            : 'All visits synced.',
      ),
    };
    final error = state.storageError || (!state.offline && state.failed > 0);
    final color = error ? c.onErrorContainer : c.onPrimaryContainer;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: error ? c.errorContainer : c.primaryContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 21),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: color),
            ),
          ),
          if (state.storageError || (!state.offline && count > 0))
            TextButton(
              onPressed: () => context.read<VisitsBloc>().add(
                VisitsSyncRequested(retry: state.failures),
              ),
              child: Text(
                state.storageError
                    ? 'Retry'
                    : state.failed > 0
                    ? 'Retry all'
                    : 'Sync now',
                style: TextStyle(color: color),
              ),
            ),
        ],
      ),
    );
  }
}
