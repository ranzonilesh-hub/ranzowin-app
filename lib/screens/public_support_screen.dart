import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class PublicSupportScreen extends StatelessWidget {
  const PublicSupportScreen({super.key});

  Future<void> _openLink(BuildContext context, String value) async {
    try {
      final launched = await launchUrl(
        Uri.parse(value),
        mode: LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Support link nahi khul paya.')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Support link open error: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('RANZOWIN Support')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'How can we help?',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Tournament, payment, account, room credential ya technical problem ke liye support team se sampark karein.',
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: () => _openLink(
                        context,
                        'https://wa.me/919026946281?text=Hello%20RANZOWIN%20Support',
                      ),
                      icon: const Icon(Icons.chat),
                      label: const Text('WhatsApp Support'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () => _openLink(
                        context,
                        'mailto:nileshmaurya2k3@gmail.com?subject=RANZOWIN%20Support',
                      ),
                      icon: const Icon(Icons.email),
                      label: const Text('Email Support'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
