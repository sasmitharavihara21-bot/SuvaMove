import 'package:flutter/material.dart';
import 'package:suvamove/core/services/haptics.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/theme/suva_tokens.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/domain/services/body_map_summary_service.dart';

/// Quick-select chips for "Needs attention" (highest active pain zone) and
/// "Recent areas" (last 3 logged zones).
class BodyMapQuickChips extends StatelessWidget {
  /// Creates a [BodyMapQuickChips].
  const BodyMapQuickChips({
    required this.recentZones,
    required this.needsAttention,
    required this.selectedZone,
    required this.onSelectZone,
    super.key,
  });

  /// Last 3 distinct logged zones, newest first.
  final List<BodyMapZone> recentZones;

  /// Highest active pain zone (> 0), or `null`.
  final NeedsAttentionZone? needsAttention;

  /// Currently selected zone on the Body Map.
  final BodyMapZone? selectedZone;

  /// Callback invoked when any chip is tapped.
  final ValueChanged<BodyMapZone> onSelectZone;

  @override
  Widget build(BuildContext context) {
    if (recentZones.isEmpty && needsAttention == null) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final tokens = SuvaTokens.of(context);
    final painColors =
        theme.extension<PainScaleColors>() ?? PainScaleColors.light;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (needsAttention != null) ...[
          Semantics(
            button: true,
            selected: selectedZone == needsAttention!.zone,
            label:
                'Needs attention: ${needsAttention!.zone.label}, ${needsAttention!.painLevel} of 10',
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: tokens.minTouchTarget),
              child: ActionChip(
                avatar: Icon(
                  Icons.priority_high_rounded,
                  size: 18,
                  color: painColors.colorFor(needsAttention!.painLevel),
                ),
                label: Text(
                  'Needs attention: ${needsAttention!.zone.label} (${needsAttention!.painLevel}/10)',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ).tabular,
                ),
                onPressed: () {
                  AppHaptics.selection();
                  onSelectZone(needsAttention!.zone);
                },
              ),
            ),
          ),
          if (recentZones.isNotEmpty) SizedBox(height: tokens.spaceSm),
        ],
        if (recentZones.isNotEmpty) ...[
          Text(
            'Recent areas',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(height: tokens.spaceXs),
          Wrap(
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceSm,
            children: recentZones.map((zone) {
              final isSelected = selectedZone == zone;
              return ConstrainedBox(
                constraints: BoxConstraints(minHeight: tokens.minTouchTarget),
                child: ChoiceChip(
                  label: Text(zone.label),
                  selected: isSelected,
                  onSelected: (_) {
                    AppHaptics.selection();
                    onSelectZone(zone);
                  },
                ),
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}

/// Compact selected-zone bottom card showing the zone's name, latest pain
/// level, relative update time, and actions (`Log`, `History`, `Routines`).
class ZoneDetailsCard extends StatelessWidget {
  /// Creates a [ZoneDetailsCard].
  const ZoneDetailsCard({
    required this.detail,
    required this.onLog,
    required this.onHistory,
    required this.onRoutines,
    required this.onClose,
    super.key,
  });

  /// Summary for the selected zone.
  final ZoneDetailSummary detail;

  /// Opens the Log Pain bottom sheet for this zone.
  final VoidCallback onLog;

  /// Navigates to Pain History pre-filtered to this zone's body area.
  final VoidCallback onHistory;

  /// Navigates to Routine Library pre-filtered to this zone's body area.
  final VoidCallback onRoutines;

  /// Clears the current zone selection.
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = SuvaTokens.of(context);
    final painColors =
        theme.extension<PainScaleColors>() ?? PainScaleColors.light;
    final latest = detail.latestEntry;

    return Semantics(
      container: true,
      liveRegion: true,
      label: '${detail.zone.label} details',
      child: SuvaCard(
        padding: EdgeInsets.all(tokens.spaceLg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    detail.zone.label,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Semantics(
                  label: 'Close zone details',
                  button: true,
                  child: IconButton(
                    constraints: BoxConstraints(
                      minWidth: tokens.minTouchTarget,
                      minHeight: tokens.minTouchTarget,
                    ),
                    tooltip: 'Close zone details',
                    onPressed: onClose,
                    icon: const Icon(Icons.close),
                  ),
                ),
              ],
            ),
            if (latest != null) ...[
              Wrap(
                spacing: tokens.spaceSm,
                runSpacing: tokens.spaceXs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: tokens.spaceMd,
                      vertical: tokens.spaceXs,
                    ),
                    decoration: BoxDecoration(
                      color: painColors.colorFor(latest.painLevel),
                      borderRadius: BorderRadius.circular(tokens.radiusPill),
                    ),
                    child: Text(
                      '${latest.painLevel}/10 · ${painColors.labelFor(latest.painLevel)}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: (latest.painLevel >= 4 && latest.painLevel <= 6)
                            ? SuvaTheme.navy
                            : Colors.white,
                        fontWeight: FontWeight.w800,
                      ).tabular,
                    ),
                  ),
                  if (detail.updatedLabel != null)
                    Text(
                      detail.updatedLabel!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ).tabular,
                    ),
                ],
              ),
            ] else
              Text(
                'No check-ins logged yet',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            SizedBox(height: tokens.spaceMd),
            Wrap(
              spacing: tokens.spaceSm,
              runSpacing: tokens.spaceSm,
              children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize:
                        Size(tokens.minTouchTarget, tokens.minTouchTarget),
                  ),
                  onPressed: onLog,
                  icon: const Icon(Icons.edit_note, size: 18),
                  label: const Text('Log'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize:
                        Size(tokens.minTouchTarget, tokens.minTouchTarget),
                  ),
                  onPressed: onHistory,
                  icon: const Icon(Icons.history, size: 18),
                  label: const Text('History'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize:
                        Size(tokens.minTouchTarget, tokens.minTouchTarget),
                  ),
                  onPressed: onRoutines,
                  icon: const Icon(Icons.self_improvement, size: 18),
                  label: const Text('Routines'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
