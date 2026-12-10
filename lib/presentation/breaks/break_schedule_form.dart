import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/services/haptics.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/widgets/success_check.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/domain/services/break_scheduler.dart';
import 'package:suvamove/providers/domain_providers.dart';
import 'package:suvamove/providers/feature_providers.dart';

/// Opens [BreakScheduleForm] in a modal bottom sheet for creating or editing
/// a break schedule.
Future<void> showBreakScheduleForm(
  BuildContext context, {
  BreakSchedule? existing,
  Future<void> Function()? onFirstScheduleEnabled,
  VoidCallback? onDeleted,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => BreakScheduleForm(
      existing: existing,
      onFirstScheduleEnabled: onFirstScheduleEnabled,
      onDeleted: onDeleted,
    ),
  );
}

/// Modal form for creating or editing a movement break schedule.
class BreakScheduleForm extends ConsumerStatefulWidget {
  /// Creates a [BreakScheduleForm].
  const BreakScheduleForm({
    this.existing,
    this.onFirstScheduleEnabled,
    this.onDeleted,
    super.key,
  });

  /// Existing schedule when editing, or `null` when creating.
  final BreakSchedule? existing;

  /// Optional callback invoked when a schedule is saved as enabled and
  /// notification permission should be requested if needed.
  final Future<void> Function()? onFirstScheduleEnabled;

  /// Optional callback invoked after deleting an existing schedule.
  final VoidCallback? onDeleted;

  @override
  ConsumerState<BreakScheduleForm> createState() => _BreakScheduleFormState();
}

class _BreakScheduleFormState extends ConsumerState<BreakScheduleForm> {
  static const List<String> _labelSuggestions = [
    'Workday',
    'Study session',
    'Driving stop',
  ];

  static const List<int> _intervals = [15, 20, 30, 45, 60, 90, 120, 180, 240];

