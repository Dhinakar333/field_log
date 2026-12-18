part of 'visit_form_bloc.dart';

sealed class VisitFormEvent {
  const VisitFormEvent();
}

final class VisitSubmitted extends VisitFormEvent {
  const VisitSubmitted(this.shop, this.outcome, this.note);

  final String shop;
  final Outcome outcome;
  final String note;
}
