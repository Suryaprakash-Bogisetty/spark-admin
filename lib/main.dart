import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spark_admin/app.dart';
import 'package:spark_admin/core/config.dart';
import 'package:spark_admin/core/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromEnvironment();
  final prefs = await SharedPreferences.getInstance();
  runApp(
    ProviderScope(
      overrides: [configProvider.overrideWithValue(config), prefsProvider.overrideWithValue(prefs)],
      child: const SparkAdminApp(),
    ),
  );
}
