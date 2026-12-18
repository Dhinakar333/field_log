part of 'visits_bloc.dart';

sealed class VisitsEvent {
  const VisitsEvent();
}

final class VisitsResumed extends VisitsEvent {
  const VisitsResumed();
}

final class VisitsSyncRequested extends VisitsEvent {
  const VisitsSyncRequested({this.retry = const []});
  final List<Visit> retry;
}

final class DemoModeChanged extends VisitsEvent {
  const DemoModeChanged(this.mode);
  final DemoMode mode;
}

final class _NetworkChanged extends VisitsEvent {
  const _NetworkChanged(this.result);
  final List<ConnectivityResult>? result;
}

final class _VisitsChanged extends VisitsEvent {
  const _VisitsChanged();
}

final class _StorageFailed extends VisitsEvent {
  const _StorageFailed();
}
