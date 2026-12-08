package com.ipcdemo.ipc_bridge.common

/**
 * Контракт між процесами: усі рядки й коди, про які мають домовитися Shop (клієнт) і Auth (сервер).
 *
 * Обидва застосунки підключають цю бібліотеку, тому значення гарантовано однакові.
 * У реальній компанії саме так і роблять: окремий пакет-«контракт» для всіх застосунків.
 */
object IpcContract {

    /** Дозвіл із protectionLevel="signature": його отримують лише застосунки з тим самим ключем підпису. */
    const val PERMISSION = "com.ipcdemo.permission.IPC"

    // ── Broadcast (one-way): «користувач вийшов у Shop → заверши сесію всюди» ──
    const val ACTION_LOGOUT = "com.ipcdemo.action.LOGOUT"
    const val EXTRA_SENDER = "sender"
    const val EXTRA_PID = "pid"

    // ── Компоненти Auth, до яких біндиться Shop (повні імена класів) ──
    const val MESSENGER_SERVICE = "com.ipcdemo.ipc_bridge.server.MessengerService"
    const val AIDL_SERVICE = "com.ipcdemo.ipc_bridge.server.AidlService"

    // ── Messenger: коди повідомлень (Message.what) і ключі Bundle ──
    const val MSG_WHO_IS_LOGGED_IN = 1
    const val MSG_REPLY = 2
    const val KEY_REQUEST_ID = "id"
    const val KEY_ACCOUNT = "account"
    const val KEY_PID = "pid"

    // ── AIDL push: події, які Auth надсилає клієнтам через IIpcCallback ──
    const val PUSH_LOGIN_PREFIX = "login:"
    const val PUSH_LOGOUT = "logout"
}
