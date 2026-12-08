package com.ipcdemo.ipc_bridge

import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Message
import android.os.Messenger
import android.os.Process
import android.os.RemoteException
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

/**
 * Android-частина мосту Dart ↔ native.
 * Клієнтська логіка (те, що робить Shop) — тут; серверні компоненти Auth —
 * у IpcBroadcastReceiver, MessengerService, AidlService; сесія Auth — у SessionStore.
 */
class IpcBridgePlugin : FlutterPlugin, MethodChannel.MethodCallHandler {

    private lateinit var context: Context
    private lateinit var methods: MethodChannel
    private lateinit var events: EventChannel

    private val main = Handler(Looper.getMainLooper())
    /** Binder-виклики AIDL синхронні: робимо їх не на main thread. */
    private val io = Executors.newSingleThreadExecutor()

    // ── Messenger-клієнт ──
    private var serviceMessenger: Messenger? = null
    private var messengerConnection: ServiceConnection? = null
    private val pendingReplies = HashMap<Int, MethodChannel.Result>()
    private val nextRequestId = AtomicInteger(1)

    /** Сюди сервіс Auth надсилає відповіді (msg.replyTo). */
    private val replyMessenger = Messenger(Handler(Looper.getMainLooper()) { msg ->
        if (msg.what == IpcContract.MSG_REPLY) {
            val id = msg.data.getInt(IpcContract.KEY_ID)
            pendingReplies.remove(id)?.success(
                mapOf(
                    "account" to msg.data.getString(IpcContract.KEY_ACCOUNT),
                    "authPid" to msg.data.getInt(IpcContract.KEY_PID),
                )
            )
            true
        } else {
            false
        }
    })

    // ── AIDL-клієнт ──
    private var aidl: IIpcService? = null
    private var aidlConnection: ServiceConnection? = null

    /** Stub на боці Shop: Auth викликає його, щоб повідомити про login / logout. */
    private val aidlCallback = object : IIpcCallback.Stub() {
        override fun onEvent(message: String?) {
            IpcEventBus.emit("aidl_push", mapOf("message" to message))
        }
    }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        methods = MethodChannel(binding.binaryMessenger, "ipc_bridge/methods")
        methods.setMethodCallHandler(this)
        events = EventChannel(binding.binaryMessenger, "ipc_bridge/events")
        events.setStreamHandler(IpcEventBus)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methods.setMethodCallHandler(null)
        events.setStreamHandler(null)
        disconnectMessenger()
        disconnectAidl()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pid" -> result.success(Process.myPid())

            // ───────────── 0. Сесія (тільки в Auth) ─────────────
            "sessionSet" -> {
                val account = call.argument<String>("account")!!
                SessionStore.set(context, account, call.argument<String>("token")!!)
                result.success(AidlService.pushToClients(IpcContract.PUSH_LOGIN_PREFIX + account))
            }
            "sessionClear" -> {
                SessionStore.clear(context)
                result.success(AidlService.pushToClients(IpcContract.PUSH_LOGOUT))
            }
            "sessionGet" -> result.success(
                mapOf("account" to SessionStore.account(context), "token" to SessionStore.token(context))
            )

            // ───────────── 1. Broadcast (one-way): «вийти всюди» ─────────────
            "sendLogoutBroadcast" -> {
                val target = call.argument<String>("package")!!
                val intent = Intent(IpcContract.ACTION_LOGOUT).apply {
                    // setPackage робить broadcast явним. Неявні broadcast-и до receiver-ів
                    // з маніфесту заборонені з Android 8 (background execution limits).
                    setPackage(target)
                    putExtra(IpcContract.EXTRA_SENDER, context.packageName)
                    putExtra(IpcContract.EXTRA_PID, Process.myPid())
                }
                context.sendBroadcast(intent)
                result.success(null)
            }

            // ───────────── 2. Відкрити інший застосунок ─────────────
            "launchApp" -> {
                val target = call.argument<String>("package")!!
                // Без <queries><package .../></queries> у маніфесті на Android 11+ тут буде null.
                val intent = context.packageManager.getLaunchIntentForPackage(target)
                if (intent == null) {
                    result.success(false)
                } else {
                    context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(true)
                }
            }

            "openUrl" -> {
                val intent = Intent(Intent.ACTION_VIEW, Uri.parse(call.argument<String>("url")))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                try {
                    context.startActivity(intent)
                    result.success(true)
                } catch (e: ActivityNotFoundException) {
                    result.success(false)
                }
            }

            "canOpenUrl" -> {
                val intent = Intent(Intent.ACTION_VIEW, Uri.parse(call.argument<String>("url")))
                result.success(intent.resolveActivity(context.packageManager) != null)
            }

            // ───────────── 3. Messenger (two-way) ─────────────
            "messengerConnect" -> connectMessenger(call.argument<String>("package")!!, result)
            "messengerDisconnect" -> {
                disconnectMessenger()
                result.success(null)
            }
            "messengerWhoIsLoggedIn" -> askWhoIsLoggedIn(result)

