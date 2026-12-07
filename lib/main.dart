import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/app/suva_move_app.dart';
import 'package:suvamove/core/utils/app_logger.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (details) {
    AppLogger.error(
      'Uncaught Flutter framework error',
      details.exception,
      details.stack,
    );
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    AppLogger.error('Uncaught platform error', error, stack);
    return true;
  };

  // TODO(firebase): Initialize Firebase with `await Firebase.initializeApp()`
  // once Firebase configuration options are added in a later task.

  runApp(const ProviderScope(child: SuvaMoveApp()));
}
