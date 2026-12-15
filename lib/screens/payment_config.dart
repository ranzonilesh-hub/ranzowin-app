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
