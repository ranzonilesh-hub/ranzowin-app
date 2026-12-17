class PaymentSettings {
  final String upiId;
  final String payeeName;
  final String qrImageUrl;

  const PaymentSettings({
    required this.upiId,
    required this.payeeName,
    required this.qrImageUrl,
  });

  static const defaults = PaymentSettings(
    upiId: PaymentConfig.upiId,
    payeeName: PaymentConfig.payeeName,
    qrImageUrl: '',
  );

  factory PaymentSettings.fromMap(Map<String, dynamic>? data) {
    final map = data ?? const <String, dynamic>{};
    final upiId = (map['upiId'] ?? '').toString().trim();
    final payeeName = (map['payeeName'] ?? '').toString().trim();
    final qrImageUrl = (map['qrImageUrl'] ?? map['qrUrl'] ?? '')
        .toString()
        .trim();

    return PaymentSettings(
      upiId: upiId.isEmpty ? defaults.upiId : upiId,
      payeeName: payeeName.isEmpty ? defaults.payeeName : payeeName,
      qrImageUrl: qrImageUrl,
    );
  }
}

class PaymentConfig {
  static const String upiId = 'nileshmaurya1m-1@oksbi';
  static const String payeeName =
      'RANZOWIN'; // Yahan apna ya app ka naam likhein
  static const int minDeposit = 10; // Minimum deposit amount
  static const int maxDeposit = 500; // Maximum deposit amount
  static const int coinsPerRupee = 1; // 1 Rupee mein kitne coins milenge

  static int depositBonus(int amount) {
    if (amount >= 500) return 50;
    if (amount >= 200) return 20;
    if (amount >= 100) return 10;
    if (amount >= 50) return 5;
    return 0;
  }

  static int depositCoins(int amount) {
    return amount * coinsPerRupee + depositBonus(amount);
  }
}
