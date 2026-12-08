import 'package:flutter_test/flutter_test.dart';
import 'package:ipc_bridge/ipc_bridge.dart';

void main() {
  group('AuthPush.parse', () {
    test('login несе назву акаунта', () {
      final push = AuthPush.parse('login:olena@company.demo');
      expect(push, isA<AuthPushLogin>());
      expect((push! as AuthPushLogin).account, 'olena@company.demo');
    });

    test('logout', () => expect(AuthPush.parse('logout'), isA<AuthPushLogout>()));

    test('невідоме повідомлення і null ігноруються', () {
      expect(AuthPush.parse('hello'), isNull);
      expect(AuthPush.parse(null), isNull);
    });
  });

  test('IpcLog: нові записи зверху і обмеження розміру', () {
    final log = IpcLog(capacity: 2)
      ..add(IpcLogKind.outgoing, 'a')
      ..add(IpcLogKind.incoming, 'b')
      ..add(IpcLogKind.error, 'c');
    expect(log.value.map((e) => e.text), ['c', 'b']);
  });
}
