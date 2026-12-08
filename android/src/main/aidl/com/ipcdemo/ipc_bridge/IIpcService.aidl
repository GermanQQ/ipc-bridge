// Контракт сервісу Auth. З цього файлу Android Gradle Plugin генерує Java-інтерфейс
// IIpcService зі Stub (сервер, Auth) і Proxy (клієнт, Shop). Файл має бути однаковим в обох застосунках.
package com.ipcdemo.ipc_bridge;

import com.ipcdemo.ipc_bridge.IIpcCallback;

interface IIpcService {
    /** PID процесу Auth: наочно видно, що виклик пішов в інший процес. */
    int getPid();

    /** Токен доступу для застосунку-клієнта або null, якщо в Auth ніхто не залогінений. */
    String getToken(String clientApp);

    /** Підписка на події сесії: "login:<акаунт>" і "logout". */
    void registerCallback(IIpcCallback cb);
    void unregisterCallback(IIpcCallback cb);
}
