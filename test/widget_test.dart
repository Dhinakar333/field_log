import 'package:field_log/features/visits/cubit/visit_form_cubit.dart';
import 'package:field_log/features/visits/data/repository.dart';
import 'package:field_log/features/visits/presentation/log_visit_screen.dart';
import 'package:field_log/features/visits/visit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'memory_store.dart';

void main() {
  testWidgets(
    'validates required fields and keeps edits after a failed write',
    (tester) async {
      final store = MemoryStore()..failWrites = true;
      final repo = VisitRepository(store, FakeRemote());
      addTearDown(repo.close);
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider(
            create: (_) => VisitFormCubit(repo, () => fail('Unexpected save')),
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
    final repo = VisitRepository(store, FakeRemote());
    var triggers = 0;
    final form = VisitFormCubit(repo, () => triggers++);
    await Future.wait(
      List.generate(5, (_) => form.submit(' Market ', Outcome.closed, '')),
    );
    expect(store.rows.values.single.shop, 'Market');
    expect(triggers, 1);
    expect(form.state, SaveState.saved);
    await form.close();
    await repo.close();
  });
}
