import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/repository.dart';
import '../../visit.dart';

part 'visit_form_event.dart';
part 'visit_form_state.dart';

class VisitFormBloc extends Bloc<VisitFormEvent, VisitFormState> {
  VisitFormBloc(this.repo, this.onSaved) : super(VisitFormState.idle) {
    on<VisitSubmitted>(_submit);
  }

  final VisitRepository repo;
  final void Function() onSaved;

  Future<void> _submit(
    VisitSubmitted event,
    Emitter<VisitFormState> emit,
  ) async {
    final shop = event.shop.trim();
    if (state == VisitFormState.saving ||
        state == VisitFormState.saved ||
        shop.isEmpty) {
      return;
    }
    emit(VisitFormState.saving);
    try {
      await repo.save(shop, event.outcome, event.note.trim());
    } catch (_) {
      if (!emit.isDone) emit(VisitFormState.failed);
      return;
    }
    if (emit.isDone) return;
    onSaved();
    emit(VisitFormState.saved);
  }
}
