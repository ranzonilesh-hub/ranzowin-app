import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

const _androidApkUrl =
    'https://github.com/ranzonilesh-hub/ranzowin-app/releases/latest/download/Ranzowin-Android.apk';

class DownloadScreen extends StatelessWidget {
  const DownloadScreen({super.key});

  Future<void> _download(BuildContext context) async {
    final uri = Uri.parse(_androidApkUrl);
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('APK download link nahi khul paya.')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('APK download open error: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Download RANZOWIN')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Image.asset(
                        'assets/icon/icon.png',
                        width: 104,
                        height: 104,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'DOWNLOAD RANZOWIN',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Install the official Android app to register, join tournaments, and manage your wallet.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => _download(context),
                        icon: const Icon(Icons.download),
                        label: const Text('DOWNLOAD ANDROID APK'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => Navigator.pushNamedAndRemoveUntil(
                        context,
                        '/',
                        (_) => false,
                      ),
                      child: const Text('Back to RANZOWIN'),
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
