package com.ipcdemo.ipc_bridge

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.widget.Toast

/**
 * ONE-WAY IPC (живе в Auth). Сценарій: у Shop натиснули «Вийти всюди».
 * Shop шле broadcast і не чекає відповіді; Auth завершує сесію і через AIDL-callback
 * повідомляє про це всі підключені застосунки.
 *
 * Receiver оголошений у маніфесті Auth, тому система підніме процес Auth, навіть якщо він не запущений.
 * Важливо: EXTRA_SENDER — це те, що відправник сам про себе написав. Довіряти йому не можна,
 * захист дає android:permission (signature) у маніфесті.
 */
class IpcBroadcastReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != IpcContract.ACTION_LOGOUT) return

        val sender = intent.getStringExtra(IpcContract.EXTRA_SENDER) ?: "?"
        val senderPid = intent.getIntExtra(IpcContract.EXTRA_PID, -1)

        SessionStore.clear(context)
        val notified = AidlService.pushToClients(IpcContract.PUSH_LOGOUT)

        Toast.makeText(context, "Auth: вихід за запитом $sender", Toast.LENGTH_SHORT).show()
        IpcEventBus.emit(
            "broadcast_logout",
            mapOf("sender" to sender, "senderPid" to senderPid, "notifiedClients" to notified),
        )
    }
}
