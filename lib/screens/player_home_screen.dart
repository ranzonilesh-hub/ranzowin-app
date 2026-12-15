import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_version.dart';
import '../services/app_update_service.dart';
import 'home_tab.dart';
import 'player_profile_screen.dart';
import 'rank_tab.dart';

class PlayerHomeScreen extends StatefulWidget {
  const PlayerHomeScreen({super.key});

  @override
  State<PlayerHomeScreen> createState() => _PlayerHomeScreenState();
}

class _PlayerHomeScreenState extends State<PlayerHomeScreen> {
  int index = 0;
  final List<bool> _visited = [true, false, false];
  StreamSubscription<AppUpdateConfig?>? _updateSub;
  AppUpdateConfig? _availableUpdate;
  int? _promptedBuild;
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    _updateSub = AppUpdateService.watchUpdateConfig().listen(
      _onUpdateConfig,
      onError: (_) {},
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

    final prev = _availableUpdate;
    final changed = prev == null ||
        prev.latestBuild != config.latestBuild ||
        prev.latestVersion != config.latestVersion ||
        prev.title != config.title ||
        prev.message != config.message ||
        prev.downloadUrl != config.downloadUrl ||
        prev.forceUpdate != config.forceUpdate ||
        prev.minSupportedBuild != config.minSupportedBuild;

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
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Download link open error: $e')),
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
        builder: (ctx) => PopScope(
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
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Baad mein'),
                ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                ),
                onPressed: () {
                  _openUpdateLink(config.downloadUrl);
                  if (!forced) Navigator.pop(ctx);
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

  void setTab(int i) => setState(() {
        index = i;
        if (i >= 0 && i < _visited.length) {
          _visited[i] = true;
        }
      });

  Widget navItem(IconData icon, String label, int i) {
    final selected = index == i;
    final color = selected ? const Color(0xFFF59E0B) : const Color(0xFF94A3B8);

    return InkWell(
      onTap: () => setTab(i),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: color,
                fontWeight: selected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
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
                  onPressed: () => _openUpdateLink(update.downloadUrl),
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
    final bodyTabs = IndexedStack(
      index: index,
      children: [
        HomeTab(onOpenTab: setTab),
        _visited[1] ? const RankTab() : const SizedBox.shrink(),
        _visited[2] ? const PlayerProfileScreen() : const SizedBox.shrink(),
      ],
    );
    return Scaffold(
      body: Column(
        children: [
          if (update != null) _updateBanner(update),
          Expanded(
            child: update != null
                ? MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    child: bodyTabs,
                  )
                : bodyTabs,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => setTab(0),
        backgroundColor: const Color(0xFFDC2626),
        foregroundColor: Colors.white,
        shape: const CircleBorder(),
        elevation: 4,
        child: const Icon(Icons.home, size: 30),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 8,
        height: 68,
        padding: EdgeInsets.zero,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            navItem(Icons.leaderboard, 'Rank', 1),
            const SizedBox(width: 56),
            navItem(Icons.person, 'Profile', 2),
          ],
        ),
      ),
    );
  }
}

// ===== FILE END =====
