import 'package:flutter/material.dart';
import 'package:path_drawing/path_drawing.dart';
import 'package:suvamove/domain/models/body_enums.dart';

/// Orientation of the interactive [SuvaBodyMap].
enum BodyView {
  /// Anterior (front) view.
  front,

  /// Posterior (back) view.
  back,
}

/// Interactive hit-area definition within the 220x342 body-map coordinate space.
class BodyZoneHitArea {
  /// Creates a [BodyZoneHitArea].
  const BodyZoneHitArea({
    required this.zone,
    required this.semanticName,
    required this.path,
    required this.markerCenter,
  });

  /// Target domain [BodyMapZone].
  final BodyMapZone zone;

  /// Descriptive label for TalkBack (e.g. `"Left shoulder"`).
  final String semanticName;

  /// Hit-test path in the 220x342 coordinate space.
  final Path path;

  /// Center point for drawing the pain badge.
  final Offset markerCenter;
}

/// Vector paths and zone hit-areas in the fixed 220x342 coordinate space.
abstract final class BodyMapPaths {
  /// Fixed logical width of the body-map canvas.
  static const double canvasWidth = 220;

  /// Fixed logical height of the body-map canvas.
  static const double canvasHeight = 342;

  static final Matrix4 _mirrorMatrix = Matrix4.identity()
    ..setEntry(0, 0, -1.0)
    ..setEntry(0, 3, canvasWidth);

  static Path _mirroredPair(String rightHalfSvg) {
    final right = parseSvgPathData(rightHalfSvg);
    final left = right.transform(_mirrorMatrix.storage);
    return Path()
      ..addPath(right, Offset.zero)
      ..addPath(left, Offset.zero);
  }

  /// Full head silhouette path.
  static final Path head = _mirroredPair(
    'M110,3 C123,3 131,13 131,27 C131,39 125,47 119,52 L110,52 Z',
  );

  /// Full torso silhouette path.
  static final Path torso = _mirroredPair(
    'M110,50 L122,50 C122,60 124,66 136,70 C152,74 166,78 170,92 '
    'C171,102 164,110 160,120 C158,136 154,152 149,170 C147,182 153,194 155,206 '
    'L148,216 L110,216 Z',
  );

  /// Both arms silhouette path.
  static final Path arms = _mirroredPair(
    'M160,84 C172,82 181,92 181,106 C182,126 184,142 186,156 '
    'C189,174 194,192 197,210 C199,222 197,232 190,234 '
    'C184,234 183,226 182,218 C178,200 172,180 168,162 '
    'C165,146 163,130 160,112 Z',
  );

  /// Both legs silhouette path.
  static final Path legs = _mirroredPair(
    'M111,204 L154,208 C158,232 156,256 150,280 C146,292 148,302 146,314 '
    'C145,324 148,330 150,336 C150,339 140,340 128,340 '
    'C124,340 126,330 124,322 C122,306 118,296 116,284 '
    'C112,262 111,236 111,204 Z',
  );

  /// Front hair contour.
  static final Path hairFront = _mirroredPair(
    'M110,3 C123,3 131,12 131,24 C126,16 118,12 110,12 Z',
  );

  /// Back hair contour.
  static final Path hairBack = _mirroredPair(
    'M110,3 C123,3 131,13 131,27 C131,34 129,38 126,40 L110,34 Z',
  );

  /// Subtle mirrored muscle contour lines for the front view.
  static final List<Path> frontMuscleLines = [
    _mirroredPair('M112,98 C128,106 146,104 156,94'),
    _mirroredPair('M112,124 L124,124'),
    _mirroredPair('M112,140 L124,140'),
    _mirroredPair('M112,156 L124,156'),
    _mirroredPair('M128,232 C132,250 131,264 128,278'),
    parseSvgPathData('M110,78 L110,192'),
  ];

  /// Subtle mirrored muscle contour lines for the back view.
  static final List<Path> backMuscleLines = [
    _mirroredPair('M112,84 C124,86 140,92 148,106'),
    parseSvgPathData('M110,58 L110,206'),
    _mirroredPair('M114,200 C128,206 144,206 152,200'),
    _mirroredPair('M128,232 C132,250 131,264 128,278'),
  ];

  static Path _oval(double cx, double cy, double rx, double ry) {
    return Path()
      ..addOval(Rect.fromCenter(center: Offset(cx, cy), width: rx * 2, height: ry * 2));
  }

