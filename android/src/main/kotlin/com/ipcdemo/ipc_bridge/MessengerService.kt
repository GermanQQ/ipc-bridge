package com.ipcdemo.ipc_bridge

import android.app.Service
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Message
import android.os.Messenger
import android.os.Process
import android.os.RemoteException

/**
 * TWO-WAY IPC через Messenger (живе в Auth).
 * Сценарій: Shop питає «хто зараз залогінений?» і отримує назву акаунта.
 *
 * Messenger = обгортка над Binder, яка складає всі вхідні Message в одну чергу Handler.
 * Плюси: не треба AIDL, усе потокобезпечно (обробка по одному).
 * Мінуси: немає типізованого API, лише what + Bundle; паралельності немає.
 *
 * Відповідь іде через msg.replyTo — це Messenger клієнта, який той передав разом із запитом.
 */
class MessengerService : Service() {

    private val handler = Handler(Looper.getMainLooper()) { msg ->
        when (msg.what) {
            IpcContract.MSG_WHO_IS_LOGGED_IN -> {
                val id = msg.data.getInt(IpcContract.KEY_ID)
                val account = SessionStore.account(this)
                IpcEventBus.emit("messenger_who_is_logged_in", mapOf("answer" to (account ?: "ніхто")))

                val reply = Message.obtain(null, IpcContract.MSG_REPLY).apply {
                    data = Bundle().apply {
                        putInt(IpcContract.KEY_ID, id)
                        putString(IpcContract.KEY_ACCOUNT, account)
                        putInt(IpcContract.KEY_PID, Process.myPid())
                    }
                }
                try {
                    msg.replyTo?.send(reply)
                } catch (e: RemoteException) {
                    // Клієнт помер, поки ми обробляли запит — нормальна ситуація для IPC.
                }
                true
            }
            else -> false
        }
    }

    private val messenger = Messenger(handler)

    override fun onBind(intent: Intent?): IBinder = messenger.binder
}
