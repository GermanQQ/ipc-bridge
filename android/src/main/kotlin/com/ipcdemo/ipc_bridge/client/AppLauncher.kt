package com.ipcdemo.ipc_bridge.client

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import com.ipcdemo.ipc_bridge.common.IpcContract

/** Відкрити інший застосунок і надіслати broadcast. */
internal class AppLauncher(private val context: Context) {

    /** Без <queries><package/> на Android 11+ поверне false. */
    fun launch(packageName: String): Boolean {
        val intent = context.packageManager.getLaunchIntentForPackage(packageName) ?: return false
        context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        return true
    }

    fun openUrl(url: String): Boolean = try {
        context.startActivity(viewIntent(url).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (e: ActivityNotFoundException) {
        false
    }

    /** Потребує <queries> зі схемою. */
    fun canOpenUrl(url: String): Boolean = viewIntent(url).resolveActivity(context.packageManager) != null

    /** В один бік, без відповіді. setPackage обов'язковий: неявні broadcast-и з Android 8 не доставляються. */
    fun sendLogoutBroadcast(targetPackage: String) {
        val intent = Intent(IpcContract.ACTION_LOGOUT).apply {
            setPackage(targetPackage)
            putExtra(IpcContract.EXTRA_SENDER, context.packageName)
        }
        context.sendBroadcast(intent)
    }

    private fun viewIntent(url: String) = Intent(Intent.ACTION_VIEW, Uri.parse(url))
}
