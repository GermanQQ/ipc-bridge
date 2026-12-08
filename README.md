# ipc-bridge

Спільна Flutter-бібліотека для демо **Inter-Process Communication** між двома застосунками однієї компанії:

| Репозиторій | Роль |
|---|---|
| [ipc-auth-app](../ipc-auth-app) | **Auth**: «сервер», тримає сесію користувача |
| [ipc-shop-app](../ipc-shop-app) | **Shop**: «клієнт», входить без пароля через Auth |
| **ipc-bridge** (цей) | нативний код IPC і контракт між ними |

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
lib/ipc_bridge.dart              Dart API (MethodChannel + EventChannel) і IpcIds
android/src/main/
  aidl/.../IIpcService.aidl      контракт AIDL: getPid(), getToken(), register/unregisterCallback
  aidl/.../IIpcCallback.aidl     oneway-callback: Auth → клієнти ("login:<акаунт>", "logout")
  kotlin/.../IpcContract.kt      спільні рядки й коди
  kotlin/.../SessionStore.kt     сесія Auth (приватні SharedPreferences)
  kotlin/.../IpcBroadcastReceiver.kt   one-way: LOGOUT → «вийти всюди»
  kotlin/.../MessengerService.kt       two-way: «хто залогінений?» через replyTo
  kotlin/.../AidlService.kt            two-way: getToken() + push клієнтам
  kotlin/.../IpcBridgePlugin.kt        клієнтська частина: send, bind, launch, openUrl
  kotlin/.../IpcEventBus.kt            native → Dart події
ios/.../IpcBridgePlugin.swift    URL scheme, App Groups, Darwin notifications, Keychain sharing
```

## Механізми і де вони в коді

| Механізм | Платформа | Навіщо в сценарії | Код |
|---|---|---|---|
| Відкрити інший застосунок, deep link | обидві | «Увійти через Auth» і повернення з токеном | `launchApp`, `openUrl`, `<queries>`, `LSApplicationQueriesSchemes` |
| Broadcast (one-way) | Android | «Вийти всюди» | `IpcBroadcastReceiver`, `sendLogoutBroadcast` |
| Messenger (two-way) | Android | «Хто залогінений?» | `MessengerService`, `messengerWhoIsLoggedIn` |
| AIDL (two-way + push) | Android | `getToken()` і підписка на logout | `IIpcService.aidl`, `AidlService`, `aidlGetToken` |
| Keychain sharing | iOS | токен для всіх застосунків одного Team ID | `keychainWrite` / `keychainRead` |
| App Groups + Darwin notification | iOS | акаунт у спільному контейнері і сигнал «змінилось» | `appGroupWrite` / `appGroupRead`, `postDarwinNotification` |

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
      url: https://github.com/<user>/ipc-bridge.git
```
