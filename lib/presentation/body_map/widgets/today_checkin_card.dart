import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/core/services/haptics.dart';
import 'package:suvamove/core/theme/suva_tokens.dart';
import 'package:suvamove/core/widgets/success_check.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/domain/services/body_map_summary_service.dart';
import 'package:suvamove/providers/body_map_providers.dart';

/// "Today" check-in summary card shown above the interactive Body Map.
///
/// When nothing has been logged today, prompts `"How does your body feel?"`
/// with `"Log pain"` and `"Nothing hurts today"` actions. Otherwise displays
/// today's logged area count and rounded average level.
class TodayCheckinCard extends StatelessWidget {
  /// Creates a [TodayCheckinCard].
  const TodayCheckinCard({
    required this.summary,
    required this.onLogPainTap,
    required this.onNothingHurtsTap,
    super.key,
  });

  /// Today's pain check-in summary.
  final TodayPainSummary summary;

  /// Focuses and scrolls to the body map so the user can tap a zone.
  final VoidCallback onLogPainTap;

  /// Opens the "Nothing hurts today" confirmation sheet.
  final VoidCallback onNothingHurtsTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = SuvaTokens.of(context);

    if (summary.hasEntriesToday) {
      return SuvaCard(
        padding: EdgeInsets.all(tokens.spaceLg),
        child: Row(
          children: [
            Icon(
              Icons.check_circle_outline,
              color: theme.colorScheme.tertiary,
              size: tokens.iconMd,
            ),
            SizedBox(width: tokens.spaceMd),
            Expanded(
              child: Text(
                summary.headline,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ).tabular,
              ),
            ),
          ],
        ),
      );
    }

    return SuvaCard(
      padding: EdgeInsets.all(tokens.spaceLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'How does your body feel?',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          SizedBox(height: tokens.spaceXs),
          Text(
            'Quickly check in so your recovery trends stay up to date.',
            style: theme.textTheme.bodySmall?.copyWith(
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
                  minimumSize: Size(tokens.minTouchTarget, tokens.minTouchTarget),
                ),
                onPressed: onLogPainTap,
                icon: const Icon(Icons.touch_app_outlined, size: 18),
                label: const Text('Log pain'),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: Size(tokens.minTouchTarget, tokens.minTouchTarget),
                ),
                onPressed: onNothingHurtsTap,
                icon: const Icon(Icons.sentiment_satisfied_alt_outlined, size: 18),
                label: const Text('Nothing hurts today'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Opens the confirmation bottom sheet for logging level-0 check-ins across the
/// user's usual pain areas (up to 3).
Future<void> showNothingHurtsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const NothingHurtsSheet(),
  );
}

/// Confirmation bottom sheet for "Nothing hurts today".
class NothingHurtsSheet extends ConsumerStatefulWidget {
  /// Creates a [NothingHurtsSheet].
  const NothingHurtsSheet({super.key});

  @override
  ConsumerState<NothingHurtsSheet> createState() => _NothingHurtsSheetState();
}

class _NothingHurtsSheetState extends ConsumerState<NothingHurtsSheet> {
  bool _submitting = false;
  String? _errorMessage;

  Future<void> _confirm(List<BodyArea> areas) async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    final res = await ref
        .read(bodyMapCommandProvider.notifier)
        .logNothingHurtsToday(areasOverride: areas);
    if (!mounted) return;

    res.fold(
      onSuccess: (createdCount) {
        final msg = createdCount > 0
            ? 'Logged 0 pain for today'
            : 'Already logged for today';
        showSuvaSuccessSnackBar(context, msg);
        Navigator.of(context).pop();
      },
      onFailure: (failure) {
        AppHaptics.warning();
        setState(() {
          _submitting = false;
          _errorMessage = failure.message;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = SuvaTokens.of(context);
    final usualAreas = ref.watch(bodyMapUsualAreasProvider);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg + tokens.spaceXs,
        0,
        tokens.spaceLg + tokens.spaceXs,
        tokens.spaceXl,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Nothing hurts today?',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(height: tokens.spaceSm),
            Text(
              'We will save a 0 / 10 check-in for your usual areas so your recovery chart shows calm days too:',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            SizedBox(height: tokens.spaceMd),
            Wrap(
              spacing: tokens.spaceSm,
              runSpacing: tokens.spaceSm,
              children: usualAreas
                  .map(
                    (area) => Chip(
                      avatar: Icon(
                        Icons.check_circle_outline,
                        size: 18,
                        color: theme.colorScheme.tertiary,
                      ),
                      label: Text('${area.label} · 0/10'),
                    ),
                  )
                  .toList(),
            ),
            if (_errorMessage != null) ...[
              SizedBox(height: tokens.spaceMd),
              Semantics(
                liveRegion: true,
                child: Text(
                  _errorMessage!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
            SizedBox(height: tokens.spaceLg + tokens.spaceXs),
            Wrap(
              spacing: tokens.spaceSm,
              runSpacing: tokens.spaceSm,
              alignment: WrapAlignment.end,
              children: [
                TextButton(
                  onPressed:
                      _submitting ? null : () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                PrimaryButton(
                  label: 'Confirm',
                  isLoading: _submitting,
                  onPressed: _submitting ? null : () => _confirm(usualAreas),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
