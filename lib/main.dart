import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/audio.dart';
import 'core/storage.dart';
import 'core/providers.dart';
import 'platform/platform_services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = Store();
  await store.open();
  final platform = PlatformServices.create();
  try {
    await platform.notifications.init();
  } catch (e) {
    debugPrint('notifications init failed: $e');
  }
  if (!kIsWeb) await SandaliAudio.configureSession();

  runApp(ProviderScope(
    overrides: [
      storeProvider.overrideWithValue(store),
      platformProvider.overrideWithValue(platform),
    ],
    child: const SandaliApp(),
  ));
}
