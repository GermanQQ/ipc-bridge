import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum IpcLogKind { outgoing, incoming, state, error }

@immutable
class IpcLogEntry {
  IpcLogEntry(this.kind, this.text) : time = DateTime.now();

  final IpcLogKind kind;
  final String text;
  final DateTime time;

  String get clock {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
  }
}

/// Журнал викликів для екрана демо. Нові записи зверху.
class IpcLog extends ValueNotifier<List<IpcLogEntry>> {
  IpcLog({this.capacity = 200}) : super(const []);

  final int capacity;

  void add(IpcLogKind kind, String text) => value = [IpcLogEntry(kind, text), ...value].take(capacity).toList();

  /// Виконує [action] і пише результат або помилку. При помилці повертає null.
  Future<T?> call<T>(String label, Future<T> Function() action) async {
    try {
      final result = await action();
      add(IpcLogKind.outgoing, result == null ? label : '$label → $result');
      return result;
    } on PlatformException catch (e) {
      add(IpcLogKind.error, '$label: ${e.code} ${e.message ?? ''} ${e.details ?? ''}'.trim());
    } on MissingPluginException {
      add(IpcLogKind.error, '$label: недоступно на цій платформі');
    }
    return null;
  }
}
