package com.ipcdemo.ipc_bridge

import android.content.Context

/**
 * Сесія користувача, якою володіє Auth. Лежить у приватних SharedPreferences Auth:
 * інший застосунок прочитати їх напряму не може, тільки попросити через IPC.
 * Саме тому Shop ходить у Auth через Messenger / AIDL, а не читає файл.
 */
object SessionStore {
    private const val PREFS = "auth_session"

    private fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun account(ctx: Context): String? = prefs(ctx).getString("account", null)
    fun token(ctx: Context): String? = prefs(ctx).getString("token", null)

    fun set(ctx: Context, account: String, token: String) {
        prefs(ctx).edit().putString("account", account).putString("token", token).apply()
    }

    fun clear(ctx: Context) {
        prefs(ctx).edit().clear().apply()
    }
}