            // ───────────── 4. AIDL (two-way + push): getToken() ─────────────
            "aidlConnect" -> connectAidl(call.argument<String>("package")!!, result)
            "aidlDisconnect" -> {
                disconnectAidl()
                result.success(null)
            }
            "aidlGetToken" -> {
                val service = aidl ?: return result.error("NOT_CONNECTED", "Спершу підключіться до AIDL-сервісу", null)
                io.execute {
                    try {
                        val token = service.getToken(context.packageName) // блокує, поки Auth не поверне результат
                        val authPid = service.getPid()
                        main.post { result.success(mapOf("token" to token, "authPid" to authPid)) }
                    } catch (e: RemoteException) {
                        main.post { result.error("REMOTE", e.toString(), null) }
                    }
                }
            }

            else -> result.notImplemented()
        }
    }

    // ───────────────────────── Messenger ─────────────────────────

    private fun connectMessenger(target: String, result: MethodChannel.Result) {
        if (serviceMessenger != null) return result.success(true)
        val connection = object : ServiceConnection {
            override fun onServiceConnected(name: ComponentName?, service: IBinder?) {
                serviceMessenger = Messenger(service ?: return)
                IpcEventBus.emit("messenger_connected", mapOf("component" to name?.flattenToShortString()))
            }

            override fun onServiceDisconnected(name: ComponentName?) {
                // Процес Auth помер (наприклад, його вбила система). Зв'язок відновиться сам.
                serviceMessenger = null
                IpcEventBus.emit("messenger_disconnected", mapOf("reason" to "процес сервісу завершився"))
            }
        }
        val intent = Intent().setComponent(ComponentName(target, IpcContract.MESSENGER_SERVICE))
        bind(intent, connection, result) { messengerConnection = it }
    }

    private fun askWhoIsLoggedIn(result: MethodChannel.Result) {
        val target = serviceMessenger ?: return result.error("NOT_CONNECTED", "Спершу підключіться до сервісу", null)
        val id = nextRequestId.getAndIncrement()
        val msg = Message.obtain(null, IpcContract.MSG_WHO_IS_LOGGED_IN).apply {
            data = Bundle().apply { putInt(IpcContract.KEY_ID, id) }
            replyTo = replyMessenger // куди відповідати
        }
        pendingReplies[id] = result
        try {
            target.send(msg)
        } catch (e: RemoteException) {
            pendingReplies.remove(id)
            return result.error("REMOTE", e.toString(), null)
        }
        main.postDelayed({
            pendingReplies.remove(id)?.error("TIMEOUT", "Auth не відповів за 5 с", null)
        }, 5000)
    }

    private fun disconnectMessenger() {
        messengerConnection?.let { runCatching { context.unbindService(it) } }
        messengerConnection = null
        serviceMessenger = null
    }

    // ───────────────────────── AIDL ─────────────────────────

    private fun connectAidl(target: String, result: MethodChannel.Result) {
        if (aidl != null) return result.success(true)
        val connection = object : ServiceConnection {
            override fun onServiceConnected(name: ComponentName?, service: IBinder?) {
                // asInterface: у тому ж процесі поверне сам об'єкт, в іншому — Proxy через Binder.
                val remote = IIpcService.Stub.asInterface(service ?: return)
                aidl = remote
                io.execute {
                    runCatching { remote.registerCallback(aidlCallback) }
                    IpcEventBus.emit("aidl_connected", mapOf("authPid" to runCatching { remote.getPid() }.getOrNull()))
                }
            }

            override fun onServiceDisconnected(name: ComponentName?) {
                aidl = null
                IpcEventBus.emit("aidl_disconnected", mapOf("reason" to "процес сервісу завершився"))
            }
        }
        val intent = Intent().setComponent(ComponentName(target, IpcContract.AIDL_SERVICE))
        bind(intent, connection, result) { aidlConnection = it }
    }

    private fun disconnectAidl() {
        val remote = aidl
        if (remote != null) io.execute { runCatching { remote.unregisterCallback(aidlCallback) } }
        aidlConnection?.let { runCatching { context.unbindService(it) } }
        aidlConnection = null
        aidl = null
    }

    // ───────────────────────── спільне ─────────────────────────

    private fun bind(
        intent: Intent,
        connection: ServiceConnection,
        result: MethodChannel.Result,
        onBound: (ServiceConnection) -> Unit,
    ) {
        try {
            // Без <queries> на Android 11+ сервіс іншого застосунку «невидимий» і bind поверне false.
            // Без signature-permission отримаємо SecurityException.
            val ok = context.bindService(intent, connection, Context.BIND_AUTO_CREATE)
            if (ok) onBound(connection) else runCatching { context.unbindService(connection) }
            result.success(ok)
        } catch (e: SecurityException) {
            result.error("SECURITY", e.message, null)
        }
    }
}
