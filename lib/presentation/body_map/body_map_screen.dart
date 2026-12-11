import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/services/haptics.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/theme/suva_tokens.dart';
import 'package:suvamove/core/widgets/state_widgets.dart';
import 'package:suvamove/core/widgets/success_check.dart';
import 'package:suvamove/core/widgets/suva_body_map/body_map_paths.dart';
import 'package:suvamove/core/widgets/suva_body_map/suva_body_map.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/domain/services/safety_service.dart';
import 'package:suvamove/presentation/body_map/log_pain_sheet.dart';
import 'package:suvamove/presentation/body_map/widgets/today_checkin_card.dart';
import 'package:suvamove/presentation/body_map/widgets/zone_details_card.dart';
import 'package:suvamove/providers/body_map_providers.dart';
import 'package:suvamove/providers/daily_checkin_provider.dart';
import 'package:suvamove/providers/domain_providers.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/providers/routine_library_providers.dart';
import 'package:suvamove/providers/sync_providers.dart';

/// Interactive Body Map tab showing today's check-in summary, quick-select
/// area chips, zoomable front/back body map, selected-zone details card,
/// safety advisories, and a personalised routine suggestion.
class BodyMapScreen extends ConsumerStatefulWidget {
  /// Creates a [BodyMapScreen].
  const BodyMapScreen({super.key});

  @override
  ConsumerState<BodyMapScreen> createState() => _BodyMapScreenState();
}

class _BodyMapScreenState extends ConsumerState<BodyMapScreen> {
  final FocusNode _mapFocusNode = FocusNode(debugLabel: 'BodyMapFocus');
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _mapFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Map<BodyMapZone, int> _mapZones(Map<String, PainEntry> latestByArea) {
    final result = <BodyMapZone, int>{};
    for (final zone in BodyMapZone.values) {
      final entry = latestByArea[zone.libraryArea.name];
      if (entry != null) {
        result[zone] = entry.painLevel;
      }
    }
    return result;
  }

  PainEntry? _findTodaysEntryForZone(
    List<PainEntry> entries,
    BodyMapZone zone,
    DateTime now,
  ) {
    final localNow = now.toLocal();
    final areaName = zone.libraryArea.name;
    for (final entry in entries) {
      if (entry.bodyArea != areaName) continue;
      final localLogged = entry.loggedAt.toLocal();
      if (localLogged.year == localNow.year &&
          localLogged.month == localNow.month &&
          localLogged.day == localNow.day) {
        return entry;
      }
    }
    return null;
  }

  Future<void> _focusMap() async {
    AppHaptics.selection();
    _mapFocusNode.requestFocus();
    final duration = SuvaTokens.motion(
      context,
      SuvaTokens.of(context).durationBase,
    );
    final ctx = _mapFocusNode.context;
    if (ctx != null && ctx.mounted) {
      await Scrollable.ensureVisible(ctx, duration: duration);
      return;
    }
    if (_scrollController.hasClients) {
      final target = 180.0.clamp(0.0, _scrollController.position.maxScrollExtent);
      if (duration == Duration.zero) {
        _scrollController.jumpTo(target);
      } else {
        await _scrollController.animateTo(
          target,
          duration: duration,
          curve: SuvaTokens.of(context).curveStandard,
        );
      }
    }
  }

  Future<void> _handleQuickLog(BodyMapZone zone) async {
    final res =
        await ref.read(bodyMapCommandProvider.notifier).quickLogZone(zone);
    if (!mounted) return;
    res.fold(
      onSuccess: (outcome) {
        showUndoSnackBar(
          context,
          message: 'Logged ${outcome.zone.label} (${outcome.painLevel}/10)',
          onUndo: () => ref
              .read(painCommandProvider.notifier)
              .deleteEntry(outcome.entryId),
        );
      },
      onFailure: (failure) => showSuvaErrorSnackBar(context, failure.message),
    );
  }

  void _openLogSheetForZone(BodyMapZone zone, List<PainEntry> allEntries) {
    final existingToday = _findTodaysEntryForZone(
      allEntries,
      zone,
      ref.read(clockProvider)(),
    );
    showLogPainSheet(
      context,
      zone: zone,
      existingEntry: existingToday,
    );
  }

  void _openHistoryForZone(BodyMapZone zone) {
    ref.read(painHistoryFilterProvider.notifier)
      ..clearFilters()
      ..setBodyArea(zone.libraryArea.name);
    context.push('/pain-history');
  }

  void _openRoutinesForZone(BodyMapZone zone) {
    ref.read(routineLibraryFilterProvider.notifier)
      ..clearAll()
      ..setTab(RoutineLibraryTab.presets)
      ..setTargetArea(zone.libraryArea.name);
    context.go('/routines');
  }

