import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'core/theme.dart';
import 'features/visits/bloc/visits/visits_bloc.dart';
import 'features/visits/data/repository.dart';
import 'features/visits/data/visit_store.dart';
import 'features/visits/presentation/visits_screen.dart';

void main() => runApp(const FieldLog());

class FieldLog extends StatefulWidget {
  const FieldLog({super.key});
  @override
  State<FieldLog> createState() => _FieldLogState();
}

class _FieldLogState extends State<FieldLog> {
  late Future<SqliteVisitStore> store = SqliteVisitStore.open();
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'FieldLog',
    debugShowCheckedModeBanner: false,
    theme: fieldTheme(Brightness.light),
    darkTheme: fieldTheme(Brightness.dark),
    home: FutureBuilder<SqliteVisitStore>(
      future: store,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Could not open visit storage.'),
                  FilledButton(
                    onPressed: () =>
                        setState(() => store = SqliteVisitStore.open()),
                    child: const Text('Try again'),
                  ),
                ],
              ),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return BlocProvider(
          create: (_) {
            final remote = FakeRemote(snapshot.requireData.acceptOnce);
            return VisitsBloc(
              VisitRepository(snapshot.requireData, remote.send),
              remote,
            );
          },
          child: const VisitsScreen(),
        );
      },
    ),
  );
}
