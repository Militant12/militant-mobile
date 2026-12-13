import 'package:flutter_test/flutter_test.dart';
import 'package:militant/services/matrix_messaging_service.dart';

void main() {
  test('MatrixMessagingService isolates storage keys and db names deterministically per account', () {
    final k1 = MatrixMessagingService.deviceStorageKey('acct_1');
    final k2 = MatrixMessagingService.deviceStorageKey('acct_2');
    expect(k1, isNot(equals(k2)));
    expect(k1, equals(MatrixMessagingService.deviceStorageKey('acct_1')));

    final db1 = MatrixMessagingService.databaseFileName('https://api.example.org:42');
    final db2 = MatrixMessagingService.databaseFileName('https://api.example.org:99');
    expect(db1, isNot(equals(db2)));
    expect(db1.endsWith('.db'), isTrue);

    expect(
      MatrixMessagingService.mediaDirectoryName('user_1'),
      isNot(equals(MatrixMessagingService.mediaDirectoryName('user_2'))),
    );
  });
}
