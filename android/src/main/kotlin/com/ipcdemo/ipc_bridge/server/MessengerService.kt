package com.ipcdemo.ipc_bridge.server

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
import com.ipcdemo.ipc_bridge.common.IpcContract
import com.ipcdemo.ipc_bridge.common.IpcEventBus

/**
 * TWO-WAY IPC через Messenger (живе в Auth). Сценарій: Shop питає «хто зараз залогінений?».
 *
 * Messenger — обгортка над Binder, яка складає всі вхідні Message в одну чергу Handler.
 *  + не потрібен AIDL, обробка по одному, тобто потокобезпечно «з коробки»;
 *  − немає типізованого API (лише what + Bundle) і паралельності.
 *
 * Відповідь іде через msg.replyTo — Messenger клієнта, який той передав разом із запитом.
 */
class MessengerService : Service() {

    private val handler = Handler(Looper.getMainLooper()) { msg ->
        when (msg.what) {
            IpcContract.MSG_WHO_IS_LOGGED_IN -> {
                replyWithAccount(msg)
                true
            }
            else -> false
        }
    }

    private val messenger = Messenger(handler)

    override fun onBind(intent: Intent?): IBinder = messenger.binder

    private fun replyWithAccount(request: Message) {
        val account = SessionStore.account(this)
        IpcEventBus.emit("messenger_who_is_logged_in", mapOf("answer" to (account ?: "ніхто")))

        val reply = Message.obtain(null, IpcContract.MSG_REPLY).apply {
            data = Bundle().apply {
                putInt(IpcContract.KEY_REQUEST_ID, request.data.getInt(IpcContract.KEY_REQUEST_ID))
                putString(IpcContract.KEY_ACCOUNT, account)
                putInt(IpcContract.KEY_PID, Process.myPid())
            }
        }
        try {
            request.replyTo?.send(reply)
        } catch (e: RemoteException) {
            // Клієнт помер, поки ми обробляли запит: для IPC це нормальна ситуація.
        }
    }
}
