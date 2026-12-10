import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:suvamove/core/services/haptics.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/theme/suva_tokens.dart';
import 'package:suvamove/core/widgets/suva_body_map/body_map_paths.dart';
import 'package:suvamove/domain/models/body_enums.dart';

/// Interactive front/back human body map painted in a 220x342 coordinate space
/// with pinch-to-zoom (1x–2.5x), pan, double-tap & button zoom reset,
/// Front/Back flip animation, optional zone labels, and long-press quick-log.
class SuvaBodyMap extends StatefulWidget {
  /// Creates a [SuvaBodyMap].
  const SuvaBodyMap({
    required this.view,
    required this.painByZone,
    required this.onZoneTap,
    this.onZoneLongPress,
    this.selectedZone,
    this.showLegend = true,
    this.showLabels,
    this.onToggleLabels,
    this.transformationController,
    this.focusNode,
    super.key,
  });

  /// Active body orientation.
  final BodyView view;

  /// Latest pain level (0-10) keyed by [BodyMapZone].
  final Map<BodyMapZone, int> painByZone;

  /// Currently selected zone, highlighted with an animated ring.
  final BodyMapZone? selectedZone;

  /// Callback invoked when the user taps a body zone or list item.
  final ValueChanged<BodyMapZone> onZoneTap;

  /// Optional callback invoked when the user long-presses a zone for quick-log.
  final ValueChanged<BodyMapZone>? onZoneLongPress;

  /// Whether to render the colour/number pain scale legend.
  final bool showLegend;

  /// Optional controlled flag for showing zone name labels next to markers.
  final bool? showLabels;

  /// Optional callback when the "Show labels" toggle is pressed.
  final VoidCallback? onToggleLabels;

  /// Optional external [TransformationController] for zoom/pan inspection.
  final TransformationController? transformationController;

  /// Optional [FocusNode] allowing external actions ("Log pain") to focus the map.
  final FocusNode? focusNode;

  @override
  State<SuvaBodyMap> createState() => _SuvaBodyMapState();
}

