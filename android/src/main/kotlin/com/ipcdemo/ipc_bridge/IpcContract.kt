package com.ipcdemo.ipc_bridge

/**
 * «Контракт» між процесами: усі рядки й коди, про які мають домовитися
 * Shop (клієнт) і Auth (сервер). У реальному проєкті це окрема бібліотека, спільна для всіх застосунків компанії.
 */
object IpcContract {
    // Broadcast: «користувач вийшов у Shop → заверши сесію всюди»
    const val ACTION_LOGOUT = "com.ipcdemo.action.LOGOUT"
    const val EXTRA_SENDER = "sender"
    const val EXTRA_PID = "pid"

    // Компоненти Auth, до яких біндиться Shop
    const val MESSENGER_SERVICE = "com.ipcdemo.ipc_bridge.MessengerService"
    const val AIDL_SERVICE = "com.ipcdemo.ipc_bridge.AidlService"

    // Messenger: коди повідомлень (Message.what) і ключі Bundle
    const val MSG_WHO_IS_LOGGED_IN = 1
    const val MSG_REPLY = 2
    const val KEY_ID = "id"
    const val KEY_ACCOUNT = "account"
    const val KEY_PID = "pid"

    // Події, які Auth пушить клієнтам через IIpcCallback
    const val PUSH_LOGIN_PREFIX = "login:"
    const val PUSH_LOGOUT = "logout"
}
