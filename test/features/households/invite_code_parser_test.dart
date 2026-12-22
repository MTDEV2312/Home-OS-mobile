import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';

void main() {
  test(
    'extracts and normalizes invite code from raw text, web invite URLs, and rejects empty or invalid QR payloads',
    () {
      expect(extractInviteCode('norte123'), 'NORTE123');
      expect(extractInviteCode('  teran-8x2  '), 'TERAN-8X2');
      expect(
        extractInviteCode('https://homeos.mathiast.me/invite/norte123'),
        'NORTE123',
      );
      expect(
        extractInviteCode('https://homeos.mathiast.me/invite/TERAN-8X2/?ref=qr'),
        'TERAN-8X2',
      );
      expect(
        extractInviteCode('http://localhost:3000/invite/abc12345'),
        'ABC12345',
      );

      expect(extractInviteCode(null), isNull);
      expect(extractInviteCode(''), isNull);
      expect(extractInviteCode('   '), isNull);
      expect(extractInviteCode('https://example.com/other/path'), isNull);
      expect(extractInviteCode('https://homeos.mathiast.me/invite/'), isNull);
      expect(extractInviteCode('code with spaces'), isNull);
      expect(extractInviteCode('../etc/passwd'), isNull);
    },
  );
}
