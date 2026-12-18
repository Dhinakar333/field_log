part of 'visits_bloc.dart';

class VisitsState {
  const VisitsState({
    this.visits,
    this.date,
    this.connected,
    this.mode = DemoMode.normal,
    this.waiting = 0,
    this.failures = const [],
    this.storageError = false,
  });
  final List<Visit>? visits;
  final DateTime? date;
  final bool? connected;
  final DemoMode mode;
  final int waiting;
  final List<Visit> failures;
  int get failed => failures.length;
  final bool storageError;
  bool get offline => connected == false || mode == DemoMode.offline;
}
