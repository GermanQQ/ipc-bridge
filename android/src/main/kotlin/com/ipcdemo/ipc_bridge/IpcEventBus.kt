package com.ipcdemo.ipc_bridge

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

/**
 * Міст «native → Dart». BroadcastReceiver і Service створює система, а не наш плагін,
 * тому їм потрібна статична точка, куди скласти подію.
 * Якщо Flutter ще не слухає (застосунок тільки стартує), події буферизуються.
 */
object IpcEventBus : EventChannel.StreamHandler {
    private val main = Handler(Looper.getMainLooper())
    private var sink: EventChannel.EventSink? = null
    private val buffer = ArrayList<Map<String, Any?>>()

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
        buffer.forEach { events?.success(it) }
        buffer.clear()
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    /** Можна викликати з будь-якого потоку: доставка завжди на main thread. */
    fun emit(type: String, data: Map<String, Any?> = emptyMap()) {
        val payload = HashMap<String, Any?>(data).apply { put("type", type) }
        main.post {
            val s = sink
            if (s != null) s.success(payload) else buffer.add(payload)
        }
    }
}
