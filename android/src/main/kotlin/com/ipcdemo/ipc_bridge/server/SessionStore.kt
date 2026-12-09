package com.ipcdemo.ipc_bridge.server

import android.content.Context

/** Сесія Auth у приватних SharedPreferences: іншим застосункам доступна лише через IPC. */
object SessionStore {

    private const val PREFS = "auth_session"
    private const val KEY_ACCOUNT = "account"
    private const val KEY_TOKEN = "token"

    fun account(context: Context): String? = prefs(context).getString(KEY_ACCOUNT, null)

    fun token(context: Context): String? = prefs(context).getString(KEY_TOKEN, null)

    fun save(context: Context, account: String, token: String) =
        prefs(context).edit().putString(KEY_ACCOUNT, account).putString(KEY_TOKEN, token).apply()

    fun clear(context: Context) = prefs(context).edit().clear().apply()

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
}
