/// Ідентифікатори, які мають збігатися в обох застосунках.
///
/// Сценарій демо — single sign-on між застосунками однієї компанії:
///  * **Auth** (репозиторій `ipc-auth-app`) тримає сесію користувача, це «сервер»;
///  * **Shop** (репозиторій `ipc-shop-app`) хоче залогінити користувача без пароля, це «клієнт».
abstract final class IpcIds {
  /// Android applicationId (`flutter create --org com.ipcdemo ipc_shop / ipc_auth`).
  static const shopPackage = 'com.ipcdemo.ipc_shop';
  static const authPackage = 'com.ipcdemo.ipc_auth';

  /// iOS bundle id (`flutter create` перетворює назву на camelCase).
  static const shopBundleId = 'com.ipcdemo.ipcShop';
  static const authBundleId = 'com.ipcdemo.ipcAuth';

  /// URL schemes, через які застосунки відкривають один одного (обидві платформи).
  static const shopScheme = 'shopdemo';
  static const authScheme = 'authdemo';

  /// iOS: Darwin notification «сесія в Auth змінилася».
  static const darwinSessionChanged = 'com.ipcdemo.session.changed';

  /// iOS: ключ акаунта у спільній App Group (UserDefaults + файл).
  static const sharedAccountKey = 'account';

  /// iOS: ключ токена у спільній keychain access group.
  static const sharedTokenKey = 'token';
}