class _SuvaBodyMapState extends State<SuvaBodyMap>
    with TickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final AnimationController _popController;
  late final AnimationController _flipController;
  late final AnimationController _zoomResetController;

  TransformationController? _ownedZoomController;
  Animation<Matrix4>? _zoomResetAnimation;

  Set<BodyMapZone> _poppingZones = const {};
  bool _listView = false;
  bool _internalShowLabels = false;
  bool _isZoomed = false;
  int _pulseCycles = 0;

  Duration? _lastPointerUpStamp;
  Duration _currentPointerUpStamp = Duration.zero;
  Offset? _lastTapPosition;

  TransformationController get _zoomController =>
      widget.transformationController ?? _ownedZoomController!;

  bool get _effectiveShowLabels => widget.showLabels ?? _internalShowLabels;

  @override
  void initState() {
    super.initState();
    if (widget.transformationController == null) {
      _ownedZoomController = TransformationController();
    }
    _zoomController.addListener(_handleTransformChanged);
    _isZoomed = !_isIdentity(_zoomController.value);

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _pulseCycles++;
          if (_pulseCycles < 2 && mounted && widget.selectedZone != null) {
            _pulseController.reverse();
          }
        } else if (status == AnimationStatus.dismissed) {
          if (mounted && widget.selectedZone != null) {
            _pulseController.forward();
          }
        }
      });
    _popController = AnimationController(
      vsync: this,
      duration: SuvaTokens.standard.durationBase,
      value: 1.0,
    );
    _flipController = AnimationController(
      vsync: this,
      duration: SuvaTokens.standard.durationSlow,
      value: 1.0,
    );
    _zoomResetController = AnimationController(
      vsync: this,
      duration: SuvaTokens.standard.durationBase,
    )..addListener(() {
        final anim = _zoomResetAnimation;
        if (anim != null) {
          _zoomController.value = anim.value;
        }
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimations();
  }

  void _handleTransformChanged() {
    final zoomed = !_isIdentity(_zoomController.value);
    if (zoomed != _isZoomed && mounted) {
      setState(() => _isZoomed = zoomed);
    }
  }

  static bool _isIdentity(Matrix4 m) {
    final scale = m.getMaxScaleOnAxis();
    final tx = m.getTranslation().x.abs();
    final ty = m.getTranslation().y.abs();
    return (scale - 1.0).abs() < 0.01 && tx < 0.5 && ty < 0.5;
  }

  void _syncAnimations() {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (reducedMotion || widget.selectedZone == null) {
      if (_pulseController.isAnimating) {
        _pulseController.stop();
      }
      _pulseController.value = widget.selectedZone != null ? 1.0 : 0.5;
    } else if (!_pulseController.isAnimating && _pulseCycles < 2) {
      _pulseController.forward(from: 0);
    }
    if (reducedMotion) {
      _popController.value = 1.0;
      _flipController.value = 1.0;
      _poppingZones = const {};
    }
  }

  @override
  void didUpdateWidget(covariant SuvaBodyMap oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.transformationController != widget.transformationController) {
      (oldWidget.transformationController ?? _ownedZoomController)
          ?.removeListener(_handleTransformChanged);
      if (widget.transformationController == null &&
          _ownedZoomController == null) {
        _ownedZoomController = TransformationController();
      }
      _zoomController.addListener(_handleTransformChanged);
      _isZoomed = !_isIdentity(_zoomController.value);
    }

    if (oldWidget.selectedZone != widget.selectedZone) {
      _pulseCycles = 0;
      _pulseController.stop();
    }

    final reducedMotion = MediaQuery.disableAnimationsOf(context);

    if (oldWidget.view != widget.view) {
      if (reducedMotion) {
        _flipController.value = 1.0;
      } else {
        _flipController.forward(from: 0.0);
      }
    }

    final changed = <BodyMapZone>{};
    for (final entry in widget.painByZone.entries) {
      if (oldWidget.painByZone[entry.key] != entry.value) {
        changed.add(entry.key);
      }
    }
    if (changed.isNotEmpty) {
      if (reducedMotion) {
        _poppingZones = const {};
        _popController.value = 1.0;
      } else {
        _poppingZones = changed;
        _popController.forward(from: 0);
      }
    }
    _syncAnimations();
  }

  @override
  void dispose() {
    _zoomController.removeListener(_handleTransformChanged);
    _ownedZoomController?.dispose();
    _pulseController.dispose();
    _popController.dispose();
    _flipController.dispose();
    _zoomResetController.dispose();
    super.dispose();
  }

  void _resetZoom() {
    AppHaptics.selection();
    _zoomResetController.stop();
    if (MediaQuery.disableAnimationsOf(context)) {
      _zoomController.value = Matrix4.identity();
      return;
    }
    _zoomResetAnimation = Matrix4Tween(
      begin: _zoomController.value.clone(),
      end: Matrix4.identity(),
    ).animate(
      CurvedAnimation(
        parent: _zoomResetController,
        curve: SuvaTokens.of(context).curveStandard,
      ),
    );
    _zoomResetController.forward(from: 0);
  }

  void _toggleLabels() {
    AppHaptics.selection();
    if (widget.onToggleLabels != null) {
      widget.onToggleLabels!();
    } else {
      setState(() => _internalShowLabels = !_internalShowLabels);
    }
  }

  void _handleZoneTap(BodyMapZone zone) {
    AppHaptics.selection();
    widget.onZoneTap(zone);
  }

  void _handleZoneLongPress(BodyMapZone zone) {
    if (widget.onZoneLongPress == null) return;
    AppHaptics.success();
    widget.onZoneLongPress!(zone);
  }

  BodyMapZone? _hitTestCanvas(
    Offset localPosition,
    double width,
    double height,
    List<BodyZoneHitArea> zones,
  ) {
    if (width <= 0 || height <= 0) return null;
    final dx = localPosition.dx * BodyMapPaths.canvasWidth / width;
    final dy = localPosition.dy * BodyMapPaths.canvasHeight / height;
    final point = Offset(dx, dy);
    for (final hit in zones) {
      if (hit.path.contains(point)) {
        return hit.zone;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = SuvaTokens.of(context);
    final painColors =
        theme.extension<PainScaleColors>() ?? PainScaleColors.light;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final zones = BodyMapPaths.zonesFor(widget.view);
    final showLabels = _effectiveShowLabels;

    return Focus(
      focusNode: widget.focusNode,
      child: Semantics(
        label:
            'Interactive ${widget.view.name} body map with ${zones.length} selectable zones',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: tokens.spaceSm,
              runSpacing: tokens.spaceXs,
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (!_listView)
                  Semantics(
                    label: 'Show labels',
                    toggled: showLabels,
                    button: true,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: tokens.minTouchTarget,
                      ),
                      child: FilterChip(
                        label: const Text('Show labels'),
                        selected: showLabels,
                        onSelected: (_) => _toggleLabels(),
                      ),
                    ),
                  ),
                if (!_listView && _isZoomed)
                  TextButton.icon(
                    onPressed: _resetZoom,
                    icon: const Icon(Icons.zoom_out_map, size: 18),
                    label: const Text('Reset zoom'),
                  ),
                TextButton.icon(
                  onPressed: () => setState(() => _listView = !_listView),
                  icon: Icon(_listView ? Icons.accessibility_new : Icons.list),
                  label: Text(_listView ? 'Body view' : 'List view'),
                ),
              ],
            ),
            if (_listView)
              _AccessibleZoneList(
                zones: zones,
                painByZone: widget.painByZone,
                selectedZone: widget.selectedZone,
                painColors: painColors,
                onZoneTap: _handleZoneTap,
                onZoneLongPress: widget.onZoneLongPress != null
                    ? _handleZoneLongPress
                    : null,
              )
            else
              AspectRatio(
                aspectRatio:
                    BodyMapPaths.canvasWidth / BodyMapPaths.canvasHeight,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth;
                    final height = constraints.maxHeight;

                    return ClipRect(
                      child: InteractiveViewer(
                        transformationController: _zoomController,
                        minScale: 1.0,
                        maxScale: 2.5,
                        child: SizedBox(
                          width: width,
                          height: height,
                          child: Listener(
                            onPointerUp: (event) {
                              _currentPointerUpStamp = event.timeStamp;
                            },
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTapUp: (details) {
                                final stamp = _currentPointerUpStamp;
                                if (_isZoomed &&
                                    _lastPointerUpStamp != null &&
                                    _lastTapPosition != null &&
                                    (stamp - _lastPointerUpStamp!) <=
                                        const Duration(milliseconds: 300) &&
                                    (details.globalPosition - _lastTapPosition!)
                                            .distance <=
                                        24) {
                                  _lastPointerUpStamp = null;
                                  _lastTapPosition = null;
                                  _resetZoom();
                                  return;
                                }
                                _lastPointerUpStamp = stamp;
                                _lastTapPosition = details.globalPosition;

                                final hitZone = _hitTestCanvas(
                                  details.localPosition,
                                  width,
                                  height,
                                  zones,
                                );
                                if (hitZone != null) {
                                  _handleZoneTap(hitZone);
                                }
                              },
                              onLongPressStart: widget.onZoneLongPress == null
                                  ? null
                                  : (details) {
                                      final hitZone = _hitTestCanvas(
                                        details.localPosition,
                                        width,
                                        height,
                                        zones,
                                      );
                                      if (hitZone != null) {
                                        _handleZoneLongPress(hitZone);
                                      }
                                    },
                              child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Positioned.fill(
                                  child: AnimatedBuilder(
                                    animation: Listenable.merge([
                                      _pulseController,
                                      _popController,
                                      _flipController,
                                    ]),
                                    builder: (context, _) {
                                      final pulse = reducedMotion
                                          ? 0.5
                                          : _pulseController.value;
                                      final popValue = reducedMotion
                                          ? 1.0
                                          : Curves.easeOutBack.transform(
                                              _popController.value
                                                  .clamp(0.0, 1.0),
                                            );
                                      final flipProgress = reducedMotion
                                          ? 1.0
                                          : Curves.easeOutCubic.transform(
                                              _flipController.value
                                                  .clamp(0.0, 1.0),
                                            );
                                      final flipAngle =
                                          (1.0 - flipProgress) * (math.pi / 2);

                                      final painted = CustomPaint(
                                        painter: _BodyMapPainter(
                                          view: widget.view,
                                          zones: zones,
                                          painByZone: widget.painByZone,
                                          selectedZone: widget.selectedZone,
                                          painColors: painColors,
                                          pulse: pulse,
                                          poppingZones: _poppingZones,
                                          popScale: popValue,
                                        ),
                                      );

                                      if (flipAngle == 0) return painted;
                                      return Transform(
                                        alignment: Alignment.center,
                                        transform: Matrix4.identity()
                                          ..setEntry(3, 2, 0.0015)
                                          ..rotateY(flipAngle),
                                        child: painted,
                                      );
                                    },
                                  ),
                                ),
                                if (showLabels)
                                  ..._buildZoneLabels(
                                    zones: zones,
                                    width: width,
                                    height: height,
                                    theme: theme,
                                  ),
                                for (final hit in zones)
                                  _buildSemanticZoneNode(
                                    hit: hit,
                                    width: width,
                                    height: height,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (widget.showLegend) ...[
              SizedBox(height: tokens.spaceMd),
              _PainLegend(painColors: painColors),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _buildZoneLabels({
    required List<BodyZoneHitArea> zones,
    required double width,
    required double height,
    required ThemeData theme,
  }) {
    final seen = <BodyMapZone>{};
    final widgets = <Widget>[];

    for (final hit in zones) {
      if (!seen.add(hit.zone)) continue;
      final cx = (hit.markerCenter.dx / BodyMapPaths.canvasWidth) * width;
      final cy = (hit.markerCenter.dy / BodyMapPaths.canvasHeight) * height;
      final placeLeft = hit.markerCenter.dx > BodyMapPaths.canvasWidth * 0.58;

      widgets.add(
        Positioned(
          left: placeLeft ? null : (cx + 14).clamp(2.0, math.max(2.0, width - 64)),
          right: placeLeft
              ? (width - cx + 14).clamp(2.0, math.max(2.0, width - 64))
              : null,
          top: (cy - 10).clamp(2.0, math.max(2.0, height - 22)),
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: SuvaTheme.navy.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  hit.zone.label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return widgets;
  }

  Widget _buildSemanticZoneNode({
    required BodyZoneHitArea hit,
    required double width,
    required double height,
  }) {
    final pain = widget.painByZone[hit.zone];
    final left = (hit.markerCenter.dx / BodyMapPaths.canvasWidth) * width - 22;
    final top = (hit.markerCenter.dy / BodyMapPaths.canvasHeight) * height - 22;
    final statusText = pain != null ? 'pain $pain of 10' : 'no entry';

    return Positioned(
      left: left,
      top: top,
      width: 44,
      height: 44,
      child: Semantics(
        button: true,
        selected: widget.selectedZone == hit.zone,
        label: '${hit.semanticName}, $statusText',
        onTap: () => _handleZoneTap(hit.zone),
        onLongPress: widget.onZoneLongPress != null
            ? () => _handleZoneLongPress(hit.zone)
            : null,
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _BodyMapPainter extends CustomPainter {
  _BodyMapPainter({
    required this.view,
    required this.zones,
    required this.painByZone,
    required this.selectedZone,
    required this.painColors,
    required this.pulse,
    required this.poppingZones,
    required this.popScale,
  });

  final BodyView view;
  final List<BodyZoneHitArea> zones;
  final Map<BodyMapZone, int> painByZone;
  final BodyMapZone? selectedZone;
  final PainScaleColors painColors;
  final double pulse;
  final Set<BodyMapZone> poppingZones;
  final double popScale;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(
      size.width / BodyMapPaths.canvasWidth,
      size.height / BodyMapPaths.canvasHeight,
    );

    const bounds = Rect.fromLTWH(
      0,
      0,
      BodyMapPaths.canvasWidth,
      BodyMapPaths.canvasHeight,
    );
    final skinPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFD2B496), Color(0xFFEAD5BC), Color(0xFFD2B496)],
      ).createShader(bounds);

    final outlinePaint = Paint()
      ..color = const Color(0xFFC4A685)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    final bodyParts = [
      BodyMapPaths.legs,
      BodyMapPaths.arms,
      BodyMapPaths.torso,
      BodyMapPaths.head,
    ];
    for (final path in bodyParts) {
      canvas.drawPath(path, skinPaint);
      canvas.drawPath(path, outlinePaint);
    }

    final hairPaint = Paint()..color = const Color(0xFF4A3B30);
    canvas.drawPath(
      view == BodyView.front ? BodyMapPaths.hairFront : BodyMapPaths.hairBack,
      hairPaint,
    );

    final musclePaint = Paint()
      ..color = const Color(0xFFB9976F).withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    final lines = view == BodyView.front
        ? BodyMapPaths.frontMuscleLines
        : BodyMapPaths.backMuscleLines;
    for (final line in lines) {
      canvas.drawPath(line, musclePaint);
    }

    final drawnZones = <BodyMapZone>{};
    for (final hit in zones) {
      final isSelected = selectedZone == hit.zone;
      final pain = painByZone[hit.zone];

      if (isSelected) {
        final ringPaint = Paint()
          ..color = SuvaTheme.coral.withValues(alpha: 0.45 + 0.45 * pulse)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.0 + 1.5 * pulse;
        canvas.drawCircle(hit.markerCenter, 17, ringPaint);
      }

      if (pain != null && drawnZones.add(hit.zone)) {
        final fillColor = painColors.colorFor(pain);
        final fillPaint = Paint()..color = fillColor;
        final borderPaint = Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.0;

        final isPopping = poppingZones.contains(hit.zone);
        final markerScale = isPopping ? (0.4 + 0.6 * popScale) : 1.0;
        final markerRadius = 13.0 * markerScale;

        canvas.drawCircle(hit.markerCenter, markerRadius, fillPaint);
        canvas.drawCircle(hit.markerCenter, markerRadius, borderPaint);

        final isAmber = pain >= 4 && pain <= 6;
        final textPainter = TextPainter(
          text: TextSpan(
            text: pain.toString(),
            style: TextStyle(
              color: isAmber ? SuvaTheme.navy : Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();

        textPainter.paint(
          canvas,
          hit.markerCenter -
              Offset(textPainter.width / 2, textPainter.height / 2),
        );
      }
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BodyMapPainter oldDelegate) {
    return oldDelegate.view != view ||
        oldDelegate.painByZone != painByZone ||
        oldDelegate.selectedZone != selectedZone ||
        oldDelegate.pulse != pulse ||
        oldDelegate.popScale != popScale ||
        oldDelegate.poppingZones != poppingZones;
  }
}

class _AccessibleZoneList extends StatelessWidget {
  const _AccessibleZoneList({
    required this.zones,
    required this.painByZone,
    required this.selectedZone,
    required this.painColors,
    required this.onZoneTap,
    this.onZoneLongPress,
  });

  final List<BodyZoneHitArea> zones;
  final Map<BodyMapZone, int> painByZone;
  final BodyMapZone? selectedZone;
  final PainScaleColors painColors;
  final ValueChanged<BodyMapZone> onZoneTap;
  final ValueChanged<BodyMapZone>? onZoneLongPress;

  @override
  Widget build(BuildContext context) {
    final uniqueZones = <BodyMapZone>{};
    final items = <BodyZoneHitArea>[];
    for (final z in zones) {
      if (uniqueZones.add(z.zone)) {
        items.add(z);
      }
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final item = items[index];
        final pain = painByZone[item.zone];
        final selected = selectedZone == item.zone;
        return ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: selected
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context)
                      .colorScheme
                      .outline
                      .withValues(alpha: 0.4),
            ),
          ),
          title: Text(item.zone.label),
          trailing: pain != null
              ? Chip(
                  backgroundColor: painColors.colorFor(pain),
                  label: Text(
                    '$pain/10 · ${painColors.labelFor(pain)}',
                    style: TextStyle(
                      color: (pain >= 4 && pain <= 6)
                          ? SuvaTheme.navy
                          : Colors.white,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                )
              : const Text('No entry'),
          onTap: () => onZoneTap(item.zone),
          onLongPress: onZoneLongPress != null
              ? () => onZoneLongPress!(item.zone)
              : null,
        );
      },
    );
  }
}

class _PainLegend extends StatelessWidget {
  const _PainLegend({required this.painColors});

  final PainScaleColors painColors;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 6,
      alignment: WrapAlignment.center,
      children: [
        _LegendItem(color: painColors.mild, label: '0–3 Mild'),
        _LegendItem(color: painColors.moderate, label: '4–6 Moderate'),
        _LegendItem(color: painColors.strong, label: '7–10 Strong'),
      ],
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(label, style: Theme.of(context).textTheme.labelSmall),
        ),
      ],
    );
  }
}
