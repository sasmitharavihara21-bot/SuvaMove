import 'dart:async';
import 'dart:ui';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/app/suva_move_app.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/utils/app_logger.dart';
import 'package:suvamove/firebase_options.dart';

Future<void> main() async {
  await runZonedGuarded(
    () async {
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

      if (kReleaseMode) {
        ErrorWidget.builder = (details) => const _BuildErrorFallback();
      }

      try {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      } catch (error, stackTrace) {
        AppLogger.error('Firebase initialization failed', error, stackTrace);
        runApp(const _FirebaseInitErrorApp());
        return;
      }

      runApp(const ProviderScope(child: SuvaMoveApp()));
    },
    (error, stack) {
      AppLogger.error('Uncaught zoned error', error, stack);
    },
  );
}

class _BuildErrorFallback extends StatelessWidget {
  const _BuildErrorFallback();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: SuvaTheme.sand,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Semantics(
            label: 'Display error',
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: const [
                Icon(Icons.info_outline, size: 40, color: SuvaTheme.coral),
                SizedBox(height: 10),
                Text(
                  'Something could not be displayed.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: SuvaTheme.navy,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FirebaseInitErrorApp extends StatelessWidget {
  const _FirebaseInitErrorApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SuvaMove',
      debugShowCheckedModeBanner: false,
      theme: SuvaTheme.light(),
      darkTheme: SuvaTheme.dark(),
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Semantics(
                label: 'Startup error',
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.cloud_off_rounded,
                      size: 56,
                      color: SuvaTheme.coral,
                    ),
                    SizedBox(height: 16),
                    Text(
                      'Unable to start SuvaMove',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'We could not connect to app services. Please check your configuration and restart the app.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
