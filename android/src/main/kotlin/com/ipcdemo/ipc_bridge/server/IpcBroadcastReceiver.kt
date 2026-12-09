package com.ipcdemo.ipc_bridge.server

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.ipcdemo.ipc_bridge.common.IpcContract
import com.ipcdemo.ipc_bridge.common.IpcEventBus

/**
 * «Вийти всюди» (Auth): завершує сесію і пушить logout AIDL-клієнтам.
 * Захищений android:permission у маніфесті; EXTRA_SENDER лише для журналу, йому не довіряємо.
 */
class IpcBroadcastReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != IpcContract.ACTION_LOGOUT) return

        SessionStore.clear(context)
        val notified = AidlService.pushToClients(IpcContract.PUSH_LOGOUT)
        IpcEventBus.emit(
            "broadcast_logout",
            mapOf("sender" to intent.getStringExtra(IpcContract.EXTRA_SENDER), "notifiedClients" to notified),
        )
    }
}
