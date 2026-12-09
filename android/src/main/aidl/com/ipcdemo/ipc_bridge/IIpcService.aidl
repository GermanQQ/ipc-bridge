// Контракт сервісу Auth. Gradle генерує з нього Stub (Auth) і Proxy (Shop).
package com.ipcdemo.ipc_bridge;

import com.ipcdemo.ipc_bridge.IIpcCallback;

interface IIpcService {
    int getPid();

    /** null, якщо в Auth ніхто не залогінений. */
    String getToken(String clientApp);

    /** Події "login:<акаунт>" і "logout". */
    void registerCallback(IIpcCallback cb);
    void unregisterCallback(IIpcCallback cb);
}
