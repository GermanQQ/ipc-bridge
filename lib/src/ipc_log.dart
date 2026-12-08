import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Що за запис у журналі. Кожен застосунок малює типи по-своєму.
enum IpcLogKind {
  /// Ми викликали native / інший застосунок, і виклик вдався.
  outgoing,

  /// Подія прийшла ззовні: push, запит від іншого застосунку, deep link.
  incoming,

  /// Зміна стану сесії.
  state,

  /// Помилка виклику.
  error,
}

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

/// Журнал IPC: нові записи зверху, не більше [capacity].
class IpcLog extends ValueNotifier<List<IpcLogEntry>> {
  IpcLog({this.capacity = 200}) : super(const []);

  final int capacity;

  void add(IpcLogKind kind, String text) => value = [IpcLogEntry(kind, text), ...value].take(capacity).toList();

  /// Виконує виклик у native і пише в журнал результат або помилку.
  /// Повертає null, якщо виклик не вдався, тож UI не треба обгортати кожну дію в try/catch.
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
