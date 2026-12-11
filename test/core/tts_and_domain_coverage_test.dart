import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/services/tts_service.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/domain/services/routine_discovery_service.dart';

class _MockFlutterTts extends Mock implements FlutterTts {}

void main() {
  test('FlutterTtsService configures, speaks, stops, and handles errors silently',
      () async {
    final mockTts = _MockFlutterTts();
    when(() => mockTts.awaitSpeakCompletion(false)).thenAnswer((_) async => 1);
    when(() => mockTts.setSpeechRate(0.48)).thenAnswer((_) async => 1);
    when(() => mockTts.setPitch(1.0)).thenAnswer((_) async => 1);
    when(() => mockTts.setVolume(1.0)).thenAnswer((_) async => 1);
    when(() => mockTts.speak('Chin tuck')).thenAnswer((_) async => 1);
    when(() => mockTts.stop()).thenAnswer((_) async => 1);

    final service = FlutterTtsService(mockTts);
    expect(await service.speak('   '), isTrue);
    expect(await service.speak('Chin tuck'), isTrue);
    await service.stop();
    await service.dispose();
    verify(() => mockTts.speak('Chin tuck')).called(1);
    verify(() => mockTts.stop()).called(2);

    // Failure path returns false without throwing.
    final failingTts = _MockFlutterTts();
    when(() => failingTts.awaitSpeakCompletion(false))
        .thenThrow(Exception('No TTS engine'));
    final failingService = FlutterTtsService(failingTts);
    expect(await failingService.speak('Hello'), isFalse);
  });

  test('NoOpTtsService succeeds cleanly', () async {
    const noop = NoOpTtsService();
    expect(await noop.speak('Test'), isTrue);
    await noop.stop();
    await noop.dispose();
  });

  test('RoutineDiscoveryService.bestForTags and usageCounts cover all areas', () {
    const discovery = RoutineDiscoveryService();
    for (final area in BodyArea.values) {
      final tags = discovery.bestForTags(targetArea: area.name, level: 'gentle');
      expect(tags, contains('Gentle pace'));
      expect(tags.length, 3);
    }
    expect(
      discovery.bestForTags(targetArea: 'neck', level: 'moderate'),
      contains('Moderate pace'),
    );
    expect(
      discovery.bestForTags(targetArea: 'neck', level: 'active'),
      contains('Active pace'),
    );

    final now = DateTime(2026, 6, 10);
    final counts = discovery.usageCounts([
      SessionHistoryItem(routineId: 'r1', startedAt: now),
      SessionHistoryItem(routineId: 'r1', startedAt: now),
      SessionHistoryItem(routineId: null, startedAt: now),
    ]);
    expect(counts, {'r1': 2});
  });
}
