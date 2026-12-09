import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';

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
  late int _painLevel;
  late BodySide _side;
  PainType? _painType;
  late final TextEditingController _notesController;
  _WhenOption _whenOption = _WhenOption.now;
  DateTime? _customDateTime;

  String? _painTypeError;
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
      _notesController = TextEditingController(text: existing.note ?? '');
      _whenOption = _WhenOption.custom;
      _customDateTime = existing.loggedAt.toLocal();
    } else {
      _painLevel = 5;
      _side = BodySide.both;
      _painType = null;
      _notesController = TextEditingController();
    }
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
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
      _WhenOption.yesterday => localNow.subtract(const Duration(days: 1)).toUtc(),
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
        loggedAt: loggedAt,
      );
    } else {
      result = await notifier.create(
        bodyArea: widget.zone.libraryArea.name,
        side: _side.name,
        painLevel: _painLevel,
        painType: _painType!.name,
        note: _notesController.text,
        loggedAt: loggedAt,
      );
    }

    if (!mounted) return;
    result.fold(
      onSuccess: (_) {
        showSuvaSuccessSnackBar(
          context,
          _isEdit ? 'Entry updated' : 'Entry saved',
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
        ScaffoldMessenger.of(context).showSnackBar(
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
    final theme = Theme.of(context);
    final isLoading = ref.watch(painCommandProvider).isLoading;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottomInset),
      child: SingleChildScrollView(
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
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    onPressed: isLoading
                        ? null
                        : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ),
              ],
            ),
            if (_submitError != null) ...[
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.error.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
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
            const SizedBox(height: 12),
            Text(
              'How strong is it?',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            SuvaPainSlider(
              value: _painLevel,
              enabled: !isLoading,
              onChanged: (v) => setState(() => _painLevel = v),
            ),
            if (_painLevel >= 8) ...[
              const SizedBox(height: 8),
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
                    const SizedBox(width: 8),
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
            const SizedBox(height: 16),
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
            const SizedBox(height: 16),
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
            const SizedBox(height: 16),
            Text('When', style: theme.textTheme.titleSmall),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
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
                  onSelected: isLoading ? null : (_) => _pickCustomDateTime(),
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
            const SizedBox(height: 16),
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
            const SizedBox(height: 16),
            PrimaryButton(
              label: _isEdit ? 'Update entry' : 'Save entry',
              isLoading: isLoading,
              onPressed: _submit,
            ),
            if (_isEdit) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: isLoading ? null : _confirmAndDelete,
                child: Text(
                  'Delete',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
