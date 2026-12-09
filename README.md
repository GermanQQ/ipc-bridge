# ipc-bridge

Спільна Flutter-бібліотека для демо **Inter-Process Communication** між двома застосунками однієї компанії:

| Репозиторій | Роль |
|---|---|
| [ipc-auth-app](https://github.com/GermanQQ/ipc-auth-app) | **Auth**: «сервер», тримає сесію користувача |
| [ipc-shop-app](https://github.com/GermanQQ/ipc-shop-app) | **Shop**: «клієнт», входить без пароля через Auth |
| **ipc-bridge** (цей) | нативний код IPC і контракт між ними |

## Демо

https://github.com/user-attachments/assets/9acaf95d-63df-4961-b7fc-b3d400ef8ba7

*1 хв 44 с: Android (deep link, Messenger, AIDL, broadcast) та iOS (URL scheme, Keychain + App Group, обмеження).*

## Сценарій: single sign-on між застосунками

Користувач один раз логіниться в Auth. Shop отримує цю сесію через IPC і не питає пароль ще раз.
Так у реальних продуктах працюють Microsoft Authenticator (брокер для Outlook і Teams) та Google Play Services.

## Чому окрема бібліотека

Flutter сам не вміє IPC між застосунками, усе робить нативний код. Обидва застосунки мають домовитися
про однакові назви action, коди повідомлень, AIDL-інтерфейс, URL schemes і групи Keychain/App Group.
У реальній компанії це окремий пакет-«контракт», який підключають усі застосунки, тому тут так само.

Кожен застосунок у своєму `AndroidManifest.xml` сам вирішує, які компоненти бібліотеки виставити назовні:
receiver і сервіси оголошені тільки в Auth.

## Що всередині

```
lib/
  ipc_bridge.dart                 публічний API (експортує src/)
  src/ipc_bridge_api.dart         IpcBridge: MethodChannel + EventChannel, типізовані відповіді
  src/ipc_ids.dart                спільні ідентифікатори (пакети, bundle id, schemes, ключі)
  src/ipc_event.dart              події від native, AuthPush (login / logout)
  src/ipc_log.dart                журнал викликів для демо

android/src/main/
  aidl/.../IIpcService.aidl       контракт AIDL: getPid(), getToken(), register/unregisterCallback
  aidl/.../IIpcCallback.aidl      oneway-callback: Auth → клієнти
  kotlin/.../IpcBridgePlugin.kt   маршрутизація викликів із Dart
  kotlin/.../common/              IpcContract (спільні рядки й коди), IpcEventBus (native → Dart)
  kotlin/.../client/              те, що робить Shop: AppLauncher, MessengerClient, AidlClient, ServiceBinder
  kotlin/.../server/              компоненти Auth: IpcBroadcastReceiver, MessengerService, AidlService, SessionStore

ios/ipc_bridge/Sources/ipc_bridge/
  IpcBridgePlugin.swift           маршрутизація, URL scheme, Darwin notifications
  SharedStorage.swift             AppGroupStore і KeychainStore

test/                             юніт-тести Dart-частини
```

## Механізми і де вони в коді

| Механізм | Платформа | Навіщо в сценарії | Код |
|---|---|---|---|
| Відкрити інший застосунок, deep link | обидві | «Увійти через Auth» і повернення з токеном | `client/AppLauncher`, `<queries>`, `LSApplicationQueriesSchemes` |
| Broadcast (one-way) | Android | «Вийти всюди» | `server/IpcBroadcastReceiver`, `client/AppLauncher.sendLogoutBroadcast` |
| Messenger (two-way) | Android | «Хто залогінений?» | `server/MessengerService`, `client/MessengerClient` |
| AIDL (two-way + push) | Android | `getToken()` і підписка на logout | `IIpcService.aidl`, `server/AidlService`, `client/AidlClient` |
| Keychain sharing | iOS | токен для всіх застосунків одного Team ID | `KeychainStore` |
| App Groups + Darwin notification | iOS | акаунт у спільному контейнері і сигнал «змінилось» | `AppGroupStore`, `observeDarwin` |

## Безпека

- Receiver і сервіси захищені `signature`-дозволом `com.ipcdemo.permission.IPC`: доступ мають лише застосунки, підписані тим самим ключем.
- У `AidlService.getToken()` справжній відправник визначається через `Binder.getCallingUid()`, його не підробити.
- Android 11+: без `<queries>` інший застосунок «невидимий» (`bindService` поверне false).
- iOS: Keychain sharing і App Groups працюють тільки між застосунками з одним Team ID.

## Підключення

```yaml
dependencies:
  ipc_bridge:
    git:
      url: https://github.com/GermanQQ/ipc-bridge.git
```
