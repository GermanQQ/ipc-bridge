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
 * AIDL-сервер (Auth): getToken() і push через IIpcCallback.
 * Методи Stub виконуються паралельно в пулі Binder-потоків.
 */
class AidlService : Service() {

    companion object {
        /** Сама прибирає колбеки завершених клієнтів (linkToDeath). */
        private val callbacks = RemoteCallbackList<IIpcCallback>()

        /** Повертає кількість клієнтів. */
        @Synchronized
        fun pushToClients(message: String): Int {
            val count = callbacks.beginBroadcast()
            try {
                for (i in 0 until count) {
                    try {
                        callbacks.getBroadcastItem(i).onEvent(message)
                    } catch (_: RemoteException) {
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
            // Справжній UID того, хто викликає. На відміну від clientApp, його не підробити.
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
