// lib/app/app_bootstrap.dart
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:sakina_app/core/notifications/notification_service.dart';

class AppBootstrap {
  AppBootstrap._();

  static Future<void> initialize() async {
    WidgetsFlutterBinding.ensureInitialized();
    await _initFirebaseOptional();
    await _initNotificationsOptional();
  }

  static Future<void> _initFirebaseOptional() async {
    try {
      await Firebase.initializeApp();
    } catch (e, stack) {
      debugPrint('Optional cloud initialization failed: $e');
      debugPrintStack(stackTrace: stack);
    }
  }

  static Future<void> _initNotificationsOptional() async {
    try {
      await NotificationService.instance.initNotification();
    } catch (e, stack) {
      debugPrint('Notification initialization failed: $e');
      debugPrintStack(stackTrace: stack);
    }
  }
}