  static const List<String> _weekdayLabels = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  late final TextEditingController _labelController;
  late int _intervalMinutes;
  late int _startMinute;
  late int _endMinute;
  late int _daysMask;
  String? _routineId;
  bool _saving = false;
  Map<String, String> _fieldErrors = const {};
  String? _generalError;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _labelController = TextEditingController(text: e?.label ?? '');
    _intervalMinutes = e?.intervalMinutes ?? 45;
    _startMinute = e?.startMinuteOfDay ?? 9 * 60;
    _endMinute = e?.endMinuteOfDay ?? 17 * 60;
    _daysMask = e?.daysMask ?? BreakScheduler.weekdaysMask;
    _routineId = e?.routineId;
  }

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  Future<void> _pickStartTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: _startMinute ~/ 60,
        minute: _startMinute % 60,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _startMinute = picked.hour * 60 + picked.minute;
      _fieldErrors = Map.of(_fieldErrors)..remove('timeWindow');
    });
  }

  Future<void> _pickEndTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _endMinute ~/ 60, minute: _endMinute % 60),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _endMinute = picked.hour * 60 + picked.minute;
      _fieldErrors = Map.of(_fieldErrors)..remove('timeWindow');
    });
  }

  void _toggleDay(int dayIndex) {
    final bit = 1 << dayIndex;
    setState(() {
      if ((_daysMask & bit) != 0) {
        _daysMask &= ~bit;
      } else {
        _daysMask |= bit;
      }
      _fieldErrors = Map.of(_fieldErrors)..remove('daysMask');
    });
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _fieldErrors = const {};
      _generalError = null;
    });

    final command = ref.read(breakCommandProvider.notifier);
    final existing = widget.existing;
    final enabled = existing?.enabled ?? true;
    final hadNoEnabledBefore =
        (ref.read(breaksProvider).asData?.value ?? const [])
            .where((s) => s.enabled)
            .isEmpty;

    final result = existing == null
        ? await command.create(
            label: _labelController.text,
            intervalMinutes: _intervalMinutes,
            startMinuteOfDay: _startMinute,
            endMinuteOfDay: _endMinute,
            daysMask: _daysMask,
            routineId: _routineId,
            enabled: enabled,
          )
        : await command.updateSchedule(
            id: existing.id,
            label: _labelController.text,
            intervalMinutes: _intervalMinutes,
            startMinuteOfDay: _startMinute,
            endMinuteOfDay: _endMinute,
            daysMask: _daysMask,
            routineId: _routineId,
            enabled: enabled,
          );

    if (!mounted) return;

    await result.fold(
      onSuccess: (_) async {
        if (enabled &&
            hadNoEnabledBefore &&
            widget.onFirstScheduleEnabled != null) {
          await widget.onFirstScheduleEnabled!();
        }
        if (mounted) {
          showSuvaSuccessSnackBar(
            context,
            existing == null ? 'Schedule saved' : 'Schedule updated',
          );
          Navigator.of(context).pop();
        }
      },
      onFailure: (failure) async {
        AppHaptics.warning();
        setState(() {
          _saving = false;
          if (failure is ValidationFailure) {
            _fieldErrors = failure.fieldErrors;
          } else {
            _generalError = failure.message;
          }
        });
      },
    );
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete schedule?'),
        content: Text('Remove "${existing.label}" from your break planner?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _saving = true);
    final res = await ref
        .read(breakCommandProvider.notifier)
        .softDelete(existing.id);
    if (!mounted) return;

    res.fold(
      onSuccess: (_) {
        Navigator.of(context).pop();
        widget.onDeleted?.call();
      },
      onFailure: (failure) {
        setState(() {
          _saving = false;
          _generalError = failure.message;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheduler = ref.watch(breakSchedulerProvider);
    final routines =
        ref.watch(routineLibraryProvider).asData?.value ?? const [];
    final breaksPerDay = scheduler.estimatedBreaksPerDay(
      intervalMinutes: _intervalMinutes,
      startMinuteOfDay: _startMinute,
      endMinuteOfDay: _endMinute,
    );
    final firstTimeText = BreakScheduler.formatMinuteOfDay(_startMinute);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _isEdit ? 'Edit schedule' : 'New schedule',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                Semantics(
                  label: 'Close schedule form',
                  button: true,
                  child: IconButton(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SuvaTextField(
              controller: _labelController,
              label: 'Label',
              hintText: 'e.g. Workday',
              errorText: _fieldErrors['label'],
              onChanged: (_) {
                if (_fieldErrors.containsKey('label')) {
                  setState(() {
                    _fieldErrors = Map.of(_fieldErrors)..remove('label');
                  });
                }
              },
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _labelSuggestions
                  .map(
                    (suggestion) => ActionChip(
                      label: Text(suggestion),
                      onPressed: _saving
                          ? null
                          : () {
                              _labelController.text = suggestion;
                              setState(() {
                                _fieldErrors = Map.of(_fieldErrors)
                                  ..remove('label');
                              });
                            },
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 16),
            Text('Interval', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              initialValue: _intervals.contains(_intervalMinutes)
                  ? _intervalMinutes
                  : null,
              decoration: InputDecoration(
                labelText: 'Remind every',
                errorText: _fieldErrors['intervalMinutes'],
              ),
              items: _intervals
                  .map(
                    (m) =>
                        DropdownMenuItem<int>(value: m, child: Text('$m min')),
                  )
                  .toList(),
              onChanged: _saving
                  ? null
                  : (value) {
                      if (value != null) {
                        setState(() => _intervalMinutes = value);
                      }
                    },
            ),
            const SizedBox(height: 16),
            Text('Active hours', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _saving ? null : _pickStartTime,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    icon: const Icon(Icons.schedule),
                    label: Text(
                      'Start: ${BreakScheduler.formatMinuteOfDay(_startMinute)}',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _saving ? null : _pickEndTime,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    icon: const Icon(Icons.schedule_outlined),
                    label: Text(
                      'End: ${BreakScheduler.formatMinuteOfDay(_endMinute)}',
                    ),
                  ),
                ),
              ],
            ),
            if (_fieldErrors['timeWindow'] != null) ...[
              const SizedBox(height: 6),
              Text(
                _fieldErrors['timeWindow']!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text('Weekdays', style: theme.textTheme.titleSmall),
                ),
                TextButton(
                  onPressed: _saving
                      ? null
                      : () => setState(() {
                          _daysMask = BreakScheduler.weekdaysMask;
                          _fieldErrors = Map.of(_fieldErrors)
                            ..remove('daysMask');
                        }),
                  child: const Text('Weekdays'),
                ),
                TextButton(
                  onPressed: _saving
                      ? null
                      : () => setState(() {
                          _daysMask = BreakScheduler.everyDayMask;
                          _fieldErrors = Map.of(_fieldErrors)
                            ..remove('daysMask');
                        }),
                  child: const Text('Every day'),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List.generate(7, (index) {
                final selected = (_daysMask & (1 << index)) != 0;
                return FilterChip(
                  label: Text(_weekdayLabels[index]),
                  selected: selected,
                  onSelected: _saving ? null : (_) => _toggleDay(index),
                );
              }),
            ),
            if (_fieldErrors['daysMask'] != null) ...[
              const SizedBox(height: 6),
              Text(
                _fieldErrors['daysMask']!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 16),
            DropdownButtonFormField<String?>(
              initialValue: routines.any((r) => r.id == _routineId)
                  ? _routineId
                  : null,
              decoration: const InputDecoration(labelText: 'Linked routine'),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Quick Reset (2 min)'),
                ),
                ...routines.map(
                  (r) => DropdownMenuItem<String?>(
                    value: r.id,
                    child: Text(r.name),
                  ),
                ),
              ],
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _routineId = value),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                breaksPerDay > 0
                    ? 'About $breaksPerDay breaks per day, first at $firstTimeText'
                    : 'Choose an end time after the start time to see daily breaks.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: SuvaTheme.navy,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (_generalError != null) ...[
              const SizedBox(height: 10),
              Text(
                _generalError!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 18),
            PrimaryButton(
              label: _isEdit ? 'Save changes' : 'Save schedule',
              isLoading: _saving,
              onPressed: _saving ? null : _save,
            ),
            if (_isEdit) ...[
              const SizedBox(height: 10),
              SecondaryButton(
                label: 'Delete schedule',
                icon: Icons.delete_outline,
                onPressed: _saving ? null : _delete,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
