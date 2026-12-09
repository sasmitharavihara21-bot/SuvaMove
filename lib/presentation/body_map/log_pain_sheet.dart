import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/services/haptics.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/theme/suva_tokens.dart';
import 'package:suvamove/core/utils/validators.dart';
import 'package:suvamove/core/widgets/success_check.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/core/widgets/suva_pain_slider.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/domain/models/domain_records.dart';
import 'package:suvamove/providers/domain_providers.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/providers/routine_library_providers.dart';

enum _WhenOption { now, earlierToday, yesterday, custom }

/// Opens the [LogPainBottomSheet] for [zone] (or editing [existingEntry]).
Future<void> showLogPainSheet(
  BuildContext context, {
  required BodyMapZone zone,
  PainEntry? existingEntry,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => LogPainBottomSheet(
      zone: zone,
      existingEntry: existingEntry,
    ),
  );
}

/// Bottom sheet for creating, editing, or deleting a pain check-in.
class LogPainBottomSheet extends ConsumerStatefulWidget {
  /// Creates a [LogPainBottomSheet].
  const LogPainBottomSheet({
    required this.zone,
    this.existingEntry,
    super.key,
  });

  /// Selected body zone.
  final BodyMapZone zone;

  /// Existing entry when opened in edit mode.
  final PainEntry? existingEntry;

  @override
  ConsumerState<LogPainBottomSheet> createState() => _LogPainBottomSheetState();
}

class _LogPainBottomSheetState extends ConsumerState<LogPainBottomSheet> {
  static const Map<String, ({String name, String duration})> _presetFallback = {
    'preset_neck_release': (name: 'Neck release', duration: '5 min'),
    'preset_shoulder_unwind': (name: 'Shoulder unwind', duration: '5 min'),
    'preset_desk_reset': (name: 'Desk reset', duration: '5 min'),
    'preset_lower_back_relief': (name: 'Lower back relief', duration: '6 min'),
    'preset_wrist_care': (name: 'Wrist care', duration: '4 min'),
    'preset_leg_reset': (name: 'Leg reset', duration: '5 min'),
  };

  PainEntry? _lastEntry;
  bool _defaultsSeeded = false;
  late int _painLevel;
  late BodySide _side;
  PainType? _painType;
  late Set<String> _selectedTriggers;
  late final TextEditingController _notesController;
  _WhenOption _whenOption = _WhenOption.now;
  DateTime? _customDateTime;

  String? _painTypeError;
  String? _triggerError;
  String? _notesError;
  String? _whenError;
  String? _submitError;

  bool get _isEdit => widget.existingEntry != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingEntry;
    if (existing != null) {
      _painLevel = existing.painLevel;
      _side = BodySide.fromString(existing.side);
      _painType = PainType.fromString(existing.painType);
      _selectedTriggers =
          PainTrigger.decodeJsonList(existing.triggersJson).toSet();
      _notesController = TextEditingController(text: existing.note ?? '');
      _whenOption = _WhenOption.custom;
      _customDateTime = existing.loggedAt.toLocal();
    } else {
      final latestMap = ref.read(latestPainPerAreaProvider).asData?.value;
      final last = latestMap?[widget.zone.libraryArea.name];
      _lastEntry = last;
      _defaultsSeeded = last != null;
      _painLevel = last?.painLevel ?? 5;
      _side = BodySide.both;
      _painType = last != null ? PainType.fromString(last.painType) : null;
      _selectedTriggers = <String>{};
      _notesController = TextEditingController();
    }
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  void _applySameAsLastTime() {
    final last = _lastEntry;
    if (last == null) return;
    AppHaptics.selection();
    setState(() {
      _painLevel = last.painLevel;
      _side = BodySide.fromString(last.side);
      _painType = PainType.fromString(last.painType);
      _selectedTriggers = PainTrigger.decodeJsonList(last.triggersJson).toSet();
      _painTypeError = null;
      _triggerError = null;
    });
  }

  void _toggleTrigger(PainTrigger trigger) {
    setState(() {
      if (_selectedTriggers.contains(trigger.key)) {
        _selectedTriggers.remove(trigger.key);
        _triggerError = null;
        AppHaptics.selection();
      } else if (_selectedTriggers.length >= PainTrigger.maxPerEntry) {
        _triggerError = 'You can select up to 3 triggers.';
        AppHaptics.warning();
      } else {
        _selectedTriggers.add(trigger.key);
        _triggerError = null;
        AppHaptics.selection();
      }
    });
  }

