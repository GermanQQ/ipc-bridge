/// IPC між застосунками Auth і Shop.
///
/// * [IpcBridge] — виклики нативного коду (Broadcast, Messenger, AIDL, URL scheme, App Groups, Keychain);
/// * [IpcIds] — спільні ідентифікатори;
/// * [IpcEvent], [IpcEventType], [AuthPush] — події від native;
/// * [IpcLog] — журнал викликів для демо.
library;

export 'src/ipc_bridge_api.dart';
export 'src/ipc_event.dart';
export 'src/ipc_ids.dart';
export 'src/ipc_log.dart';
