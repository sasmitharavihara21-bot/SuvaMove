import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/domain/services/insights_e7_service.dart';

/// Interactive month calendar displaying daily average pain levels using
/// [PainScaleColors] plus numeric labels (never colour alone).
///
/// Supports month navigation up to [now]'s month, day-detail bottom sheet on
/// tap, full cell [Semantics], `2.0x` text scaling, and reduced motion.
class SuvaPainCalendar extends StatelessWidget {
  /// Creates a [SuvaPainCalendar].
  const SuvaPainCalendar({
    required this.grid,
    required this.now,
    required this.onPreviousMonth,
    required this.onNextMonth,
    super.key,
  });

  /// Month data computed by [InsightsE7Service.buildMonthGrid].
  final CalendarMonthGrid grid;

  /// Current local date/time used for highlighting today and capping future
  /// month navigation.
  final DateTime now;

  /// Called when the user taps Previous month.
  final VoidCallback onPreviousMonth;

  /// Called when the user taps Next month (only enabled before current month).
  final VoidCallback onNextMonth;

  static const List<String> _weekdayLabels = [
    'M',
    'T',
    'W',
    'T',
    'F',
    'S',
    'S',
  ];

  bool get _canGoNext {
    final localNow = now.toLocal();
    if (grid.year < localNow.year) return true;
    if (grid.year == localNow.year && grid.month < localNow.month) return true;
    return false;
  }

  String _formatAvg(double avg) {
    return avg == avg.roundToDouble()
        ? avg.toInt().toString()
        : avg.toStringAsFixed(1);
  }

  String _cellSemantics(CalendarDaySummary day) {
    final dateStr = DateFormat('d MMMM').format(day.date);
    final avg = day.averagePain;
    if (avg == null) {
      return '$dateStr, no entries';
    }
    final avgStr = _formatAvg(avg);
    final entryWord = day.entryCount == 1 ? 'entry' : 'entries';
    return '$dateStr, average pain $avgStr, ${day.entryCount} $entryWord';
  }

  void _openDaySheet(BuildContext context, CalendarDaySummary day) {
    final theme = Theme.of(context);
    final title = DateFormat('EEEE, d MMMM').format(day.date);
    final timeFmt = DateFormat.jm();

    showModalBottomSheet<void>(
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
                Text(title, style: theme.textTheme.titleLarge),
                const SizedBox(height: 12),
                if (day.entries.isEmpty && day.sessions.isEmpty)
                  Text(
                    'No pain check-ins or sessions logged on this day.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                if (day.entries.isNotEmpty) ...[
                  Text('Pain entries', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  for (final entry in day.entries) ...[
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '${BodyArea.fromString(entry.bodyArea).label} · Level ${entry.painLevel}/10',
                      ),
                      subtitle: Text(
                        [
                          PainType.fromString(entry.painType).label,
                          if (entry.triggers.isNotEmpty)
                            entry.triggers
                                .map(
                                  (k) => PainTrigger.tryParse(k)?.label ?? k,
                                )
                                .join(', '),
                          timeFmt.format(entry.loggedAt.toLocal()),
                        ].join(' · '),
                      ),
                    ),
                  ],
                ],
                if (day.sessions.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Sessions', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  for (final session in day.sessions) ...[
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.self_improvement_outlined),
                      title: Text(session.title),
                      subtitle: Text(
                        '${session.activeMinutes} min · ${timeFmt.format(session.startedAt.toLocal())}',
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final painColors =
        theme.extension<PainScaleColors>() ?? PainScaleColors.light;
    final localNow = now.toLocal();
    final monthTitle = DateFormat.yMMMM().format(DateTime(grid.year, grid.month));
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    // Build rows of 7 cells.
    final cells = <CalendarDaySummary?>[
      for (var i = 0; i < grid.leadingEmptyDays; i++) null,
      ...grid.days,
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    final rows = <List<CalendarDaySummary?>>[];
    for (var i = 0; i < cells.length; i += 7) {
      rows.add(cells.sublist(i, i + 7));
    }

    return SuvaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Semantics(
                label: 'Previous month',
                button: true,
                child: IconButton(
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  onPressed: onPreviousMonth,
                  icon: const Icon(Icons.chevron_left),
                ),
              ),
              Expanded(
                child: Text(
                  monthTitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Semantics(
                label: 'Next month',
                button: true,
                child: IconButton(
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  onPressed: _canGoNext ? onNextMonth : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final w in _weekdayLabels)
                Expanded(
                  child: Text(
                    w,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          for (final row in rows) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final day in row)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: day == null
                          ? const SizedBox.shrink()
                          : _CalendarDayCell(
                              day: day,
                              isToday: day.date.year == localNow.year &&
                                  day.date.month == localNow.month &&
                                  day.date.day == localNow.day,
                              painColors: painColors,
                              semanticsLabel: _cellSemantics(day),
                              formattedAvg: day.averagePain == null
                                  ? null
                                  : _formatAvg(day.averagePain!),
                              reduceMotion: reduceMotion,
                              onTap: () => _openDaySheet(context, day),
                            ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 2),
          ],
        ],
      ),
    );
  }
}

class _CalendarDayCell extends StatelessWidget {
  const _CalendarDayCell({
    required this.day,
    required this.isToday,
    required this.painColors,
    required this.semanticsLabel,
    required this.formattedAvg,
    required this.reduceMotion,
    required this.onTap,
  });

  final CalendarDaySummary day;
  final bool isToday;
  final PainScaleColors painColors;
  final String semanticsLabel;
  final String? formattedAvg;
  final bool reduceMotion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final avg = day.averagePain;

    final Color bgColor;
    final Color fgColor;
    if (avg == null) {
      bgColor = theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45);
      fgColor = theme.colorScheme.onSurface;
    } else if (avg <= 3) {
      bgColor = painColors.mild;
      fgColor = Colors.white;
    } else if (avg <= 6) {
      bgColor = painColors.moderate;
      fgColor = SuvaTheme.navy;
    } else {
      bgColor = painColors.strong;
      fgColor = Colors.white;
    }

    return Semantics(
      label: semanticsLabel,
      button: true,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: AnimatedContainer(
          duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 160),
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(10),
            border: isToday
                ? Border.all(color: theme.colorScheme.primary, width: 2)
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${day.date.day}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: fgColor,
                  fontWeight: isToday ? FontWeight.w900 : FontWeight.w700,
                ),
              ),
              if (formattedAvg != null)
                Text(
                  formattedAvg!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: fgColor,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