  DateTime _resolveLoggedAt(DateTime now) {
    final localNow = now.toLocal();
    return switch (_whenOption) {
      _WhenOption.now => now,
      _WhenOption.earlierToday => DateTime(
          localNow.year,
          localNow.month,
          localNow.day,
          (localNow.hour - 3).clamp(0, 23),
          localNow.minute,
        ).toUtc(),
      _WhenOption.yesterday =>
        localNow.subtract(const Duration(days: 1)).toUtc(),
      _WhenOption.custom => (_customDateTime ?? localNow).toUtc(),
    };
  }

  Future<void> _pickCustomDateTime() async {
    final now = ref.read(clockProvider)().toLocal();
    final initial = _customDateTime ?? now;
    final date = await showDatePicker(
      context: context,
      initialDate: initial.isAfter(now) ? now : initial,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now,
    );
    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;

    setState(() {
      _whenOption = _WhenOption.custom;
      _customDateTime = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
      _whenError = _customDateTime!.isAfter(now)
          ? 'Logged time cannot be in the future.'
          : null;
    });
  }

  void _showPostSaveFeedback({
    required BuildContext context,
    required ScaffoldMessengerState? messenger,
    required GoRouter? router,
    required DateTime now,
    required DateTime loggedAt,
  }) {
    final savedText = _isEdit ? 'Entry updated' : 'Entry saved';
    if (_painLevel < 4) {
      showSuvaSuccessSnackBar(context, savedText);
      return;
    }

    final summaries = ref.read(routineSummariesProvider).asData?.value;
    final availableIds = summaries?.map((s) => s.routine.id).toSet();
    final suggestion = ref.read(recommendationServiceProvider).suggest(
          recentPain: [
            PainRecord(
              id: 'saved_checkin',
              bodyArea: widget.zone.libraryArea.name,
              painLevel: _painLevel,
              loggedAt: loggedAt,
            ),
          ],
          workType: null,
          now: now,
          availableRoutineIds: availableIds,
        );

    final matched = summaries
        ?.where((s) => s.routine.id == suggestion.routineId)
        .firstOrNull;
    final durationCalc = ref.read(routineDurationCalculatorProvider);
    final fallback = _presetFallback[suggestion.routineId] ??
        (name: 'Desk reset', duration: '5 min');
    final routineName = matched?.routine.name ?? fallback.name;
    final durationLabel = matched != null
        ? durationCalc.formatDuration(matched.totalDurationSeconds)
        : fallback.duration;

    AppHaptics.success();
    if (messenger == null) return;
    final theme = Theme.of(context);
    final tokens = SuvaTokens.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 6),
        content: Semantics(
          liveRegion: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const SuccessCheck(size: 22),
                  SizedBox(width: tokens.spaceMd),
                  Expanded(child: Text(savedText)),
                  Semantics(
                    label: 'Dismiss',
                    button: true,
                    child: IconButton(
                      constraints: BoxConstraints(
                        minWidth: tokens.minTouchTarget,
                        minHeight: tokens.minTouchTarget,
                      ),
                      tooltip: 'Dismiss',
                      onPressed: () => messenger.hideCurrentSnackBar(),
                      icon: Icon(
                        Icons.close,
                        size: 18,
                        color: theme.colorScheme.onInverseSurface,
                      ),
                    ),
                  ),
                ],
              ),
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: Size(
                    tokens.minTouchTarget,
                    tokens.minTouchTarget,
                  ),
                  foregroundColor: theme.colorScheme.inversePrimary,
                  padding: EdgeInsets.symmetric(horizontal: tokens.spaceXs),
                ),
                onPressed: () {
                  messenger.hideCurrentSnackBar();
                  if (router != null) {
                    router.push('/session/${suggestion.routineId}');
                  }
                },
                child: Text('Try $routineName · $durationLabel'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    final now = ref.read(clockProvider)();
    final loggedAt = _resolveLoggedAt(now);

    final typeErr =
        _painType == null ? 'Please select how the pain feels.' : null;
    final notesErr = Validators.notes(_notesController.text);
    final whenErr = loggedAt.isAfter(now)
        ? 'Logged time cannot be in the future.'
        : null;

    setState(() {
      _painTypeError = typeErr;
      _notesError = notesErr;
      _whenError = whenErr;
      _submitError = null;
    });

    if (typeErr != null || notesErr != null || whenErr != null) {
      AppHaptics.warning();
      return;
    }

    final triggers = _selectedTriggers.toList();
    final notifier = ref.read(painCommandProvider.notifier);
    final Result<Object?> result;
    if (_isEdit) {
      result = await notifier.updateEntry(
        id: widget.existingEntry!.id,
        bodyArea: widget.zone.libraryArea.name,
        side: _side.name,
        painLevel: _painLevel,
        painType: _painType!.name,
        note: _notesController.text,
        triggers: triggers,
        loggedAt: loggedAt,
      );
    } else {
      result = await notifier.create(
        bodyArea: widget.zone.libraryArea.name,
        side: _side.name,
        painLevel: _painLevel,
        painType: _painType!.name,
        note: _notesController.text,
        triggers: triggers,
        loggedAt: loggedAt,
      );
    }

    if (!mounted) return;
    result.fold(
      onSuccess: (_) {
        final messenger = ScaffoldMessenger.maybeOf(context);
        final router = GoRouter.maybeOf(context);
        _showPostSaveFeedback(
          context: context,
          messenger: messenger,
          router: router,
          now: now,
          loggedAt: loggedAt,
        );
        Navigator.of(context).pop();
      },
      onFailure: (failure) {
        AppHaptics.warning();
        setState(() => _submitError = _extractErrorMessage(failure));
      },
    );
  }

  String _extractErrorMessage(AppFailure failure) {
    if (failure is ValidationFailure && failure.fieldErrors.isNotEmpty) {
      return failure.fieldErrors.values.first;
    }
    return failure.message;
  }

  Future<void> _confirmAndDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete entry?'),
        content: const Text(
          'This check-in will be removed from your pain history.',
        ),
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

    final result = await ref
        .read(painCommandProvider.notifier)
        .deleteEntry(widget.existingEntry!.id);

    if (!mounted) return;
    result.fold(
      onSuccess: (_) {
        Navigator.of(context).pop();
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Entry deleted')),
        );
      },
      onFailure: (failure) {
        setState(() => _submitError = failure.message);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_isEdit && !_defaultsSeeded) {
      final latestMap = ref.watch(latestPainPerAreaProvider).asData?.value;
      if (latestMap != null) {
        _defaultsSeeded = true;
        final last = latestMap[widget.zone.libraryArea.name];
        if (last != null) {
          _lastEntry = last;
          _painLevel = last.painLevel;
          _painType = PainType.fromString(last.painType);
        }
      }
    }

    final theme = Theme.of(context);
    final tokens = SuvaTokens.of(context);
    final isLoading = ref.watch(painCommandProvider).isLoading;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.88;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 12 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.zone.label,
                    style: theme.textTheme.headlineSmall,
                  ),
                ),
                Semantics(
                  label: 'Close',
                  button: true,
                  child: IconButton(
                    constraints: BoxConstraints(
                      minWidth: tokens.minTouchTarget,
                      minHeight: tokens.minTouchTarget,
                    ),
                    onPressed: isLoading
                        ? null
                        : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ),
              ],
            ),
            if (!_isEdit && _lastEntry != null) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: ActionChip(
                  avatar: const Icon(Icons.history, size: 18),
                  label: const Text('Same as last time'),
                  onPressed: isLoading ? null : _applySameAsLastTime,
                ),
              ),
              SizedBox(height: tokens.spaceXs),
            ],
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_submitError != null) ...[
                      SizedBox(height: tokens.spaceSm),
                      Semantics(
                        liveRegion: true,
                        child: Container(
                          padding: EdgeInsets.all(tokens.spaceMd),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.error
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(tokens.radiusSm),
                            border: Border.all(color: theme.colorScheme.error),
                          ),
                          child: Text(
                            _submitError!,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.error,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                    SizedBox(height: tokens.spaceMd),
                    Text(
                      'How strong is it?',
                      style: theme.textTheme.titleSmall,
                    ),
                    SizedBox(height: tokens.spaceSm),
                    SuvaPainSlider(
                      value: _painLevel,
                      enabled: !isLoading,
                      onChanged: (v) => setState(() => _painLevel = v),
                    ),
                    if (_painLevel >= 8) ...[
                      SizedBox(height: tokens.spaceSm),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: SuvaTheme.coral.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.health_and_safety_outlined,
                              size: 18,
                              color: theme.colorScheme.error,
                            ),
                            SizedBox(width: tokens.spaceSm),
                            Expanded(
                              child: Text(
                                'Severe or repeated high pain? See a doctor.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.error,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    SizedBox(height: tokens.spaceLg),
                    Text('Side', style: theme.textTheme.titleSmall),
                    const SizedBox(height: 6),
                    SuvaChipGroup<BodySide>(
                      items: BodySide.values,
                      selected: {_side},
                      labelBuilder: (s) => s.label,
                      onToggle: (s) {
                        if (!isLoading) setState(() => _side = s);
                      },
                    ),
                    SizedBox(height: tokens.spaceLg),
                    Text('How does it feel?', style: theme.textTheme.titleSmall),
                    const SizedBox(height: 6),
                    SuvaChipGroup<PainType>(
                      items: PainType.values,
                      selected: _painType != null ? {_painType!} : const {},
                      labelBuilder: (p) => p.label,
                      onToggle: (p) {
                        if (!isLoading) {
                          setState(() {
                            _painType = p;
                            _painTypeError = null;
                          });
                        }
                      },
                    ),
                    if (_painTypeError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          _painTypeError!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.error,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    SizedBox(height: tokens.spaceLg),
                    Text(
                      'Triggers (optional, max 3)',
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: tokens.spaceSm,
                      runSpacing: tokens.spaceSm,
                      children: PainTrigger.values.map((trigger) {
                        final selected =
                            _selectedTriggers.contains(trigger.key);
                        return ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 44),
                          child: FilterChip(
                            label: Text(trigger.label),
                            selected: selected,
                            onSelected: isLoading
                                ? null
                                : (_) => _toggleTrigger(trigger),
                          ),
                        );
                      }).toList(),
                    ),
                    if (_triggerError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          _triggerError!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.error,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    SizedBox(height: tokens.spaceLg),
                    Text('When', style: theme.textTheme.titleSmall),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: tokens.spaceSm,
                      runSpacing: tokens.spaceSm,
                      children: [
                        ChoiceChip(
                          label: const Text('Now'),
                          selected: _whenOption == _WhenOption.now,
                          onSelected: isLoading
                              ? null
                              : (_) => setState(() {
                                    _whenOption = _WhenOption.now;
                                    _whenError = null;
                                  }),
                        ),
                        ChoiceChip(
                          label: const Text('Earlier today'),
                          selected: _whenOption == _WhenOption.earlierToday,
                          onSelected: isLoading
                              ? null
                              : (_) => setState(() {
                                    _whenOption = _WhenOption.earlierToday;
                                    _whenError = null;
                                  }),
                        ),
                        ChoiceChip(
                          label: const Text('Yesterday'),
                          selected: _whenOption == _WhenOption.yesterday,
                          onSelected: isLoading
                              ? null
                              : (_) => setState(() {
                                    _whenOption = _WhenOption.yesterday;
                                    _whenError = null;
                                  }),
                        ),
                        ChoiceChip(
                          label: const Text('Custom'),
                          selected: _whenOption == _WhenOption.custom,
                          onSelected:
                              isLoading ? null : (_) => _pickCustomDateTime(),
                        ),
                      ],
                    ),
                    if (_whenError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          _whenError!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.error,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    SizedBox(height: tokens.spaceLg),
                    SuvaTextField(
                      label: 'Notes (optional)',
                      controller: _notesController,
                      enabled: !isLoading,
                      maxLines: 3,
                      hintText: 'What triggered it or what helps?',
                      errorText: _notesError,
                      onChanged: (value) {
                        setState(() {
                          _notesError = Validators.notes(value);
                        });
                      },
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${_notesController.text.length}/300',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: _notesController.text.length > 300
                                ? theme.colorScheme.error
                                : theme.colorScheme.onSurfaceVariant,
                          ).tabular,
                        ),
                      ),
                    ),
                    if (_isEdit) ...[
                      SizedBox(height: tokens.spaceSm),
                      TextButton(
                        onPressed: isLoading ? null : _confirmAndDelete,
                        child: Text(
                          'Delete',
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
                    ],
                    SizedBox(height: tokens.spaceSm),
                  ],
                ),
              ),
            ),
            SizedBox(height: tokens.spaceSm),
            PrimaryButton(
              label: _isEdit ? 'Update entry' : 'Save entry',
              isLoading: isLoading,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
