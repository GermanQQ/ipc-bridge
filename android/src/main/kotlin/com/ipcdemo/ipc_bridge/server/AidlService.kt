package com.ipcdemo.ipc_bridge.server

import android.app.Service
import android.content.Intent
import android.os.Binder
import android.os.IBinder
import android.os.Process
import android.os.RemoteCallbackList
import android.os.RemoteException
import com.ipcdemo.ipc_bridge.IIpcCallback
import com.ipcdemo.ipc_bridge.IIpcService
import com.ipcdemo.ipc_bridge.common.IpcEventBus

/**
 * TWO-WAY IPC через AIDL (живе в Auth).
 * Сценарій: Shop викликає getToken() як звичайний метод, а виконується він у процесі Auth.
 * Через IIpcCallback Auth сам повідомляє всіх клієнтів про login / logout (push).
 *
 * З IIpcService.aidl Gradle генерує Stub (реалізуємо тут, на сервері) і Proxy (його отримує клієнт).
 * Методи Stub виконуються в пулі Binder-потоків, тобто паралельно: потокобезпечність на нас.
 */
class AidlService : Service() {

    companion object {
        /** RemoteCallbackList сама прибирає callback-и мертвих клієнтів (через linkToDeath). */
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
                        // Клієнт уже зник: RemoteCallbackList прибере його сама.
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
            // Binder.getCallingUid() — справжній UID відправника, його не підробити (на відміну від clientApp).
            // Саме за ним реальний брокер вирішує, чи можна видати токен цьому застосунку.
            val caller = packageManager.getNameForUid(Binder.getCallingUid())
            val token = SessionStore.token(this@AidlService)
            IpcEventBus.emit("aidl_get_token", mapOf("caller" to caller, "issued" to (token != null)))
            return token
        }

        override fun registerCallback(cb: IIpcCallback?) {
            cb?.let(callbacks::register)
        }

        override fun unregisterCallback(cb: IIpcCallback?) {
            cb?.let(callbacks::unregister)
        }
    }

    override fun onBind(intent: Intent?): IBinder = binder
}