  /// Hit-areas exposed on the front body view.
  static final List<BodyZoneHitArea> frontZones = [
    BodyZoneHitArea(
      zone: BodyMapZone.neck,
      semanticName: 'Neck',
      path: _oval(110, 56, 22, 16),
      markerCenter: const Offset(110, 56),
    ),
    BodyZoneHitArea(
      zone: BodyMapZone.shoulders,
      semanticName: 'Left shoulder',
      path: _oval(66, 82, 24, 20),
      markerCenter: const Offset(66, 82),
    ),
    BodyZoneHitArea(
      zone: BodyMapZone.shoulders,
      semanticName: 'Right shoulder',
      path: _oval(154, 82, 24, 20),
      markerCenter: const Offset(154, 82),
    ),
    BodyZoneHitArea(
      zone: BodyMapZone.chest,
      semanticName: 'Chest',
      path: _oval(110, 102, 30, 20),
      markerCenter: const Offset(110, 102),
    ),
    BodyZoneHitArea(
      zone: BodyMapZone.hips,
      semanticName: 'Hips and abdomen',
      path: _oval(110, 178, 36, 26),
      markerCenter: const Offset(110, 178),
    ),
    BodyZoneHitArea(
      zone: BodyMapZone.wrists,
      semanticName: 'Left wrist',
      path: _oval(26, 214, 22, 22),
      markerCenter: const Offset(26, 214),
    ),
    BodyZoneHitArea(
      zone: BodyMapZone.wrists,
      semanticName: 'Right wrist',
      path: _oval(194, 214, 22, 22),
      markerCenter: const Offset(194, 214),
    ),
    BodyZoneHitArea(
      zone: BodyMapZone.knees,
      semanticName: 'Left knee',
      path: _oval(84, 272, 22, 22),
      markerCenter: const Offset(84, 272),
    ),
    BodyZoneHitArea(
      zone: BodyMapZone.knees,
      semanticName: 'Right knee',
      path: _oval(136, 272, 22, 22),
      markerCenter: const Offset(136, 272),
    ),
    BodyZoneHitArea(
      zone: BodyMapZone.ankles,
      semanticName: 'Left ankle',
      path: _oval(82, 324, 22, 20),
      markerCenter: const Offset(82, 324),
    ),
    BodyZoneHitArea(
      zone: BodyMapZone.ankles,
      semanticName: 'Right ankle',
      path: _oval(138, 324, 22, 20),
      markerCenter: const Offset(138, 324),
    ),
  ];

  /// Hit-areas exposed on the back body view.
  static final List<BodyZoneHitArea> backZones = [
    BodyZoneHitArea(
      zone: BodyMapZone.neck,
      semanticName: 'Neck',
      path: _oval(110, 56, 22, 16),
      markerCenter: const Offset(110, 56),
    ),
    BodyZoneHitArea(
      zone: BodyMapZone.shoulders,
      semanticName: 'Left shoulder',
      path: _oval(66, 82, 24, 20),
      markerCenter: const Offset(66, 82),
    ),
    BodyZoneHitArea(
      zone: BodyMapZone.shoulders,
      semanticName: 'Right shoulder',
      path: _oval(154, 82, 24, 20),
      markerCenter: const Offset(154, 82),
    ),
    BodyZoneHitArea(
      zone: BodyMapZone.upperBack,
      semanticName: 'Upper back',
      path: _oval(110, 108, 32, 22),
      markerCenter: const Offset(110, 108),
    ),
    BodyZoneHitArea(
      zone: BodyMapZone.lowerBack,
      semanticName: 'Lower back',
      path: _oval(110, 158, 32, 22),
      markerCenter: const Offset(110, 158),
    ),
    BodyZoneHitArea(
      zone: BodyMapZone.hips,
      semanticName: 'Hips',
      path: _oval(110, 198, 34, 20),
      markerCenter: const Offset(110, 198),
    ),
    BodyZoneHitArea(
      zone: BodyMapZone.wrists,
      semanticName: 'Left wrist',
      path: _oval(26, 214, 22, 22),
      markerCenter: const Offset(26, 214),
    ),
    BodyZoneHitArea(
      zone: BodyMapZone.wrists,
      semanticName: 'Right wrist',
      path: _oval(194, 214, 22, 22),
      markerCenter: const Offset(194, 214),
    ),
    BodyZoneHitArea(
      zone: BodyMapZone.legs,
      semanticName: 'Left leg',
      path: _oval(84, 246, 22, 24),
      markerCenter: const Offset(84, 246),
    ),
    BodyZoneHitArea(
      zone: BodyMapZone.legs,
      semanticName: 'Right leg',
      path: _oval(136, 246, 22, 24),
      markerCenter: const Offset(136, 246),
    ),
    BodyZoneHitArea(
      zone: BodyMapZone.knees,
      semanticName: 'Left knee',
      path: _oval(84, 282, 22, 20),
      markerCenter: const Offset(84, 282),
    ),
    BodyZoneHitArea(
      zone: BodyMapZone.knees,
      semanticName: 'Right knee',
      path: _oval(136, 282, 22, 20),
      markerCenter: const Offset(136, 282),
    ),
    BodyZoneHitArea(
      zone: BodyMapZone.ankles,
      semanticName: 'Left ankle',
      path: _oval(82, 324, 22, 20),
      markerCenter: const Offset(82, 324),
    ),
    BodyZoneHitArea(
      zone: BodyMapZone.ankles,
      semanticName: 'Right ankle',
      path: _oval(138, 324, 22, 20),
      markerCenter: const Offset(138, 324),
    ),
  ];

  /// Returns the hit-areas for [view].
  static List<BodyZoneHitArea> zonesFor(BodyView view) =>
      view == BodyView.front ? frontZones : backZones;
}
