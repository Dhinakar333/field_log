import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/visit_form/visit_form_bloc.dart';
import '../visit.dart';

class LogVisitScreen extends StatefulWidget {
  const LogVisitScreen({super.key});
  @override
  State<LogVisitScreen> createState() => _LogVisitScreenState();
}

class _LogVisitScreenState extends State<LogVisitScreen> {
  final form = GlobalKey<FormState>();
  final shop = TextEditingController(), note = TextEditingController();
  Outcome? outcome;
  bool dirty = false;

  void _checkEdits() {
    final changed =
        shop.text.isNotEmpty || note.text.isNotEmpty || outcome != null;
    if (changed != dirty) setState(() => dirty = changed);
  }

  Future<void> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Discard this visit?'),
        content: const Text('Your changes haven’t been saved.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (mounted && discard == true) Navigator.pop(context);
  }

  @override
  void dispose() {
    shop.dispose();
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocConsumer<VisitFormBloc, VisitFormState>(
    listener: (context, state) {
      if (state == VisitFormState.saved) Navigator.pop(context, true);
    },
    builder: (context, state) {
      final busy = state == VisitFormState.saving;
      final theme = Theme.of(context);
      return PopScope(
        canPop: !busy && !dirty,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop && !busy && dirty) _confirmDiscard();
        },
        child: Scaffold(
          appBar: AppBar(title: const Text('Log a visit')),
          body: SafeArea(
            child: Form(
              key: form,
              onChanged: _checkEdits,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: shop,
                      enabled: !busy,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.done,
                      decoration: const InputDecoration(
                        labelText: 'Shop name *',
                        prefixIcon: Icon(Icons.storefront_outlined),
                      ),
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Enter a shop name'
                          : null,
                    ),
                    const SizedBox(height: 24),
                    Text('Visit outcome *', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 8),
                    FormField<Outcome>(
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      validator: (value) =>
                          value == null ? 'Select a visit outcome' : null,
                      builder: (field) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Card(
                            clipBehavior: Clip.antiAlias,
                            child: RadioGroup<Outcome>(
                              groupValue: field.value,
                              onChanged: (value) {
                                outcome = value;
                                field.didChange(value);
                              },
                              child: Column(
                                children: [
                                  for (final item in Outcome.values)
                                    RadioListTile<Outcome>(
                                      value: item,
                                      enabled: !busy,
                                      title: Text(item.label),
                                      selected: field.value == item,
                                      selectedTileColor: theme
                                          .colorScheme
                                          .primaryContainer
                                          .withValues(alpha: 0.35),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          if (field.hasError)
                            Padding(
                              padding: const EdgeInsets.all(8),
                              child: Text(
                                field.errorText!,
                                style: TextStyle(
                                  color: theme.colorScheme.error,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    TextFormField(
                      controller: note,
                      enabled: !busy,
                      minLines: 3,
                      maxLines: 6,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        alignLabelWithHint: true,
                        labelText: 'Note (optional)',
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (state == VisitFormState.failed)
                      Text(
                        'Could not save on this device. Please try again.',
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(56),
                      ),
                      onPressed: busy
                          ? null
                          : () {
                              FocusScope.of(context).unfocus();
                              final invalid = form.currentState!
                                  .validateGranularly();
                              if (invalid.isNotEmpty) {
                                Scrollable.ensureVisible(invalid.first.context);
                              } else {
                                context.read<VisitFormBloc>().add(
                                  VisitSubmitted(
                                    shop.text,
                                    outcome!,
                                    note.text,
                                  ),
                                );
                              }
                            },
                      icon: busy
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check),
                      label: Text(busy ? 'Saving…' : 'Save visit'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
