package com.ipcdemo.ipc_bridge

import android.content.Context
import android.os.Process
import com.ipcdemo.ipc_bridge.client.AidlClient
import com.ipcdemo.ipc_bridge.client.AppLauncher
import com.ipcdemo.ipc_bridge.client.MessengerClient
import com.ipcdemo.ipc_bridge.common.IpcContract
import com.ipcdemo.ipc_bridge.common.IpcEventBus
import com.ipcdemo.ipc_bridge.server.AidlService
import com.ipcdemo.ipc_bridge.server.SessionStore
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Вхідна точка плагіна: маршрутизує виклики з Dart (MethodChannel `ipc_bridge/methods`)
 * у відповідні класи. Сам плагін IPC не робить.
 *
 * Структура пакета:
 *  - common/  контракт і міст подій у Dart;
 *  - client/  те, що робить Shop: launch, broadcast, Messenger- і AIDL-клієнти;
 *  - server/  компоненти Auth, які система викликає з інших процесів, і сесія.
 */
class IpcBridgePlugin : FlutterPlugin, MethodChannel.MethodCallHandler {

    private lateinit var context: Context
    private lateinit var methods: MethodChannel
    private lateinit var events: EventChannel

    private lateinit var launcher: AppLauncher
    private lateinit var messenger: MessengerClient
    private lateinit var aidl: AidlClient

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        launcher = AppLauncher(context)
        messenger = MessengerClient(context)
        aidl = AidlClient(context)

        methods = MethodChannel(binding.binaryMessenger, "ipc_bridge/methods").also { it.setMethodCallHandler(this) }
        events = EventChannel(binding.binaryMessenger, "ipc_bridge/events").also { it.setStreamHandler(IpcEventBus) }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methods.setMethodCallHandler(null)
        events.setStreamHandler(null)
        messenger.disconnect()
        aidl.disconnect()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pid" -> result.success(Process.myPid())

            // ── Сесія (викликає тільки Auth). Зміни одразу пушимо підписаним клієнтам через AIDL. ──
            "sessionSet" -> {
                val account = call.require<String>("account")
                SessionStore.save(context, account, call.require("token"))
                result.success(AidlService.pushToClients(IpcContract.PUSH_LOGIN_PREFIX + account))
            }
            "sessionClear" -> {
                SessionStore.clear(context)
                result.success(AidlService.pushToClients(IpcContract.PUSH_LOGOUT))
            }
            "sessionGet" -> result.success(
                mapOf("account" to SessionStore.account(context), "token" to SessionStore.token(context))
            )

            // ── Відкрити інший застосунок / deep link ──
            "launchApp" -> result.success(launcher.launch(call.require("package")))
            "openUrl" -> result.success(launcher.openUrl(call.require("url")))
            "canOpenUrl" -> result.success(launcher.canOpenUrl(call.require("url")))

            // ── Broadcast (one-way) ──
            "sendLogoutBroadcast" -> {
                launcher.sendLogoutBroadcast(call.require("package"))
                result.success(null)
            }

            // ── Messenger (two-way) ──
            "messengerConnect" -> result.from(messenger.connect(call.require("package")))
            "messengerDisconnect" -> { messenger.disconnect(); result.success(null) }
            "messengerWhoIsLoggedIn" -> messenger.askWhoIsLoggedIn { result.from(it) }

            // ── AIDL (two-way + push) ──
            "aidlConnect" -> result.from(aidl.connect(call.require("package")))
            "aidlDisconnect" -> { aidl.disconnect(); result.success(null) }
            "aidlGetToken" -> aidl.getToken { result.from(it) }

            else -> result.notImplemented()
        }
    }
}

private fun <T> MethodCall.require(key: String): T =
    argument<T>(key) ?: throw IllegalArgumentException("Не передано аргумент «$key»")

/** Kotlin Result → відповідь у Dart: значення або PlatformException з кодом за типом помилки. */
private fun MethodChannel.Result.from(result: kotlin.Result<Any?>) {
    result
        .onSuccess { success(it) }
        .onFailure { e ->
            val code = when (e) {
                is SecurityException -> "SECURITY"
                is IllegalStateException -> "NOT_CONNECTED"
                is android.os.RemoteException -> "REMOTE"
                else -> "ERROR"
            }
            error(code, e.message ?: e.toString(), null)
        }
}
