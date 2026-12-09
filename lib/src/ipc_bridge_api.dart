import 'dart:async';

import 'package:flutter/services.dart';

import 'ipc_event.dart';

typedef WhoIsLoggedIn = ({String? account, int authPid});
typedef AuthToken = ({String? token, int authPid});

/// Dart API плагіна. Виклики йдуть у Kotlin/Swift через MethodChannel `ipc_bridge/methods`,
/// події з native приходять через EventChannel `ipc_bridge/events`.
///
/// Помилки: [PlatformException] з кодом (`SECURITY`, `NOT_CONNECTED`, `UNSUPPORTED`, …).
/// Метод, якого немає на платформі: [MissingPluginException].
class IpcBridge {
  IpcBridge._();

  static final IpcBridge instance = IpcBridge._();

  static const _methods = MethodChannel('ipc_bridge/methods');
  static const _events = EventChannel('ipc_bridge/events');

  late final Stream<IpcEvent> events = _events.receiveBroadcastStream().map((raw) {
    final map = Map<String, dynamic>.from(raw as Map);
    return IpcEvent(map.remove('type') as String? ?? 'unknown', map);
  });

  Future<int> pid() async => await _methods.invokeMethod<int>('pid') ?? -1;

  // ── Обидві платформи: відкрити інший застосунок ──

  Future<bool> openUrl(String url) => _bool('openUrl', {'url': url});

  /// Потребує `<queries>` (Android) або `LSApplicationQueriesSchemes` (iOS).
  Future<bool> canOpenUrl(String url) => _bool('canOpenUrl', {'url': url});

  /// Лише Android. На iOS: `UNSUPPORTED`.
  Future<bool> launchApp(String packageOrBundleId) => _bool('launchApp', {'package': packageOrBundleId});

  // ── Android, сервер (Auth): сесія ──

  /// Повертає кількість AIDL-клієнтів, яким надіслано push `login:<account>`.
  Future<int> sessionSet(String account, String token) async =>
      await _methods.invokeMethod<int>('sessionSet', {'account': account, 'token': token}) ?? 0;

  /// Повертає кількість AIDL-клієнтів, яким надіслано push `logout`.
  Future<int> sessionClear() async => await _methods.invokeMethod<int>('sessionClear') ?? 0;

  Future<({String? account, String? token})> sessionGet() async {
    final m = await _map('sessionGet');
    return (account: m['account'] as String?, token: m['token'] as String?);
  }

  // ── Android, клієнт (Shop) ──

  Future<void> sendLogoutBroadcast(String targetPackage) =>
      _methods.invokeMethod('sendLogoutBroadcast', {'package': targetPackage});

  /// Підключення підтверджує подія [IpcEventType.messengerConnected].
  Future<bool> messengerConnect(String targetPackage) => _bool('messengerConnect', {'package': targetPackage});

  Future<void> messengerDisconnect() => _methods.invokeMethod('messengerDisconnect');

  /// Таймаут 5 с.
  Future<WhoIsLoggedIn> messengerWhoIsLoggedIn() async {
    final m = await _map('messengerWhoIsLoggedIn');
    return (account: m['account'] as String?, authPid: m['authPid'] as int? ?? -1);
  }

  /// Підключення підтверджує подія [IpcEventType.aidlConnected]; далі приходять [IpcEventType.aidlPush].
  Future<bool> aidlConnect(String targetPackage) => _bool('aidlConnect', {'package': targetPackage});

  Future<void> aidlDisconnect() => _methods.invokeMethod('aidlDisconnect');

  Future<AuthToken> aidlGetToken() async {
    final m = await _map('aidlGetToken');
    return (token: m['token'] as String?, authPid: m['authPid'] as int? ?? -1);
  }

  // ── iOS: спільні сховища і сигнал ──

  Future<void> appGroupWrite(String key, String value) =>
      _methods.invokeMethod('appGroupWrite', {'key': key, 'value': value});

  Future<String?> appGroupRead(String key) => _methods.invokeMethod<String>('appGroupRead', {'key': key});

  Future<void> keychainWrite(String key, String value) =>
      _methods.invokeMethod('keychainWrite', {'key': key, 'value': value});

  Future<String?> keychainRead(String key) => _methods.invokeMethod<String>('keychainRead', {'key': key});

  /// Сигнал без даних, лише назва.
  Future<void> postDarwinNotification(String name) => _methods.invokeMethod('postDarwinNotification', {'name': name});

  /// Сигнал приходить подією [IpcEventType.darwinNotification].
  Future<void> observeDarwinNotification(String name) =>
      _methods.invokeMethod('observeDarwinNotification', {'name': name});

  Future<bool> _bool(String method, [Map<String, Object?>? args]) async =>
      await _methods.invokeMethod<bool>(method, args) ?? false;

  Future<Map<String, dynamic>> _map(String method, [Map<String, Object?>? args]) async =>
      Map<String, dynamic>.from(await _methods.invokeMethod<Map>(method, args) ?? const {});
}
