package com.ipcdemo.ipc_bridge.client

import android.content.ComponentName
import android.content.Context
import android.content.ServiceConnection
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import com.ipcdemo.ipc_bridge.IIpcCallback
import com.ipcdemo.ipc_bridge.IIpcService
import com.ipcdemo.ipc_bridge.common.IpcContract
import com.ipcdemo.ipc_bridge.common.IpcEventBus
import java.util.concurrent.Executors

/**
 * Клієнт AIDL (живе в Shop): getToken() і підписка на push від Auth.
 *
 * Виклики через Binder синхронні: потік клієнта блокується, поки Auth не поверне результат.
 * Тому робимо їх на окремому потоці, а результат повертаємо на main thread.
 */
internal class AidlClient(private val context: Context) {

    private val main = Handler(Looper.getMainLooper())
    private val io = Executors.newSingleThreadExecutor()

    private var service: IIpcService? = null
    private var connection: ServiceConnection? = null

    /** Stub на боці Shop: Auth викликає його через Binder, щоб повідомити про login / logout. */
    private val callback = object : IIpcCallback.Stub() {
        override fun onEvent(message: String?) {
            IpcEventBus.emit("aidl_push", mapOf("message" to message))
        }
    }

    fun connect(targetPackage: String): Result<Boolean> {
        if (service != null) return Result.success(true)
        val conn = object : ServiceConnection {
            override fun onServiceConnected(name: ComponentName?, binder: IBinder?) {
                // asInterface: у тому ж процесі поверне сам об'єкт, в іншому — Proxy, що ходить через Binder.
                val remote = IIpcService.Stub.asInterface(binder ?: return)
                service = remote
                io.execute {
                    runCatching { remote.registerCallback(callback) }
                    IpcEventBus.emit("aidl_connected", mapOf("authPid" to runCatching { remote.pid }.getOrNull()))
                }
            }

            override fun onServiceDisconnected(name: ComponentName?) {
                service = null
                IpcEventBus.emit("aidl_disconnected", mapOf("reason" to "процес сервісу завершився"))
            }
        }
        return ServiceBinder.bind(context, targetPackage, IpcContract.AIDL_SERVICE, conn)
            .onSuccess { ok -> if (ok) connection = conn }
    }

    fun disconnect() {
        service?.let { remote -> io.execute { runCatching { remote.unregisterCallback(callback) } } }
        ServiceBinder.unbind(context, connection)
        connection = null
        service = null
    }

    fun getToken(onResult: (Result<Map<String, Any?>>) -> Unit) {
        val remote = service ?: return onResult(Result.failure(IllegalStateException("Спершу підключіться до AIDL-сервісу")))
        io.execute {
            val result = runCatching {
                mapOf("token" to remote.getToken(context.packageName), "authPid" to remote.pid)
            }
            main.post { onResult(result) }
        }
    }
}
