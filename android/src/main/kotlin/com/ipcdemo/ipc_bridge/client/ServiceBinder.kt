package com.ipcdemo.ipc_bridge.client

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection

/**
 * bindService до сервісу іншого застосунку. Спільний крок для Messenger і AIDL.
 *
 * Що може піти не так:
 *  - немає <queries> у маніфесті (Android 11+): сервіс «невидимий», bindService поверне false;
 *  - немає signature-дозволу: SecurityException.
 */
internal object ServiceBinder {

    /** @return Result.success(true), якщо система прийняла запит на підключення. */
    fun bind(context: Context, target: String, serviceClass: String, connection: ServiceConnection): Result<Boolean> =
        runCatching {
            val intent = Intent().setComponent(ComponentName(target, serviceClass))
            val ok = context.bindService(intent, connection, Context.BIND_AUTO_CREATE)
            if (!ok) runCatching { context.unbindService(connection) }
            ok
        }

    fun unbind(context: Context, connection: ServiceConnection?) {
        connection?.let { runCatching { context.unbindService(it) } }
    }
}
