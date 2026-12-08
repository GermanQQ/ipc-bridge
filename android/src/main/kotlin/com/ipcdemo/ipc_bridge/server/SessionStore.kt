package com.ipcdemo.ipc_bridge.server

import android.content.Context

/**
 * Сесія користувача, якою володіє Auth.
 *
 * Лежить у приватних SharedPreferences Auth: інший застосунок прочитати їх напряму не може
 * (пісочниця Android), тільки попросити через IPC. Саме тому Shop ходить у Auth через Messenger / AIDL.
 */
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
