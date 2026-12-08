package com.ipcdemo.ipc_bridge

import android.app.Service
import android.content.Intent
import android.os.Binder
import android.os.IBinder
import android.os.Process
import android.os.RemoteCallbackList
import android.os.RemoteException

/**
 * TWO-WAY IPC через AIDL (живе в Auth).
 * Сценарій: Shop викликає getToken() як звичайний метод, але виконується він у процесі Auth.
 * Через IIpcCallback Auth сам повідомляє всіх клієнтів про login / logout.
 *
 * AIDL генерує Stub (серверна частина) і Proxy (клієнтська) для IIpcService.
 * Методи виконуються в пулі Binder-потоків, тобто паралельно: потокобезпечність на нас.
 */
class AidlService : Service() {

    companion object {
        /** RemoteCallbackList сама прибирає callback-и мертвих клієнтів (linkToDeath). */
        private val callbacks = RemoteCallbackList<IIpcCallback>()

        /** Розіслати подію всім підключеним клієнтам. Повертає їх кількість. */
        @Synchronized
        fun pushToClients(message: String): Int {
            val count = callbacks.beginBroadcast()
            try {
                for (i in 0 until count) {
                    try {
                        callbacks.getBroadcastItem(i).onEvent(message)
                    } catch (e: RemoteException) {
                        // клієнт уже зник
                    }
                }
            } finally {
                callbacks.finishBroadcast()
            }
            return count
        }
    }

    private val binder = object : IIpcService.Stub() {
        override fun getPid(): Int = Process.myPid()

        override fun getToken(clientApp: String?): String? {
            // Binder.getCallingUid() — справжній UID відправника, його не підробити.
            // Саме за ним реальний брокер вирішує, чи можна видати токен цьому застосунку.
            val caller = packageManager.getNameForUid(Binder.getCallingUid())
            val token = SessionStore.token(this@AidlService)
            IpcEventBus.emit("aidl_get_token", mapOf("caller" to caller, "issued" to (token != null)))
            return token
        }

        override fun registerCallback(cb: IIpcCallback?) {
            if (cb != null) callbacks.register(cb)
        }

        override fun unregisterCallback(cb: IIpcCallback?) {
            if (cb != null) callbacks.unregister(cb)
        }
    }

    override fun onBind(intent: Intent?): IBinder = binder
}
