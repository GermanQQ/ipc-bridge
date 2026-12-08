/// Спільні віджети для Alpha і Beta: картка демо і журнал подій.
library;

import 'package:flutter/material.dart';

class EventLogController extends ValueNotifier<List<String>> {
  EventLogController() : super(const []);

  void add(String line) {
    final t = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final ts = '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
    value = ['$ts  $line', ...value].take(200).toList();
  }
}

class EventLogView extends StatelessWidget {
  const EventLogView({super.key, required this.controller});

  final EventLogController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.surfaceContainerHighest,
      child: ValueListenableBuilder<List<String>>(
        valueListenable: controller,
        builder: (context, lines, _) => lines.isEmpty
            ? const Center(child: Text('Журнал IPC порожній'))
            : ListView.builder(
                padding: const EdgeInsets.all(8),
                itemCount: lines.length,
                itemBuilder: (_, i) => Text(
                  lines[i],
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
      ),
    );
  }
}

class DemoCard extends StatelessWidget {
  const DemoCard({
    super.key,
    required this.title,
    required this.description,
    this.actions = const [],
  });

  final String title;
  final String description;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: text.titleMedium),
            const SizedBox(height: 6),
            Text(description, style: text.bodySmall),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: actions),
            ],
          ],
        ),
      ),
    );
  }
}
