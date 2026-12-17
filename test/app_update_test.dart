import 'package:flutter_test/flutter_test.dart';

import 'package:arena_app/app_version.dart';
import 'package:arena_app/services/app_update_service.dart';

void main() {
  test('app version and build match the next release', () {
    expect(kAppVersion, '1.0.20');
    expect(kAppBuildNumber, 21);
  });

  test('configured build 21 updates the currently shipped build 20', () {
    final update = AppUpdateConfig.fromMap({
      'latestBuild': 21,
      'latestVersion': '1.0.20',
      'forceUpdate': true,
    });

    expect(update.isUpdateAvailable(20), isTrue);
    expect(update.isForceRequired(20), isTrue);
    expect(update.isUpdateAvailable(kAppBuildNumber), isFalse);
  });

  group('AppUpdateConfig', () {
    test('detects optional and forced updates by build number', () {
      final optional = AppUpdateConfig.fromMap({
        'latestBuild': 3,
        'latestVersion': '1.0.2',
        'forceUpdate': false,
        'minSupportedBuild': 2,
        'downloadUrl': 'https://ranzowin.web.app/download.html',
      });

      expect(optional.isUpdateAvailable(2), isTrue);
      expect(optional.isForceRequired(2), isFalse);
      expect(optional.isForceRequired(1), isTrue);
      expect(optional.isUpdateAvailable(3), isFalse);
    });

    test('forces update when forceUpdate flag is true', () {
      final forced = AppUpdateConfig.fromMap({
        'latestBuild': 4,
        'latestVersion': '1.0.3',
        'forceUpdate': true,
      });

      expect(forced.isUpdateAvailable(3), isTrue);
      expect(forced.isForceRequired(3), isTrue);
      expect(forced.downloadUrl, kDefaultDownloadUrl);
    });

    test('falls back safely when downloadUrl is invalid or missing', () {
      final cfg = AppUpdateConfig.fromMap({
        'latestBuild': 5,
        'downloadUrl': 'javascript:alert(1)',
      });

      expect(cfg.downloadUrl, kDefaultDownloadUrl);
      expect(cfg.title, isNotEmpty);
      expect(cfg.message, isNotEmpty);
    });
  });
}
