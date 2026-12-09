import 'package:flutter/material.dart';
import 'package:suvamove/core/services/haptics.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/theme/suva_tokens.dart';
import 'package:suvamove/core/widgets/suva_body_map/body_map_paths.dart';
import 'package:suvamove/domain/models/body_enums.dart';

/// Interactive front/back human body map painted in a 220x342 coordinate space.
class SuvaBodyMap extends StatefulWidget {
  /// Creates a [SuvaBodyMap].
  const SuvaBodyMap({
    required this.view,
    required this.painByZone,
    required this.onZoneTap,
    this.selectedZone,
    this.showLegend = true,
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

  /// Whether to render the colour/number pain scale legend.
  final bool showLegend;

  @override
  State<SuvaBodyMap> createState() => _SuvaBodyMapState();
}

class _SuvaBodyMapState extends State<SuvaBodyMap>
    with TickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final AnimationController _popController;
  Set<BodyMapZone> _poppingZones = const {};
  bool _listView = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _popController = AnimationController(
      vsync: this,
      duration: SuvaTokens.standard.durationBase,
      value: 1.0,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimations();
  }

  void _syncAnimations() {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (reducedMotion || widget.selectedZone == null) {
      if (_pulseController.isAnimating) {
        _pulseController.stop();
      }
      _pulseController.value = 0.5;
    } else if (!_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    }
    if (reducedMotion) {
      _popController.value = 1.0;
      _poppingZones = const {};
    }
  }

  @override
  void didUpdateWidget(covariant SuvaBodyMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed = <BodyMapZone>{};
    for (final entry in widget.painByZone.entries) {
      if (oldWidget.painByZone[entry.key] != entry.value) {
        changed.add(entry.key);
      }
    }
    if (changed.isNotEmpty) {
      final reducedMotion = MediaQuery.disableAnimationsOf(context);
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
    _pulseController.dispose();
    _popController.dispose();
    super.dispose();
  }

  void _handleZoneTap(BodyMapZone zone) {
    AppHaptics.selection();
    widget.onZoneTap(zone);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final painColors =
        theme.extension<PainScaleColors>() ?? PainScaleColors.light;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final zones = BodyMapPaths.zonesFor(widget.view);

    return Semantics(
      label:
          'Interactive ${widget.view.name} body map with ${zones.length} selectable zones',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => setState(() => _listView = !_listView),
              icon: Icon(_listView ? Icons.accessibility_new : Icons.list),
              label: Text(_listView ? 'Body view' : 'List view'),
            ),
          ),
          if (_listView)
            _AccessibleZoneList(
              zones: zones,
              painByZone: widget.painByZone,
              selectedZone: widget.selectedZone,
              painColors: painColors,
              onZoneTap: _handleZoneTap,
            )
          else
            AspectRatio(
              aspectRatio: BodyMapPaths.canvasWidth / BodyMapPaths.canvasHeight,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final height = constraints.maxHeight;

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (details) {
                      final dx = details.localPosition.dx *
                          BodyMapPaths.canvasWidth /
                          width;
                      final dy = details.localPosition.dy *
                          BodyMapPaths.canvasHeight /
                          height;
                      final point = Offset(dx, dy);
                      for (final hit in zones) {
                        if (hit.path.contains(point)) {
                          _handleZoneTap(hit.zone);
                          break;
                        }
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
                            ]),
                            builder: (context, _) {
                              final pulse = reducedMotion
                                  ? 0.5
                                  : _pulseController.value;
                              final popValue = reducedMotion
                                  ? 1.0
                                  : Curves.easeOutBack.transform(
                                      _popController.value.clamp(0.0, 1.0),
                                    );
                              return CustomPaint(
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
                            },
                          ),
                        ),
                        for (final hit in zones)
                          _buildSemanticZoneNode(
                            hit: hit,
                            width: width,
                            height: height,
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          if (widget.showLegend) ...[
            const SizedBox(height: 12),
            _PainLegend(painColors: painColors),
          ],
        ],
      ),
    );
  }

  Widget _buildSemanticZoneNode({
    required BodyZoneHitArea hit,
    required double width,
    required double height,
  }) {
    final pain = widget.painByZone[hit.zone];
    final left = (hit.markerCenter.dx / BodyMapPaths.canvasWidth) * width - 22;
    final top = (hit.markerCenter.dy / BodyMapPaths.canvasHeight) * height - 22;
    final statusText =
        pain != null ? 'pain $pain of 10' : 'no entry';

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

        // 20 radius in 220x342 scales to ~40dp on typical viewports.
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
  });

  final List<BodyZoneHitArea> zones;
  final Map<BodyMapZone, int> painByZone;
  final BodyMapZone? selectedZone;
  final PainScaleColors painColors;
  final ValueChanged<BodyMapZone> onZoneTap;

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
                  : Theme.of(context).colorScheme.outline.withValues(alpha: 0.4),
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
