import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_version.dart';
import '../services/app_update_service.dart';

class AppUpdateGate extends StatefulWidget {
  final Widget child;

  const AppUpdateGate({super.key, required this.child});

  @override
  State<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends State<AppUpdateGate> {
  StreamSubscription<AppUpdateConfig?>? _updateSub;
  AppUpdateConfig? _availableUpdate;
  int? _promptedBuild;
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    _updateSub = AppUpdateService.watchUpdateConfig().listen(
      _onUpdateConfig,
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('App update config stream failed: $error\n$stackTrace');
        if (mounted) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(
              content: Text('Update check failed. Check your connection.'),
            ),
          );
        }
      },
    );
  }

  @override
  void dispose() {
    _updateSub?.cancel();
    super.dispose();
  }

  void _onUpdateConfig(AppUpdateConfig? config) {
    if (!mounted) return;
    if (config == null || !config.isUpdateAvailable(kAppBuildNumber)) {
      if (_availableUpdate != null) {
        setState(() => _availableUpdate = null);
      }
      return;
    }

    final previous = _availableUpdate;
    final changed =
        previous == null ||
        previous.latestBuild != config.latestBuild ||
        previous.latestVersion != config.latestVersion ||
        previous.title != config.title ||
        previous.message != config.message ||
        previous.downloadUrl != config.downloadUrl ||
        previous.forceUpdate != config.forceUpdate ||
        previous.minSupportedBuild != config.minSupportedBuild;

    if (changed) {
      setState(() => _availableUpdate = config);
    }

    if (!_dialogOpen &&
        (_promptedBuild != config.latestBuild ||
            config.isForceRequired(kAppBuildNumber))) {
      _promptedBuild = config.latestBuild;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_dialogOpen) {
          _showUpdateDialog(config);
        }
      });
    }
  }

  Future<void> _openUpdateLink(String url) async {
    try {
      final opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the download link.')),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Download link open error: $error')),
      );
    }
  }

  Future<void> _showUpdateDialog(AppUpdateConfig config) async {
    if (_dialogOpen || !mounted) return;
    _dialogOpen = true;
    final forced = config.isForceRequired(kAppBuildNumber);
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: !forced,
        builder: (dialogContext) => PopScope(
          canPop: !forced,
          child: AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.system_update, color: Colors.amber),
                const SizedBox(width: 8),
                Expanded(child: Text(config.title)),
              ],
            ),
            content: Text(
              'New Version: v${config.latestVersion}\n\n${config.message}',
            ),
            actions: [
              if (!forced)
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Baad mein'),
                ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                ),
                onPressed: () {
                  unawaited(_openUpdateLink(config.downloadUrl));
                  if (!forced) Navigator.pop(dialogContext);
                },
                icon: const Icon(Icons.download),
                label: const Text('UPDATE NOW'),
              ),
            ],
          ),
        ),
      );
    } finally {
      _dialogOpen = false;
    }
  }

  Widget _updateBanner(AppUpdateConfig update) {
    return Material(
      color: const Color(0xFF991B1B),
      child: SafeArea(
        bottom: false,
        child: InkWell(
          onTap: () => _showUpdateDialog(update),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                const Icon(Icons.system_update, color: Colors.amber, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'App Update v${update.latestVersion} available! Tap to update.',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    backgroundColor: Colors.amber,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () =>
                      unawaited(_openUpdateLink(update.downloadUrl)),
                  child: const Text(
                    'UPDATE',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final update = _availableUpdate;
    return Column(
      children: [
        if (update != null) _updateBanner(update),
        Expanded(
          child: update == null
              ? widget.child
              : MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: widget.child,
                ),
        ),
      ],
    );
  }
}
