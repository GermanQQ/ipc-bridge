/// Ідентифікатори, однакові в Auth (сервер) і Shop (клієнт).
abstract final class IpcIds {
  // Android applicationId
  static const shopPackage = 'com.ipcdemo.ipc_shop';
  static const authPackage = 'com.ipcdemo.ipc_auth';

  // iOS bundle id
  static const shopBundleId = 'com.ipcdemo.ipcShop';
  static const authBundleId = 'com.ipcdemo.ipcAuth';

  // URL schemes
  static const shopScheme = 'shopdemo';
  static const authScheme = 'authdemo';

  // iOS
  static const darwinSessionChanged = 'com.ipcdemo.session.changed';

  static const sharedAccountKey = 'account';
  static const sharedTokenKey = 'token';
}
