import 'package:flutter/material.dart';

import 'app.dart';
import 'app_controller.dart';
import 'config.dart';
import 'services/api_client.dart';
import 'services/local_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = AppController(
    api: ApiClient(baseUrl: AppConfig.apiBaseUrl),
    store: LocalStore(),
  );
  await controller.initialize();
  runApp(DialectAssistantApp(controller: controller));
}
