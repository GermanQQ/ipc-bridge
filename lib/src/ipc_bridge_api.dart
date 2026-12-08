import 'dart:async';

import 'package:flutter/services.dart';

import 'ipc_event.dart';

/// Відповідь Auth на «хто залогінений?» (Messenger).
typedef WhoIsLoggedIn = ({String? account, int authPid});

/// Результат AIDL-виклику `getToken()`.
typedef AuthToken = ({String? token, int authPid});

/// Акаунт, прочитаний зі спільної App Group (iOS): з UserDefaults і з файлу контейнера.
typedef AppGroupValue = ({String? userDefaults, String? file});

/// Dart-API над нативним кодом IPC.
///
/// Flutter сам не вміє IPC між застосунками: усе робить Kotlin (Android) і Swift (iOS).
/// Dart спілкується з ними через два канали:
///  * MethodChannel `ipc_bridge/methods`: запит → відповідь, ініціює Dart;
///  * EventChannel  `ipc_bridge/events`: потік подій, ініціює native (наприклад, push від Auth).
///
/// Методи, яких немає на поточній платформі, кидають [MissingPluginException];
/// помилки IPC приходять як [PlatformException] з кодом (`NOT_CONNECTED`, `SECURITY`, `UNSUPPORTED` …).
class IpcBridge {
  IpcBridge._();

  static final IpcBridge instance = IpcBridge._();

  static const _methods = MethodChannel('ipc_bridge/methods');
  static const _events = EventChannel('ipc_bridge/events');

  late final Stream<IpcEvent> events = _events.receiveBroadcastStream().map((raw) {
    final map = Map<String, dynamic>.from(raw as Map);
    final type = map.remove('type') as String? ?? 'unknown';
    return IpcEvent(type, map);
  });

  /// PID поточного процесу: наочно видно, що Shop і Auth — різні процеси.
  Future<int> pid() async => await _methods.invokeMethod<int>('pid') ?? -1;

  // ─────────────── Відкрити інший застосунок (обидві платформи) ───────────────

  /// Android: launch intent за назвою пакета.
  /// iOS: такого API немає, тому [PlatformException] з кодом `UNSUPPORTED`.
  Future<bool> launchApp(String packageOrBundleId) => _bool('launchApp', {'package': packageOrBundleId});

  /// Відкрити deep link (URL scheme).
  Future<bool> openUrl(String url) => _bool('openUrl', {'url': url});

  /// Чи є застосунок, що обробляє URL. Потребує `<queries>` (Android) або
  /// `LSApplicationQueriesSchemes` (iOS), інакше завжди false.
  Future<bool> canOpenUrl(String url) => _bool('canOpenUrl', {'url': url});

  // ─────────────── Android, Auth: сесія ───────────────

  /// Зберегти сесію в Auth і надіслати `login:<акаунт>` усім AIDL-клієнтам.
  /// Повертає кількість повідомлених клієнтів.
  Future<int> sessionSet(String account, String token) async =>
      await _methods.invokeMethod<int>('sessionSet', {'account': account, 'token': token}) ?? 0;

  /// Завершити сесію в Auth і надіслати `logout` усім AIDL-клієнтам.
  Future<int> sessionClear() async => await _methods.invokeMethod<int>('sessionClear') ?? 0;

  Future<({String? account, String? token})> sessionGet() async {
    final m = await _map('sessionGet');
    return (account: m['account'] as String?, token: m['token'] as String?);
  }

  // ─────────────── Android, Shop: Broadcast (one-way) ───────────────

  /// «Вийти всюди»: явний broadcast у пакет [targetPackage]. Відповіді немає.
  Future<void> sendLogoutBroadcast(String targetPackage) =>
      _methods.invokeMethod('sendLogoutBroadcast', {'package': targetPackage});

  // ─────────────── Android, Shop: Messenger (two-way) ───────────────

  /// bindService до MessengerService у [targetPackage]. Готовність прийде подією
  /// [IpcEventType.messengerConnected].
  Future<bool> messengerConnect(String targetPackage) => _bool('messengerConnect', {'package': targetPackage});

  Future<void> messengerDisconnect() => _methods.invokeMethod('messengerDisconnect');

  /// Надсилає Message(WHO_IS_LOGGED_IN) і чекає на відповідь через replyTo (таймаут 5 с).
  Future<WhoIsLoggedIn> messengerWhoIsLoggedIn() async {
    final m = await _map('messengerWhoIsLoggedIn');
    return (account: m['account'] as String?, authPid: m['authPid'] as int? ?? -1);
  }

  // ─────────────── Android, Shop: AIDL (two-way + push) ───────────────

  /// bindService до AidlService у [targetPackage] і підписка на push від Auth.
  /// Готовність прийде подією [IpcEventType.aidlConnected].
  Future<bool> aidlConnect(String targetPackage) => _bool('aidlConnect', {'package': targetPackage});

  Future<void> aidlDisconnect() => _methods.invokeMethod('aidlDisconnect');

  /// Binder-виклик `IIpcService.getToken()`: виконується в процесі Auth.
  Future<AuthToken> aidlGetToken() async {
    final m = await _map('aidlGetToken');
    return (token: m['token'] as String?, authPid: m['authPid'] as int? ?? -1);
  }

  // ─────────────── iOS: App Groups + Darwin notifications ───────────────

  /// Записує значення у спільний UserDefaults і файл контейнера групи. Повертає шлях до файлу.
  Future<String?> appGroupWrite(String key, String value) =>
      _methods.invokeMethod<String>('appGroupWrite', {'key': key, 'value': value});

  Future<AppGroupValue> appGroupRead(String key) async {
    final m = await _map('appGroupRead', {'key': key});
    return (userDefaults: m['userDefaults'] as String?, file: m['file'] as String?);
  }

  /// Darwin notification — системний сигнал між процесами. Даних не несе, лише назву.
  Future<void> postDarwinNotification(String name) => _methods.invokeMethod('postDarwinNotification', {'name': name});

  /// Підписатися на Darwin notification: прийде подією [IpcEventType.darwinNotification].
  Future<void> observeDarwinNotification(String name) =>
      _methods.invokeMethod('observeDarwinNotification', {'name': name});

  // ─────────────── iOS: Keychain sharing ───────────────

  /// Записати значення у спільну keychain access group. Повертає назву групи.
  Future<String?> keychainWrite(String key, String value) =>
      _methods.invokeMethod<String>('keychainWrite', {'key': key, 'value': value});

  /// Прочитати значення зі спільної групи; null, якщо запису немає.
  Future<String?> keychainRead(String key) => _methods.invokeMethod<String>('keychainRead', {'key': key});

  /// Яку access group фактично використовує застосунок (`TEAMID.com.ipcdemo.shared`).
  Future<String?> keychainAccessGroup() => _methods.invokeMethod<String>('keychainAccessGroup');

  // ─────────────── helpers ───────────────

  Future<bool> _bool(String method, [Map<String, Object?>? args]) async =>
      await _methods.invokeMethod<bool>(method, args) ?? false;

  Future<Map<String, dynamic>> _map(String method, [Map<String, Object?>? args]) async =>
      Map<String, dynamic>.from(await _methods.invokeMethod<Map>(method, args) ?? const {});
}
