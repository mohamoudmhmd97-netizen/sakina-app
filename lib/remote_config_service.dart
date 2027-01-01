import 'package:firebase_remote_config/firebase_remote_config.dart';

class RemoteConfigService {
  static final FirebaseRemoteConfig _remoteConfig = FirebaseRemoteConfig.instance;

  static Future<void> init() async {
    await _remoteConfig.setConfigSettings(RemoteConfigSettings(
      fetchTimeout: const Duration(seconds: 10),
      // أثناء التجربة خليها دقيقة عشان التغييرات تظهر بسرعة
      minimumFetchInterval: const Duration(minutes: 1),
    ));

    // القيم الافتراضية لو مفيش إنترنت أو لسه مضفتش قيم في Firebase
    await _remoteConfig.setDefaults(<String, dynamic>{
      'app_announcement': '',
      'is_maintenance': false,
      'latest_version': '1.0.0',
      'welcome_message': 'أهلاً بك في سكينة',
    });

    try {
      await _remoteConfig.fetchAndActivate();
    } catch (_) {
      // في حالة عدم وجود اتصال، يشتغل التطبيق بالقيم الافتراضية بدون Crash
    }
  }

  static String get announcement => _remoteConfig.getString('app_announcement');
  static bool get isMaintenance => _remoteConfig.getBool('is_maintenance');
  static String get latestVersion => _remoteConfig.getString('latest_version');
  static String get welcomeMessage => _remoteConfig.getString('welcome_message');
}