  Future<void> _handleRefresh() async {
    await ref.read(syncServiceProvider).syncNow(manual: true);
    ref.invalidate(painEntriesProvider);
    ref.invalidate(latestPainPerAreaProvider);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = SuvaTokens.of(context);
    final mapState = ref.watch(bodyMapViewModelProvider);
    final latestAsync = ref.watch(latestPainPerAreaProvider);
    final entriesAsync = ref.watch(painEntriesProvider);
    final todaySummary = ref.watch(bodyMapTodaySummaryProvider);
    final highlightToday = ref.watch(highlightTodayCardProvider);
    final recentZones = ref.watch(bodyMapRecentZonesProvider);
    final needsAttention = ref.watch(bodyMapNeedsAttentionProvider);
    final selectedDetail = ref.watch(selectedZoneDetailProvider);
    final advisory = ref.watch(safetyAdvisoryProvider);
    final dismissedToday =
        ref.watch(safetyDismissedProvider).asData?.value ?? false;
    final suggestion = ref.watch(homeSuggestionProvider);
    final suggestedDetail =
        ref.watch(routineDetailProvider(suggestion.routineId)).asData?.value;

    return Semantics(
      label: 'Body map screen',
      child: latestAsync.when(
        loading: () => ListView(
          padding: EdgeInsets.all(tokens.spaceLg + tokens.spaceXs),
          children: [
            const SkeletonLoader(height: 64),
            SizedBox(height: tokens.spaceLg),
            const SkeletonLoader(height: 96),
            SizedBox(height: tokens.spaceLg),
            const SkeletonLoader(height: 320),
            SizedBox(height: tokens.spaceLg),
            const SkeletonLoader(height: 110),
          ],
        ),
        error: (error, _) => ErrorView(
          failure: error is AppFailure ? error : const UnknownFailure(),
          onRetry: () {
            ref.invalidate(painEntriesProvider);
            ref.invalidate(latestPainPerAreaProvider);
          },
        ),
        data: (latestMap) {
          final painByZone = _mapZones(latestMap);
          final allEntries = entriesAsync.asData?.value ?? const <PainEntry>[];

          return RefreshIndicator(
            onRefresh: _handleRefresh,
            child: ListView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 96),
              children: [
                Text(
                  'Where does it hurt?',
                  style: theme.textTheme.headlineSmall,
                ),
                SizedBox(height: tokens.spaceXs),
                Text(
                  'Tap an area to inspect or long-press for a quick check-in.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                SizedBox(height: tokens.spaceLg),
                if (advisory != null && !dismissedToday) ...[
                  _SafetyAdvisoryBanner(
                    advisory: advisory,
                    onDismiss: () => ref
                        .read(safetyDismissedProvider.notifier)
                        .dismissForToday(),
                  ),
                  SizedBox(height: tokens.spaceLg),
                ],
                DecoratedBox(
                  decoration: highlightToday
                      ? BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: theme.colorScheme.primary,
                            width: 2,
                          ),
                        )
                      : const BoxDecoration(),
                  child: TodayCheckinCard(
                    summary: todaySummary,
                    onLogPainTap: () {
                      ref.read(highlightTodayCardProvider.notifier).clear();
                      _focusMap();
                    },
                    onNothingHurtsTap: () {
                      ref.read(highlightTodayCardProvider.notifier).clear();
                      showNothingHurtsSheet(context);
                    },
                  ),
                ),
                if (recentZones.isNotEmpty || needsAttention != null) ...[
                  SizedBox(height: tokens.spaceMd),
                  BodyMapQuickChips(
                    recentZones: recentZones,
                    needsAttention: needsAttention,
                    selectedZone: mapState.selectedZone,
                    onSelectZone: (zone) => ref
                        .read(bodyMapViewModelProvider.notifier)
                        .focusZone(zone),
                  ),
                ],
                SizedBox(height: tokens.spaceMd),
                Center(
                  child: Wrap(
                    spacing: tokens.spaceSm,
                    children: [
                      ConstrainedBox(
                        constraints:
                            BoxConstraints(minHeight: tokens.minTouchTarget),
                        child: ChoiceChip(
                          label: const Text('Front'),
                          selected: mapState.view == BodyView.front,
                          onSelected: (_) {
                            AppHaptics.selection();
                            ref
                                .read(bodyMapViewModelProvider.notifier)
                                .setView(BodyView.front);
                          },
                        ),
                      ),
                      ConstrainedBox(
                        constraints:
                            BoxConstraints(minHeight: tokens.minTouchTarget),
                        child: ChoiceChip(
                          label: const Text('Back'),
                          selected: mapState.view == BodyView.back,
                          onSelected: (_) {
                            AppHaptics.selection();
                            ref
                                .read(bodyMapViewModelProvider.notifier)
                                .setView(BodyView.back);
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: tokens.spaceMd),
                SuvaCard(
                  child: Column(
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 260),
                        child: SuvaBodyMap(
                          focusNode: _mapFocusNode,
                          view: mapState.view,
                          painByZone: painByZone,
                          selectedZone: mapState.selectedZone,
                          showLabels: mapState.showLabels,
                          onToggleLabels: () => ref
                              .read(bodyMapViewModelProvider.notifier)
                              .toggleLabels(),
                          onZoneTap: (zone) => ref
                              .read(bodyMapViewModelProvider.notifier)
                              .selectZone(zone),
                          onZoneLongPress: _handleQuickLog,
                        ),
                      ),
                      if (latestMap.isEmpty) ...[
                        SizedBox(height: tokens.spaceMd),
                        Text(
                          'Tap the body to log your first check-in',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                AnimatedSwitcher(
                  duration: SuvaTokens.motion(context, tokens.durationBase),
                  child: selectedDetail == null
                      ? const SizedBox.shrink()
                      : Padding(
                          key: ValueKey('zone_detail_${selectedDetail.zone.name}'),
                          padding: EdgeInsets.only(top: tokens.spaceLg),
                          child: ZoneDetailsCard(
                            detail: selectedDetail,
                            onLog: () => _openLogSheetForZone(
                              selectedDetail.zone,
                              allEntries,
                            ),
                            onHistory: () =>
                                _openHistoryForZone(selectedDetail.zone),
                            onRoutines: () =>
                                _openRoutinesForZone(selectedDetail.zone),
                            onClose: () => ref
                                .read(bodyMapViewModelProvider.notifier)
                                .selectZone(null),
                          ),
                        ),
                ),
                SizedBox(height: tokens.spaceLg),
                SuvaCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: tokens.spaceSm,
                        runSpacing: tokens.spaceXs,
                        children: [
                          Text(
                            _suggestedHeader(
                              routineName: suggestedDetail?.routine.name ??
                                  'Suggested routine',
                              durationSeconds:
                                  suggestedDetail?.totalDurationSeconds ?? 0,
                              calc: ref.read(routineDurationCalculatorProvider),
                            ),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            children: [
                              TextButton(
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(48, 48),
                                ),
                                onPressed: () => _openSuggestionAreaPicker(
                                  context,
                                  latestMap,
                                ),
                                child: const Text('Choose area'),
                              ),
                              TextButton(
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(48, 48),
                                ),
                                onPressed: () => context.go('/routines'),
                                child: const Text('View all'),
                              ),
                            ],
                          ),
                        ],
                      ),
                      SizedBox(height: tokens.spaceXs),
                      Text(
                        suggestion.reason,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 14),
                      PrimaryButton(
                        label: 'Start',
                        icon: Icons.play_arrow_rounded,
                        onPressed: () =>
                            context.push('/session/${suggestion.routineId}'),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: tokens.spaceMd),
                SecondaryButton(
                  label: 'Pain history',
                  icon: Icons.history,
                  onPressed: () {
                    ref.read(painHistoryFilterProvider.notifier).clearFilters();
                    context.push('/pain-history');
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _suggestedHeader({
    required String routineName,
    required int durationSeconds,
    required dynamic calc,
  }) {
    if (durationSeconds > 0) {
      final formatted = calc.formatDuration(durationSeconds) as String;
      return '$routineName · Suggested for you · $formatted';
    }
    return '$routineName · Suggested for you';
  }

  Future<void> _openSuggestionAreaPicker(
    BuildContext context,
    Map<String, PainEntry> latestMap,
  ) async {
    final selected = ref.read(selectedSuggestionAreaProvider);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Choose focus area',
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.auto_awesome_outlined),
                  title: const Text('Auto (highest recent pain)'),
                  trailing: selected == null ? const Icon(Icons.check) : null,
                  onTap: () {
                    ref
                        .read(selectedSuggestionAreaProvider.notifier)
                        .selectArea(null);
                    Navigator.of(sheetContext).pop();
                  },
                ),
                const Divider(),
                for (final area in BodyArea.values)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(area.label),
                    subtitle: latestMap[area.name] != null
                        ? Text('Latest: ${latestMap[area.name]!.painLevel}/10')
                        : null,
                    trailing: selected == area.name
                        ? const Icon(Icons.check)
                        : null,
                    onTap: () {
                      ref
                          .read(selectedSuggestionAreaProvider.notifier)
                          .selectArea(area.name);
                      Navigator.of(sheetContext).pop();
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SafetyAdvisoryBanner extends StatelessWidget {
  const _SafetyAdvisoryBanner({
    required this.advisory,
    required this.onDismiss,
  });

  final SafetyAdvisory advisory;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = SuvaTokens.of(context);
    final painColors =
        theme.extension<PainScaleColors>() ?? PainScaleColors.light;

    return Semantics(
      liveRegion: true,
      child: Container(
        padding: EdgeInsets.all(tokens.spaceLg),
        decoration: BoxDecoration(
          color: painColors.moderate.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: painColors.moderate.withValues(alpha: 0.7),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.info_outline,
                  color: theme.colorScheme.onSurface,
                ),
                SizedBox(width: tokens.spaceSm),
                Expanded(
                  child: Text(
                    advisory.title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              advisory.message,
              style: theme.textTheme.bodyMedium,
            ),
            SizedBox(height: tokens.spaceSm),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: onDismiss,
                child: const Text('Dismiss for today'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
