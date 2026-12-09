/// Подія з native через EventChannel.
class IpcEvent {
  IpcEvent(this.type, this.data) : time = DateTime.now();

  final String type;
  final Map<String, dynamic> data;
  final DateTime time;

  @override
  String toString() => data.isEmpty ? type : '$type $data';
}

/// Збігаються з назвами в `IpcEventBus.emit` (Kotlin) і `emit` (Swift).
abstract final class IpcEventType {
  // Клієнт (Shop)
  static const messengerConnected = 'messenger_connected';
  static const messengerDisconnected = 'messenger_disconnected';
  static const aidlConnected = 'aidl_connected';
  static const aidlDisconnected = 'aidl_disconnected';

  /// `data['message']`, див. [AuthPush].
  static const aidlPush = 'aidl_push';

  // Сервер (Auth): запити з іншого процесу
  static const messengerWhoIsLoggedIn = 'messenger_who_is_logged_in';
  static const aidlGetToken = 'aidl_get_token';
  static const broadcastLogout = 'broadcast_logout';

  // iOS
  static const darwinNotification = 'darwin_notification';
}

/// Push від Auth через `IIpcCallback.onEvent`: `login:<акаунт>` або `logout`.
sealed class AuthPush {
  const AuthPush();

  static AuthPush? parse(String? message) {
    if (message == null) return null;
    if (message == _logout) return const AuthPushLogout();
    if (message.startsWith(_loginPrefix)) return AuthPushLogin(message.substring(_loginPrefix.length));
    return null;
  }

  static const _loginPrefix = 'login:';
  static const _logout = 'logout';
}

class AuthPushLogin extends AuthPush {
  const AuthPushLogin(this.account);
  final String account;
}

class AuthPushLogout extends AuthPush {
  const AuthPushLogout();
}
