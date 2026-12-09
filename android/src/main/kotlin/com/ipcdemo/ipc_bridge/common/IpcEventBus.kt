package com.ipcdemo.ipc_bridge.common

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

/**
 * Події native → Dart (EventChannel `ipc_bridge/events`).
 * Статичний, бо Service і Receiver створює система. До підписки Dart події буферизуються.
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

    /** З будь-якого потоку; у Dart іде з main. */
    fun emit(type: String, data: Map<String, Any?> = emptyMap()) {
        val payload = HashMap<String, Any?>(data).apply { put("type", type) }
        main.post { sink?.success(payload) ?: buffer.add(payload) }
    }
}
