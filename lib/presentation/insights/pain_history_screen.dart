import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/theme/suva_tokens.dart';
import 'package:suvamove/core/widgets/animated_list_item.dart';
import 'package:suvamove/core/widgets/empty_state_illustration.dart';
import 'package:suvamove/core/widgets/state_widgets.dart';
import 'package:suvamove/core/widgets/success_check.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/presentation/body_map/log_pain_sheet.dart';
import 'package:suvamove/providers/body_map_providers.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';

/// Searchable, filterable, day-grouped Pain History list with swipe-to-delete
/// + Undo and accessible Edit/Delete menus.
class PainHistoryScreen extends ConsumerStatefulWidget {
  /// Creates a [PainHistoryScreen].
  const PainHistoryScreen({super.key});

  @override
  ConsumerState<PainHistoryScreen> createState() => _PainHistoryScreenState();
}

class _PainHistoryScreenState extends ConsumerState<PainHistoryScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  BodyMapZone _zoneForEntry(PainEntry entry) {
    final area = BodyArea.fromString(entry.bodyArea);
    return switch (area) {
      BodyArea.neck => BodyMapZone.neck,
      BodyArea.shoulders => BodyMapZone.shoulders,
      BodyArea.upperBack => BodyMapZone.upperBack,
      BodyArea.lowerBack => BodyMapZone.lowerBack,
      BodyArea.wrists => BodyMapZone.wrists,
      BodyArea.legs => BodyMapZone.legs,
    };
  }

  String _dayHeader(DateTime date, DateTime now) {
    final local = date.toLocal();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(local.year, local.month, local.day);
    if (target == today) return 'Today';
    if (target == today.subtract(const Duration(days: 1))) return 'Yesterday';
    return DateFormat.yMMMd().format(local);
  }

  Future<void> _pickCustomRange() async {
    final now = ref.read(clockProvider)().toLocal();
    final current = ref.read(painHistoryFilterProvider).customRange;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now,
      initialDateRange: current,
    );
    if (picked != null) {
      ref.read(painHistoryFilterProvider.notifier).setCustomRange(picked);
    }
  }

  Future<void> _deleteWithUndo(PainEntry entry) async {
    final result =
        await ref.read(painCommandProvider.notifier).deleteEntry(entry.id);
    if (!mounted) return;
    result.fold(
      onSuccess: (_) {
        showUndoSnackBar(
          context,
          message: 'Entry deleted',
          onUndo: () =>
              ref.read(painCommandProvider.notifier).restoreEntry(entry.id),
        );
      },
      onFailure: (failure) {
        showSuvaErrorSnackBar(context, failure.message);
      },
    );
  }

  Future<void> _showEntryActionsSheet(PainEntry entry) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit'),
              onTap: () => Navigator.of(sheetContext).pop('edit'),
            ),
            ListTile(
              leading: Icon(
                Icons.delete_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(
                'Delete',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              onTap: () => Navigator.of(sheetContext).pop('delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'edit') {
      await showLogPainSheet(
        context,
        zone: _zoneForEntry(entry),
        existingEntry: entry,
      );
    } else if (action == 'delete') {
      await _deleteWithUndo(entry);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filter = ref.watch(painHistoryFilterProvider);
    final allEntries = ref.watch(painEntriesProvider);
    final filteredAsync = ref.watch(filteredPainHistoryProvider);
    final now = ref.watch(clockProvider)().toLocal();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pain history'),
        actions: [
          PopupMenuButton<PainHistorySort>(
            tooltip: 'Sort entries',
            icon: const Icon(Icons.sort),
            initialValue: filter.sort,
            onSelected: (sort) =>
                ref.read(painHistoryFilterProvider.notifier).setSort(sort),
            itemBuilder: (_) => PainHistorySort.values
                .map(
                  (s) => PopupMenuItem<PainHistorySort>(
                    value: s,
                    child: Text(s.label),
                  ),
                )
                .toList(),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search notes or body area',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: filter.searchQuery.isNotEmpty
                    ? IconButton(
                        tooltip: 'Clear search',
                        onPressed: () {
                          _searchController.clear();
                          ref
                              .read(painHistoryFilterProvider.notifier)
                              .setSearchQuery('');
                        },
                        icon: const Icon(Icons.clear),
                      )
                    : null,
              ),
              onChanged: (q) =>
                  ref.read(painHistoryFilterProvider.notifier).setSearchQuery(q),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  selected: filter.bodyArea == null,
                  onSelected: (_) => ref
                      .read(painHistoryFilterProvider.notifier)
                      .setBodyArea(null),
                ),
                const SizedBox(width: 8),
                for (final area in BodyArea.values) ...[
                  ChoiceChip(
                    label: Text(area.label),
                    selected: filter.bodyArea == area.name,
                    onSelected: (_) => ref
                        .read(painHistoryFilterProvider.notifier)
                        .setBodyArea(area.name),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Row(
              children: [
                for (final d in PainHistoryDateFilter.values) ...[
                  ChoiceChip(
                    label: Text(d.label),
                    selected: filter.dateFilter == d,
                    onSelected: (_) {
                      if (d == PainHistoryDateFilter.custom) {
                        _pickCustomRange();
                      } else {
                        ref
                            .read(painHistoryFilterProvider.notifier)
                            .setDateFilter(d);
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('All tags'),
                  selected: filter.triggerTag == null,
                  onSelected: (_) => ref
                      .read(painHistoryFilterProvider.notifier)
                      .setTriggerTag(null),
                ),
                const SizedBox(width: 8),
                for (final tag in PainTrigger.values) ...[
                  ChoiceChip(
                    label: Text(tag.label),
                    selected: filter.triggerTag == tag.key,
                    onSelected: (_) => ref
                        .read(painHistoryFilterProvider.notifier)
                        .setTriggerTag(tag.key),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          Expanded(
            child: filteredAsync.when(
              loading: () => ListView(
                padding: const EdgeInsets.all(16),
                children: const [
                  SkeletonLoader(height: 84),
                  SizedBox(height: 12),
                  SkeletonLoader(height: 84),
                  SizedBox(height: 12),
                  SkeletonLoader(height: 84),
                ],
              ),
              error: (error, _) => ErrorView(
                failure: error is AppFailure ? error : const UnknownFailure(),
                onRetry: () => ref.invalidate(painEntriesProvider),
              ),
              data: (items) {
                final totalCount = allEntries.asData?.value.length ?? 0;
                if (totalCount == 0) {
                  return EmptyState(
                    icon: Icons.accessibility_new,
                    illustration: EmptyIllustrationKind.noPain,
                    title: 'No pain entries yet',
                    message:
                        'Check in on the Body Map to track stiffness and recovery over time.',
                    actionLabel: 'Log pain',
                    onAction: () => context.go('/body'),
                  );
                }

                if (items.isEmpty) {
                  return EmptyState(
                    icon: Icons.filter_list_off,
                    title: 'No matching entries',
                    message:
                        'Try adjusting your search or clearing the active filters.',
                    actionLabel: 'Clear filters',
                    onAction: () {
                      _searchController.clear();
                      ref
                          .read(painHistoryFilterProvider.notifier)
                          .clearFilters();
                    },
                  );
                }

                // Group items by day preserving current list order.
                final groups = <String, List<PainEntry>>{};
                for (final entry in items) {
                  final header = _dayHeader(entry.loggedAt, now);
                  groups.putIfAbsent(header, () => []).add(entry);
                }

                final flatRows = <Object>[];
                for (final group in groups.entries) {
                  flatRows.add(group.key);
                  flatRows.addAll(group.value);
                }

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: flatRows.length,
                  itemBuilder: (context, index) {
                    final row = flatRows[index];
                    if (row is String) {
                      return Padding(
                        padding: const EdgeInsets.only(top: 12, bottom: 6),
                        child: Text(
                          row,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      );
                    }

                    final entry = row as PainEntry;
                    return AnimatedListItem(
                      key: ValueKey('hist_item_${entry.id}'),
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Dismissible(
                          key: ValueKey(entry.id),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.error,
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: const Icon(
                              Icons.delete_outline,
                              color: Colors.white,
                            ),
                          ),
                          onDismissed: (_) => _deleteWithUndo(entry),
                          child: _PainHistoryTile(
                            entry: entry,
                            onTap: () => showLogPainSheet(
                              context,
                              zone: _zoneForEntry(entry),
                              existingEntry: entry,
                            ),
                            onLongPress: () => _showEntryActionsSheet(entry),
                            onDelete: () => _deleteWithUndo(entry),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PainHistoryTile extends StatelessWidget {
  const _PainHistoryTile({
    required this.entry,
    required this.onTap,
    required this.onLongPress,
    required this.onDelete,
  });

  final PainEntry entry;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final painColors =
        theme.extension<PainScaleColors>() ?? PainScaleColors.light;
    final areaLabel = BodyArea.fromString(entry.bodyArea).label;
    final sideLabel = BodySide.fromString(entry.side).label;
    final typeLabel = PainType.fromString(entry.painType).label;
    final timeText = DateFormat.jm().format(entry.loggedAt.toLocal());
    final badgeColor = painColors.colorFor(entry.painLevel);
    final isAmber = entry.painLevel >= 4 && entry.painLevel <= 6;

    final syncStatus = SyncStatus.fromValue(entry.syncStatus);
    final (IconData syncIcon, String syncTooltip) = switch (syncStatus) {
      SyncStatus.synced => (Icons.cloud_done_outlined, 'Synced'),
      SyncStatus.pending => (Icons.cloud_upload_outlined, 'Pending sync'),
      SyncStatus.failed => (Icons.error_outline, 'Sync failed'),
    };

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Semantics(
                label: 'Pain ${entry.painLevel} of 10',
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: badgeColor,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '${entry.painLevel}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: isAmber ? SuvaTheme.navy : Colors.white,
                      fontWeight: FontWeight.w800,
                    ).tabular,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$areaLabel · $sideLabel',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$typeLabel · $timeText',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (entry.note != null && entry.note!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        entry.note!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                    if (PainTrigger.decodeJsonList(entry.triggersJson)
                        .isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: PainTrigger.decodeJsonList(entry.triggersJson)
                            .map((key) => PainTrigger.tryParse(key))
                            .whereType<PainTrigger>()
                            .map(
                              (trigger) => Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.secondaryContainer,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  trigger.label,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color:
                                        theme.colorScheme.onSecondaryContainer,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ],
                  ],
                ),
              ),
              Semantics(
                label: syncTooltip,
                child: Tooltip(
                  message: syncTooltip,
                  child: Icon(
                    syncIcon,
                    size: 18,
                    color: syncStatus == SyncStatus.failed
                        ? theme.colorScheme.error
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Entry actions',
                onSelected: (value) {
                  if (value == 'edit') {
                    onTap();
                  } else if (value == 'delete') {
                    onDelete();
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem<String>(value: 'edit', child: Text('Edit')),
                  PopupMenuItem<String>(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
