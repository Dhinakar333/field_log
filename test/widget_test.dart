import 'dart:async';

import 'package:field_log/features/visits/bloc/visit_form/visit_form_bloc.dart';
import 'package:field_log/features/visits/data/repository.dart';
import 'package:field_log/features/visits/presentation/log_visit_screen.dart';
import 'package:field_log/features/visits/visit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'memory_store.dart';

class _DelayedInsertStore extends MemoryStore {
  final release = Completer<void>();
  @override
  Future<void> insert(Visit visit) async {
    await release.future;
    await super.insert(visit);
  }
}

void main() {
  testWidgets(
    'required fields still validate after scrolling on a short screen',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 250));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final store = MemoryStore();
      final repo = VisitRepository(
        store,
        (_) async => fail('Unexpected upload'),
      );
      addTearDown(repo.close);
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider(
            create: (_) => VisitFormBloc(repo, () => fail('Unexpected save')),
            child: const LogVisitScreen(),
          ),
        ),
      );
      await tester.fling(
        find.byType(Scrollable).first,
        const Offset(0, -800),
        1000,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save visit'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Enter a shop name'), findsOneWidget);
      expect(find.text('Select a visit outcome'), findsOneWidget);
      expect(store.rows, isEmpty);
    },
  );

  test('closing the change stream during insert cannot turn a commit into a failure', () async {
    final store = _DelayedInsertStore();
    final repo = VisitRepository(store, (_) async => fail('Unexpected upload'));
    final form = VisitFormBloc(repo, () {});
    final saving = form.stream.firstWhere(
      (s) => s == VisitFormState.saved || s == VisitFormState.failed,
    );
    form.add(const VisitSubmitted('Test', Outcome.order, ''));
    await form.stream.firstWhere((s) => s == VisitFormState.saving);
    await repo.close();
    store.release.complete();
    await saving;
    expect(store.rows.length, 1);
    expect(form.state, VisitFormState.saved);
    await form.close();
  });

  testWidgets('back preserves a draft and local success closes the form', (
    tester,
  ) async {
    final store = MemoryStore();
    final repo = VisitRepository(store, (_) async => fail('Unexpected upload'));
    addTearDown(repo.close);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<bool>(
                  builder: (_) => BlocProvider(
                    create: (_) => VisitFormBloc(repo, () {}),
                    child: const LogVisitScreen(),
                  ),
                ),
              ),
              child: const Text('Open form'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open form'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'New shop');
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('New shop'), findsOneWidget);
    await tester.tap(find.text('Order placed'));
    await tester.ensureVisible(find.text('Save visit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save visit'));
    await tester.pumpAndSettle();
    expect(find.text('Open form'), findsOneWidget);
    expect(store.rows.values.single.status, SyncStatus.pending);
  });
  testWidgets(
    'validates required fields and keeps edits after a failed write',
    (tester) async {
      final store = MemoryStore()..failWrites = true;
      final repo = VisitRepository(
        store,
        (_) async => fail('Unexpected upload'),
      );
      addTearDown(repo.close);
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider(
            create: (_) => VisitFormBloc(repo, () => fail('Unexpected save')),
            child: const LogVisitScreen(),
          ),
        ),
      );
      Future<void> submit() async {
        await tester.ensureVisible(find.text('Save visit'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save visit'));
        await tester.pumpAndSettle();
      }

      await submit();
      expect(find.text('Enter a shop name'), findsOneWidget);
      expect(find.text('Select a visit outcome'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, 'Station Road');
      await tester.tap(find.text('Order placed'));
      await tester.enterText(
        find.byType(TextFormField).last,
        'Deliver tomorrow',
      );
      await submit();
      expect(find.textContaining('Could not save'), findsOneWidget);
      expect(find.text('Station Road'), findsOneWidget);
      expect(find.text('Deliver tomorrow'), findsOneWidget);
      expect(store.rows, isEmpty);
    },
  );

  test('rapid taps produce one insert and one sync trigger', () async {
    final store = MemoryStore();
    final repo = VisitRepository(store, (_) async => fail('Unexpected upload'));
    var triggers = 0;
    final form = VisitFormBloc(repo, () => triggers++);
    final saved = expectLater(
      form.stream,
      emitsInOrder([VisitFormState.saving, VisitFormState.saved]),
    );
    for (var i = 0; i < 5; i++) {
      form.add(const VisitSubmitted(' Market ', Outcome.closed, ''));
    }
    await saved;
    expect(store.rows.values.single.shop, 'Market');
    expect(triggers, 1);
    expect(form.state, VisitFormState.saved);
    await form.close();
    await repo.close();
  });
}
