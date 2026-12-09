package com.ipcdemo.ipc_bridge.common

/** Рядки й коди, однакові в Shop і Auth: обидва підключають цей плагін. */
object IpcContract {

    /** protectionLevel="signature": лише застосунки з тим самим ключем підпису. */
    const val PERMISSION = "com.ipcdemo.permission.IPC"

    // Broadcast
    const val ACTION_LOGOUT = "com.ipcdemo.action.LOGOUT"
    const val EXTRA_SENDER = "sender"

    // Сервіси Auth
    const val MESSENGER_SERVICE = "com.ipcdemo.ipc_bridge.server.MessengerService"
    const val AIDL_SERVICE = "com.ipcdemo.ipc_bridge.server.AidlService"

    // Messenger: Message.what і ключі Bundle
    const val MSG_WHO_IS_LOGGED_IN = 1
    const val MSG_REPLY = 2
    const val KEY_REQUEST_ID = "id"
    const val KEY_ACCOUNT = "account"
    const val KEY_PID = "pid"

    // AIDL push через IIpcCallback
    const val PUSH_LOGIN_PREFIX = "login:"
    const val PUSH_LOGOUT = "logout"
}
