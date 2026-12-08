package com.ipcdemo.ipc_bridge.client

import android.content.ComponentName
import android.content.Context
import android.content.ServiceConnection
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Message
import android.os.Messenger
import android.os.RemoteException
import com.ipcdemo.ipc_bridge.common.IpcContract
import com.ipcdemo.ipc_bridge.common.IpcEventBus
import java.util.concurrent.atomic.AtomicInteger

/**
 * Клієнт Messenger (живе в Shop): «хто залогінений в Auth?».
 *
 * Схема: bindService → отримуємо Messenger сервісу → шлемо Message(WHO_IS_LOGGED_IN) з replyTo
 * → сервіс відповідає Message(REPLY) у наш replyMessenger. Запит і відповідь зв'язуємо через id.
 */
internal class MessengerClient(private val context: Context) {

    private val main = Handler(Looper.getMainLooper())
    private var service: Messenger? = null
    private var connection: ServiceConnection? = null

    private val nextRequestId = AtomicInteger(1)
    private val pending = HashMap<Int, (Result<Map<String, Any?>>) -> Unit>()

    /** Сюди Auth надсилає відповіді (msg.replyTo). Обробляється на main thread. */
    private val replyMessenger = Messenger(Handler(Looper.getMainLooper()) { msg ->
        if (msg.what != IpcContract.MSG_REPLY) return@Handler false
        val id = msg.data.getInt(IpcContract.KEY_REQUEST_ID)
        pending.remove(id)?.invoke(
            Result.success(
                mapOf(
                    "account" to msg.data.getString(IpcContract.KEY_ACCOUNT),
                    "authPid" to msg.data.getInt(IpcContract.KEY_PID),
                )
            )
        )
        true
    })

    fun connect(targetPackage: String): Result<Boolean> {
        if (service != null) return Result.success(true)
        val conn = object : ServiceConnection {
            override fun onServiceConnected(name: ComponentName?, binder: IBinder?) {
                service = Messenger(binder ?: return)
                IpcEventBus.emit("messenger_connected", mapOf("component" to name?.flattenToShortString()))
            }

            override fun onServiceDisconnected(name: ComponentName?) {
                // Процес Auth помер (наприклад, його вбила система). Після рестарту зв'язок відновиться сам.
                service = null
                IpcEventBus.emit("messenger_disconnected", mapOf("reason" to "процес сервісу завершився"))
            }
        }
        return ServiceBinder.bind(context, targetPackage, IpcContract.MESSENGER_SERVICE, conn)
            .onSuccess { ok -> if (ok) connection = conn }
    }

    fun disconnect() {
        ServiceBinder.unbind(context, connection)
        connection = null
        service = null
    }

    /** Надсилає запит і чекає відповідь не довше [timeoutMs]. */
    fun askWhoIsLoggedIn(timeoutMs: Long = 5_000, onResult: (Result<Map<String, Any?>>) -> Unit) {
        val target = service ?: return onResult(Result.failure(IllegalStateException("Спершу підключіться до сервісу")))
        val id = nextRequestId.getAndIncrement()
        val request = Message.obtain(null, IpcContract.MSG_WHO_IS_LOGGED_IN).apply {
            data = Bundle().apply { putInt(IpcContract.KEY_REQUEST_ID, id) }
            replyTo = replyMessenger
        }
        pending[id] = onResult
        try {
            target.send(request)
        } catch (e: RemoteException) {
            pending.remove(id)
            return onResult(Result.failure(e))
        }
        main.postDelayed({
            pending.remove(id)?.invoke(Result.failure(IllegalStateException("Auth не відповів за ${timeoutMs / 1000} с")))
        }, timeoutMs)
    }
}
