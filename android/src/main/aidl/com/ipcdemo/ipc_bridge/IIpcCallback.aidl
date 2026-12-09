// Push від Auth до клієнтів. oneway: Auth не чекає відповіді.
package com.ipcdemo.ipc_bridge;

oneway interface IIpcCallback {
    void onEvent(String message);
}
