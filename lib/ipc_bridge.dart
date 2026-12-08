/// Dart-API для демо Inter-Process Communication.
///
/// Flutter сам по собі не вміє IPC між застосунками: усе робить нативний код
/// (Kotlin на Android, Swift на iOS). Dart спілкується з ним через два канали:
///  * MethodChannel `ipc_bridge/methods` — запит → відповідь (Dart ініціює);
///  * EventChannel  `ipc_bridge/events`  — потік подій від native (native ініціює).
library;

import 'dart:async';

import 'package:flutter/services.dart';

/// Ідентифікатори, які мають збігатися в обох застосунках.
///
/// Сценарій демо — single sign-on між застосунками однієї компанії:
///  * **Auth** (репозиторій `ipc-auth-app`) — тримає сесію користувача, «сервер»;
///  * **Shop** (репозиторій `ipc-shop-app`) — хоче залогінити користувача без пароля, «клієнт».
abstract final class IpcIds {
  // Android: applicationId (flutter create --org com.ipcdemo ipc_shop / ipc_auth)
  static const shopPackage = 'com.ipcdemo.ipc_shop';
  static const authPackage = 'com.ipcdemo.ipc_auth';

  // iOS: bundle id (flutter create робить camelCase)
  static const shopBundleId = 'com.ipcdemo.ipcShop';
  static const authBundleId = 'com.ipcdemo.ipcAuth';

  // URL schemes для відкриття іншого застосунку (обидві платформи)
  static const shopScheme = 'shopdemo';
  static const authScheme = 'authdemo';

  // iOS: Darwin notification «сесія в Auth змінилася»
  static const darwinSessionChanged = 'com.ipcdemo.session.changed';

  // iOS: ключі спільного сховища
  static const sharedAccountKey = 'account'; // App Group (UserDefaults + файл)
  static const sharedTokenKey = 'token'; // Keychain
}

/// Подія, яку нативний код надіслав у Dart.
class IpcEvent {
  IpcEvent(this.type, this.data) : time = DateTime.now();

  final String type;
  final Map<String, dynamic> data;
  final DateTime time;

  @override
  String toString() => data.isEmpty ? type : '$type $data';
}

class IpcBridge {
  IpcBridge._();
  static final IpcBridge instance = IpcBridge._();

  static const _methods = MethodChannel('ipc_bridge/methods');
  static const _events = EventChannel('ipc_bridge/events');

  Stream<IpcEvent>? _stream;

  /// Усі вхідні події: broadcast, запити до сервісів, push від Auth, Darwin notifications.
  Stream<IpcEvent> get events => _stream ??= _events.receiveBroadcastStream().map((raw) {
        final map = Map<String, dynamic>.from(raw as Map);
        final type = map.remove('type') as String? ?? 'unknown';
        return IpcEvent(type, map);
      });

  /// PID поточного процесу — щоб наочно бачити, що Shop і Auth різні процеси.
  Future<int> pid() async => await _methods.invokeMethod<int>('pid') ?? -1;

  // ───────────────────────── Відкриття іншого застосунку ─────────────────────────

  /// Android: launch intent за назвою пакета. iOS: такого API немає → помилка UNSUPPORTED.
  Future<bool> launchApp(String packageOrBundleId) async =>
      await _methods.invokeMethod<bool>('launchApp', {'package': packageOrBundleId}) ?? false;

  /// Відкрити deep link (URL scheme) — працює на обох платформах.
  Future<bool> openUrl(String url) async =>
      await _methods.invokeMethod<bool>('openUrl', {'url': url}) ?? false;

  /// Чи є на пристрої застосунок, що обробляє цей URL.
  Future<bool> canOpenUrl(String url) async =>
      await _methods.invokeMethod<bool>('canOpenUrl', {'url': url}) ?? false;

  // ───────────────────────── Android: сесія (тільки в Auth) ─────────────────────────

  /// Auth: зберегти сесію і повідомити всіх AIDL-клієнтів «login:<акаунт>». Повертає кількість клієнтів.
  Future<int> sessionSet(String account, String token) async =>
      await _methods.invokeMethod<int>('sessionSet', {'account': account, 'token': token}) ?? 0;

  /// Auth: завершити сесію і повідомити всіх AIDL-клієнтів «logout».
  Future<int> sessionClear() async => await _methods.invokeMethod<int>('sessionClear') ?? 0;

  Future<Map<String, dynamic>> sessionGet() async {
    final raw = await _methods.invokeMethod<Map>('sessionGet');
    return Map<String, dynamic>.from(raw ?? const {});
  }

  // ───────────────────────── Android: Broadcast (one-way) ─────────────────────────

  /// Shop → Auth: «користувач вийшов, заверши сесію всюди». Відповіді немає.
  Future<void> sendLogoutBroadcast(String targetPackage) =>
      _methods.invokeMethod('sendLogoutBroadcast', {'package': targetPackage});

  // ───────────────────────── Android: Messenger (two-way) ─────────────────────────

  Future<bool> messengerConnect(String targetPackage) async =>
      await _methods.invokeMethod<bool>('messengerConnect', {'package': targetPackage}) ?? false;

  Future<void> messengerDisconnect() => _methods.invokeMethod('messengerDisconnect');

  /// Питає сервіс Auth «хто залогінений?» і чекає відповідь (через replyTo).
  Future<Map<String, dynamic>> messengerWhoIsLoggedIn() async {
    final raw = await _methods.invokeMethod<Map>('messengerWhoIsLoggedIn');
    return Map<String, dynamic>.from(raw ?? const {});
  }

  // ───────────────────────── Android: AIDL (two-way + push) ─────────────────────────

  Future<bool> aidlConnect(String targetPackage) async =>
      await _methods.invokeMethod<bool>('aidlConnect', {'package': targetPackage}) ?? false;

  Future<void> aidlDisconnect() => _methods.invokeMethod('aidlDisconnect');

  /// Binder-виклик `getToken()` у процесі Auth. Для native він синхронний.
  Future<Map<String, dynamic>> aidlGetToken() async {
    final raw = await _methods.invokeMethod<Map>('aidlGetToken');
    return Map<String, dynamic>.from(raw ?? const {});
  }

  // ───────────────────────── iOS: App Groups + Darwin notifications ─────────────────────────

  /// Записує значення у спільний UserDefaults і файл контейнера групи. Повертає шлях до файлу.
  Future<String?> appGroupWrite(String key, String value) =>
      _methods.invokeMethod<String>('appGroupWrite', {'key': key, 'value': value});

  /// Читає значення зі спільного UserDefaults і файлу.
  Future<Map<String, dynamic>> appGroupRead(String key) async {
    final raw = await _methods.invokeMethod<Map>('appGroupRead', {'key': key});
    return Map<String, dynamic>.from(raw ?? const {});
  }

  /// Darwin notification — системний сигнал між процесами. Даних не несе, лише назву.
  Future<void> postDarwinNotification(String name) =>
      _methods.invokeMethod('postDarwinNotification', {'name': name});

  Future<void> observeDarwinNotification(String name) =>
      _methods.invokeMethod('observeDarwinNotification', {'name': name});

  // ───────────────────────── iOS: Keychain sharing ─────────────────────────

  Future<String?> keychainWrite(String key, String value) =>
      _methods.invokeMethod<String>('keychainWrite', {'key': key, 'value': value});

  Future<String?> keychainRead(String key) =>
      _methods.invokeMethod<String>('keychainRead', {'key': key});

  Future<String?> keychainAccessGroup() => _methods.invokeMethod<String>('keychainAccessGroup');
}
