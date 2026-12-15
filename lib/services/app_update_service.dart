import 'package:cloud_firestore/cloud_firestore.dart';

import '../app_version.dart';

class AppUpdateConfig {
  final int latestBuild;
  final String latestVersion;
  final String title;
  final String message;
  final String downloadUrl;
  final bool forceUpdate;
  final int minSupportedBuild;

  const AppUpdateConfig({
    required this.latestBuild,
    required this.latestVersion,
    required this.title,
    required this.message,
    required this.downloadUrl,
    required this.forceUpdate,
    required this.minSupportedBuild,
  });

  factory AppUpdateConfig.fromMap(Map<String, dynamic>? data) {
    final map = data ?? const <String, dynamic>{};
    final rawUrl = (map['downloadUrl'] ?? '').toString().trim();
    final safeUrl =
        (rawUrl.startsWith('https://') || rawUrl.startsWith('http://'))
        ? rawUrl
        : kDefaultDownloadUrl;
    final rawTitle = (map['title'] ?? '').toString().trim();
    final rawMessage = (map['message'] ?? '').toString().trim();
    final rawVersion = (map['latestVersion'] ?? '').toString().trim();

    return AppUpdateConfig(
      latestBuild: (map['latestBuild'] as num?)?.toInt() ?? 0,
      latestVersion: rawVersion.isEmpty ? kAppVersion : rawVersion,
      title: rawTitle.isEmpty ? 'New App Update Available!' : rawTitle,
      message: rawMessage.isEmpty
          ? 'RANZOWIN ka naya version aa gaya hai. Behtar speed aur naye features ke liye abhi update karein.'
          : rawMessage,
      downloadUrl: safeUrl,
      forceUpdate: map['forceUpdate'] == true,
      minSupportedBuild: (map['minSupportedBuild'] as num?)?.toInt() ?? 0,
    );
  }

  bool isUpdateAvailable([int currentBuild = kAppBuildNumber]) {
    return latestBuild > currentBuild;
  }

  bool isForceRequired([int currentBuild = kAppBuildNumber]) {
    if (!isUpdateAvailable(currentBuild)) return false;
    return forceUpdate ||
        (minSupportedBuild > 0 && currentBuild < minSupportedBuild);
  }
}

class AppUpdateService {
  static Stream<AppUpdateConfig?> watchUpdateConfig() {
    return FirebaseFirestore.instance
        .collection('config')
        .doc('app_update')
        .snapshots()
        .map((snap) => snap.exists ? AppUpdateConfig.fromMap(snap.data()) : null);
  }
}
