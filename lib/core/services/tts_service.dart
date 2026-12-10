import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Abstraction over text-to-speech so [SessionController] can be tested
/// deterministically without platform TTS channels.
abstract interface class TtsService {
  /// Speaks [text] aloud. Returns `true` when speech started, or `false`
  /// if no TTS engine is available or speaking failed. Never throws.
  Future<bool> speak(String text);

  /// Immediately stops any in-progress utterance. Never throws.
  Future<void> stop();

  /// Releases underlying TTS resources. Never throws.
  Future<void> dispose();
}

/// Production [TtsService] backed by `flutter_tts`.
///
/// Configures transient audio ducking so background music dims softly rather
/// than pausing permanently, and degrades silently if no TTS engine exists.
class FlutterTtsService implements TtsService {
  /// Creates a [FlutterTtsService].
  FlutterTtsService([FlutterTts? tts]) : _tts = tts;

  FlutterTts? _tts;
  bool _initialized = false;
  bool _unavailable = false;

  Future<bool> _ensureInitialized() async {
    if (_unavailable) return false;
    if (_initialized) return true;
    try {
      final tts = _tts ??= FlutterTts();
      await tts.awaitSpeakCompletion(false);
      await tts.setSpeechRate(0.48);
      await tts.setPitch(1.0);
      await tts.setVolume(1.0);
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        await tts.setSharedInstance(true);
        await tts.setIosAudioCategory(
          IosTextToSpeechAudioCategory.playback,
          [
            IosTextToSpeechAudioCategoryOptions.duckOthers,
            IosTextToSpeechAudioCategoryOptions.mixWithOthers,
          ],
        );
      }
      _initialized = true;
      return true;
    } catch (_) {
      _unavailable = true;
      return false;
    }
  }

  @override
  Future<bool> speak(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return true;
    if (!await _ensureInitialized()) return false;
    try {
      final result = await _tts!.speak(trimmed);
      // flutter_tts returns 1 on success on Android/iOS/macOS.
      return result == 1 || result == true;
    } catch (_) {
      _unavailable = true;
      return false;
    }
  }

  @override
  Future<void> stop() async {
    if (_unavailable || !_initialized || _tts == null) return;
    try {
      await _tts!.stop();
    } catch (_) {
      // Ignore stop failures on unavailable engines.
    }
  }

  @override
  Future<void> dispose() async {
    await stop();
  }
}

/// Silent no-op [TtsService] used in tests or when TTS is stubbed.
class NoOpTtsService implements TtsService {
  /// Creates a [NoOpTtsService].
  const NoOpTtsService();

  @override
  Future<bool> speak(String text) async => true;

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}
}
