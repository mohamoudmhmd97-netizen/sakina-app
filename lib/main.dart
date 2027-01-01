// lib/main.dart
import 'package:flutter/material.dart';
import 'package:sakina_app/app/app.dart';
import 'package:sakina_app/app/app_bootstrap.dart';
import 'package:sakina_app/remote_config_service.dart';

Future<void> main() async {
  await AppBootstrap.initialize();
  await RemoteConfigService.init();
  runApp(const SakinaApp());
}
