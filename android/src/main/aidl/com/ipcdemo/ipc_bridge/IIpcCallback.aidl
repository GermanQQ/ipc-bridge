// Callback, через який сервер (Auth) сам повідомляє клієнтів (Shop) про зміну сесії.
// oneway: виклик не блокує Auth і не чекає відповіді.
package com.ipcdemo.ipc_bridge;

oneway interface IIpcCallback {
    void onEvent(String message);
}
