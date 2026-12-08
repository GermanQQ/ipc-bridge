package com.ipcdemo.ipc_bridge.client

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Process
import com.ipcdemo.ipc_bridge.common.IpcContract

/**
 * Найпростіші види IPC на Android: відкрити інший застосунок і надіслати broadcast.
 */
internal class AppLauncher(private val context: Context) {

    /** Запустити застосунок за назвою пакета. Без <queries><package/></queries> на Android 11+ поверне false. */
    fun launch(packageName: String): Boolean {
        val intent = context.packageManager.getLaunchIntentForPackage(packageName) ?: return false
        context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        return true
    }

    /** Відкрити deep link, наприклад authdemo://login?callback=shopdemo://auth. */
    fun openUrl(url: String): Boolean = try {
        context.startActivity(viewIntent(url).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (e: ActivityNotFoundException) {
        false
    }

    /** Чи є застосунок, що обробляє цей URL (теж потребує <queries> з потрібною схемою). */
    fun canOpenUrl(url: String): Boolean = viewIntent(url).resolveActivity(context.packageManager) != null

    /**
     * ONE-WAY: «вийти всюди». Відповіді немає, ми навіть не знаємо, чи хтось отримав broadcast.
     *
     * setPackage робить broadcast явним: неявні broadcast-и до receiver-ів з маніфесту
     * заборонені з Android 8 (background execution limits).
     */
    fun sendLogoutBroadcast(targetPackage: String) {
        val intent = Intent(IpcContract.ACTION_LOGOUT).apply {
            setPackage(targetPackage)
            putExtra(IpcContract.EXTRA_SENDER, context.packageName)
            putExtra(IpcContract.EXTRA_PID, Process.myPid())
        }
        context.sendBroadcast(intent)
    }

    private fun viewIntent(url: String) = Intent(Intent.ACTION_VIEW, Uri.parse(url))
}
