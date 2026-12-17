import 'package:flutter_test/flutter_test.dart';

import 'package:arena_app/screens/payment_config.dart';

void main() {
  group('PaymentSettings', () {
    test('uses the shared payment config values', () {
      final settings = PaymentSettings.fromMap({
        'upiId': ' shop@upi ',
        'payeeName': ' Ranzowin ',
        'qrImageUrl': ' https://example.com/qr.png ',
      });

      expect(settings.upiId, 'shop@upi');
      expect(settings.payeeName, 'Ranzowin');
      expect(settings.qrImageUrl, 'https://example.com/qr.png');
    });

    test('supports legacy QR field and safe defaults', () {
      final legacy = PaymentSettings.fromMap({'qrUrl': 'https://example.com/qr'});
      final empty = PaymentSettings.fromMap(null);

      expect(legacy.qrImageUrl, 'https://example.com/qr');
      expect(legacy.upiId, PaymentSettings.defaults.upiId);
      expect(empty.upiId, PaymentSettings.defaults.upiId);
      expect(empty.payeeName, PaymentSettings.defaults.payeeName);
      expect(empty.qrImageUrl, isEmpty);
    });
  });
}
