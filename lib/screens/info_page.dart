import 'dart:async';

import 'package:flutter/material.dart';

import '../services/firestore_rest_service.dart';

class LegalTexts {
  // YAHAN APNA EMAIL YA WHATSAPP NUMBER LIKHO
  static const String supportContact =
      'EMAIL nileshmaurya2k3@gmail.com WHATSAPP 9026946281';

  static const String support =
      'Koi problem ho ya sawal ho, to humse sampark karo:\n\n$supportContact';

  static const String privacy = '''
This Privacy Policy explains what information RANZOWIN collects and how it is used.

1. Information we collect
- Full Name
- Username
- Mobile number
- Email address
- Date of birth
- Player UID
- Payment details where applicable
- Device information
- IP address
- Login information
- Tournament information
- Match history
- Tournament participation
- Ranking
- Score
- Gameplay statistics
- Coin balance
- Win/loss records
- Reward earnings
- Redemption history
- Device model
- Operating system
- App version
- Network information

For paid tournaments, we may collect transaction ID, payment status, payment amount, date/time, payment method, UPI ID and account holder name only for payouts.

RANZOWIN does not store debit card, credit card, UPI PIN, banking password or similar confidential payment credentials.

2. How we use it
- To run tournaments, allow joins and show results and leaderboards.
- To send tournament, room and announcement notifications.
- To keep the app secure and fix problems.

3. Who can see your information
- In-game name, wins and kills can be seen by other players on tournament pages and leaderboards.
- Game ID is visible only to you and app administrators.
- Email is not shown to other players.
- Game ID, mobile number, date of birth, UPI payout details and device identifier are visible only to you and app administrators.

4. Sharing
We do not sell your personal information.

5. Your choices
- Change in-game name and game ID from My Profile.
- Turn off notifications in phone settings.
- To delete your account and data, contact us through Support.

6. Age
This app is meant for users aged 18 years or above.

7. Changes
We may update this policy. The latest version is available in the app and website.

8. Contact
For policy questions, use the Support option.

Support:
EMAIL nileshmaurya2k3@gmail.com
WHATSAPP 9026946281
''';

  static const String terms = '''
Last updated: 15 November 2026

By using RANZOWIN you agree to these Terms and Conditions.

1. Eligibility
You must be 18 years or older to use this app. You are responsible for your account and for keeping your password safe.

2. Player Responsibility
- Every participant must maintain fair competition.
- Players shall not use hacks, cheats, scripts, modified game files or exploit bugs/glitches.
- Teaming with opponents, intentionally losing matches, sharing accounts, boosting rankings or abusing the message box is prohibited.

Violation may result in immediate suspension without prior warning.

3. Anti-Cheating Policy
RANZOWIN may use manual review, automated detection systems, video recordings or any other responsible method to detect cheating.

4. Tournaments
- Tournament details such as time, slots and prizes are set by the organisers and may be changed or cancelled.
- Room ID and password are shared only with joined players. Do not share them with others.
- Results are decided by the organisers and are final.

5. Prizes and fees
Any prize or fee for a tournament is shown in that tournament's details. The organisers decide how these work for each tournament.

6. No affiliation
RANZOWIN is not affiliated with, endorsed by or sponsored by Garena, Krafton or any other game publisher. Game names, logos and artwork belong to their respective owners.

7. Our responsibility
The app is provided "as is". We try to keep it working, but we do not promise that it will always be available or free of errors.

8. Ending your account
We may suspend or remove accounts that break these terms. You can ask us to delete your account at any time through Support.

9. Changes
We may update these terms from time to time. Using the app after a change means you accept the new terms.

10. Governing law
These terms are governed by the laws of India.

11. Contact
For any question, use the Support option in the app.
''';
}

class InfoPage extends StatefulWidget {
  final String title;
  final String body;

  const InfoPage({super.key, required this.title, required this.body});

  @override
  State<InfoPage> createState() => _InfoPageState();
}

class _InfoPageState extends State<InfoPage> {
  Timer? _refreshTimer;
  String? _terms;
  String? _privacy;
  bool _isSyncing = false;
  String? _syncError;

  bool get _isLegalPage =>
      widget.title == 'Privacy Policy' || widget.title == 'Terms & Conditions';

  @override
  void initState() {
    super.initState();
    if (_isLegalPage) {
      _loadLegalTexts();
      _refreshTimer = Timer.periodic(
        const Duration(seconds: 30),
        (_) => _loadLegalTexts(),
      );
    }
  }

  Future<void> _loadLegalTexts() async {
    if (_isSyncing) return;
    _isSyncing = true;
    try {
      final rest = FirestoreRestService();
      final document = await rest
          .getPublicDocument('config/legal')
          .timeout(const Duration(seconds: 12));
      final rawFields = document?['fields'];
      final fields = rawFields is Map
          ? rest.decodeFields(Map<String, dynamic>.from(rawFields))
          : const <String, dynamic>{};
      if (!mounted) return;
      setState(() {
        _terms = fields['terms'] is String ? fields['terms'] as String : null;
        _privacy = fields['privacy'] is String
            ? fields['privacy'] as String
            : null;
        _syncError = null;
      });
    } catch (error) {
      if (mounted) setState(() => _syncError = error.toString());
    } finally {
      _isSyncing = false;
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final body = widget.title == 'Privacy Policy'
        ? _privacy ?? widget.body
        : widget.title == 'Terms & Conditions'
        ? _terms ?? widget.body
        : widget.body;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.title,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.red,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_syncError != null) ...[
              TextButton.icon(
                onPressed: _isSyncing ? null : _loadLegalTexts,
                icon: const Icon(Icons.refresh),
                label: const Text('Policy update sync nahi hui. Retry karein.'),
              ),
              const SizedBox(height: 8),
            ],
            SelectableText(
              body.trim(),
              style: const TextStyle(fontSize: 15, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

// ===== FILE END =====
