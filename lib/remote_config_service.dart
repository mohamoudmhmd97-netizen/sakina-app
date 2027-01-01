import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';

class RemoteConfigService {
  static FirebaseRemoteConfig? _remoteConfig;
  static bool _initialized = false;

  static Future<void> init() async {
    try {
      final rc = FirebaseRemoteConfig.instance;
      await rc.setConfigSettings(RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 10),
        minimumFetchInterval: const Duration(minutes: 1),
      ));

      await rc.setDefaults(<String, dynamic>{
        'app_announcement': '',
        'is_maintenance': false,
        'latest_version': '1.0.0',
        'welcome_message': 'أهلاً بك في سكينة',
      });

      _remoteConfig = rc;
      _initialized = true;

      await rc.fetchAndActivate();
    } catch (e) {
      debugPrint('RemoteConfig skipped: $e');
    }
  }

  static String get announcement =>
      _initialized ? (_remoteConfig?.getString('app_announcement') ?? '') : '';

  static bool get isMaintenance =>
      _initialized ? (_remoteConfig?.getBool('is_maintenance') ?? false) : false;

  static String get latestVersion =>
      _initialized ? (_remoteConfig?.getString('latest_version') ?? '1.0.0') : '1.0.0';

  static String get welcomeMessage =>
      _initialized ? (_remoteConfig?.getString('welcome_message') ?? 'أهلاً بك في سكينة') : 'أهلاً بك في سكينة';
}
