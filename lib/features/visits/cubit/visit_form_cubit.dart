import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/repository.dart';
import '../visit.dart';

enum SaveState { idle, saving, saved, failed }

class VisitFormCubit extends Cubit<SaveState> {
  VisitFormCubit(this.repo, this.onSaved) : super(SaveState.idle);
  final VisitRepository repo;
  final void Function() onSaved;

  Future<void> submit(String shop, Outcome outcome, String note) async {
    if (state == SaveState.saving ||
        state == SaveState.saved ||
        shop.trim().isEmpty) {
      return;
    }
    emit(SaveState.saving);
    try {
      await repo.save(shop.trim(), outcome, note.trim());
    } catch (_) {
      if (!isClosed) emit(SaveState.failed);
      return;
    }
    if (isClosed) return;
    onSaved();
    if (!isClosed) emit(SaveState.saved);
  }
}
