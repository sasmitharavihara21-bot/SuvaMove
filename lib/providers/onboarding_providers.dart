import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/utils/validators.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/repository_providers.dart';

/// Immutable state for the 3-step `/onboarding` wizard.
class OnboardingState {
  /// Creates an [OnboardingState].
  const OnboardingState({
    this.step = 0,
    this.displayName = '',
    this.workType = 'desk',
    this.painAreas = const {},
    this.disclaimerChecked = false,
    this.remindersEnabled = true,
    this.nameError,
    this.isSaving = false,
    this.saveFailure,
  });

  /// Total number of onboarding steps.
  static const int totalSteps = 3;

  /// Zero-based step index (`0..2`).
  final int step;

  /// Display name entered on Step 1 (`2–50` chars).
  final String displayName;

  /// Selected work type key (`desk`, `student`, `driver`, `other`).
  final String workType;

  /// Selected usual stiffness body area keys.
  final Set<String> painAreas;

  /// Whether the Step 3 medical disclaimer checkbox is ticked.
  final bool disclaimerChecked;

  /// Whether break reminders should be enabled in the user profile.
  final bool remindersEnabled;

  /// Inline validation error for [displayName], if any.
  final String? nameError;

  /// Whether onboarding completion is currently saving.
  final bool isSaving;

  /// Failure from the last save attempt, if any.
  final AppFailure? saveFailure;

  /// Whether the current step offers a Skip action (steps 1 and 2 only).
  bool get canSkip => step == 0 || step == 1;

  /// Whether `"Get started"` on Step 3 is enabled.
  bool get canFinish => step == 2 && disclaimerChecked && !isSaving;

  /// Returns a copy with updated fields.
  OnboardingState copyWith({
    int? step,
    String? displayName,
    String? workType,
    Set<String>? painAreas,
    bool? disclaimerChecked,
    bool? remindersEnabled,
    String? nameError,
    bool clearNameError = false,
    bool? isSaving,
    AppFailure? saveFailure,
    bool clearSaveFailure = false,
  }) {
    return OnboardingState(
      step: step ?? this.step,
      displayName: displayName ?? this.displayName,
      workType: workType ?? this.workType,
      painAreas: painAreas ?? this.painAreas,
      disclaimerChecked: disclaimerChecked ?? this.disclaimerChecked,
      remindersEnabled: remindersEnabled ?? this.remindersEnabled,
      nameError: clearNameError ? null : (nameError ?? this.nameError),
      isSaving: isSaving ?? this.isSaving,
      saveFailure: clearSaveFailure ? null : (saveFailure ?? this.saveFailure),
    );
  }
}

/// Notifier preserving 3-step onboarding answers across rebuilds and rotation.
class OnboardingNotifier extends Notifier<OnboardingState> {
  @override
  OnboardingState build() {
    final user = ref.read(currentUserProvider);
    final profile = ref.read(userProfileProvider).asData?.value;

    final seedName = (profile?.displayName.trim().isNotEmpty ?? false)
        ? profile!.displayName.trim()
        : (user?.displayName?.trim() ?? '');

    final seedWorkType = (profile?.workType.trim().isNotEmpty ?? false)
        ? profile!.workType.trim()
        : 'desk';

    final seedAreas = <String>{};
    if (profile != null && profile.painAreasJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(profile.painAreasJson);
        if (decoded is List) {
          seedAreas.addAll(decoded.whereType<String>());
        }
      } catch (_) {
        // Ignore malformed JSON.
      }
    }

    return OnboardingState(
      displayName: seedName,
      workType: seedWorkType,
      painAreas: seedAreas,
      remindersEnabled: profile?.remindersEnabled ?? true,
    );
  }

  /// Updates the Step 1 display name and clears inline errors.
  void setDisplayName(String value) {
    state = state.copyWith(
      displayName: value,
      clearNameError: true,
      clearSaveFailure: true,
    );
  }

  /// Updates the Step 2 work type key.
  void setWorkType(String workType) {
    state = state.copyWith(workType: workType, clearSaveFailure: true);
  }

  /// Toggles [area] in the Step 2 multi-select stiffness areas set.
  void togglePainArea(String area) {
    final next = Set<String>.from(state.painAreas);
    if (!next.remove(area)) {
      next.add(area);
    }
    state = state.copyWith(painAreas: next, clearSaveFailure: true);
  }

  /// Updates the Step 3 disclaimer checkbox.
  void setDisclaimerChecked(bool checked) {
    state = state.copyWith(
      disclaimerChecked: checked,
      clearSaveFailure: true,
    );
  }

  /// Updates the Step 3 break reminders profile preference (no OS permission prompt).
  void setRemindersEnabled(bool enabled) {
    state = state.copyWith(
      remindersEnabled: enabled,
      clearSaveFailure: true,
    );
  }

  /// Validates the current step and moves to the next step if valid.
  bool nextStep() {
    if (state.step == 0) {
      final err = Validators.name(state.displayName);
      if (err != null) {
        state = state.copyWith(nameError: err);
        return false;
      }
    }
    if (state.step < OnboardingState.totalSteps - 1) {
      state = state.copyWith(
        step: state.step + 1,
        clearNameError: true,
        clearSaveFailure: true,
      );
      return true;
    }
    return false;
  }

  /// Returns to the previous step when `step > 0`.
  void previousStep() {
    if (state.step > 0) {
      state = state.copyWith(
        step: state.step - 1,
        clearNameError: true,
        clearSaveFailure: true,
      );
    }
  }

  /// Skips the current optional step (allowed on Steps 1 and 2 only), keeping
  /// sensible defaults.
  void skipStep() {
    if (!state.canSkip) return;
    if (state.step == 0) {
      final currentValid = Validators.name(state.displayName) == null;
      final fallbackName = currentValid
          ? state.displayName.trim()
          : ((ref.read(currentUserProvider)?.displayName?.trim().isNotEmpty ??
                  false)
              ? ref.read(currentUserProvider)!.displayName!.trim()
              : 'SuvaMove User');
      state = state.copyWith(
        step: 1,
        displayName: fallbackName,
        clearNameError: true,
        clearSaveFailure: true,
      );
      return;
    }
    if (state.step == 1) {
      state = state.copyWith(
        step: 2,
        clearSaveFailure: true,
      );
    }
  }

  /// Completes onboarding in a single [ProfileRepository.completeOnboarding] write.
  Future<Result<void>> complete() async {
    if (!state.disclaimerChecked) {
      const failure = ValidationFailure(
        fieldErrors: {
          'disclaimer':
              'Please confirm you understand SuvaMove is not medical advice.',
        },
        message: 'Please tick "I understand" before continuing.',
      );
      state = state.copyWith(saveFailure: failure);
      return const Failure(failure);
    }

    final nameErr = Validators.name(state.displayName);
    if (nameErr != null) {
      final failure = ValidationFailure(
        fieldErrors: {'displayName': nameErr},
        message: nameErr,
      );
      state = state.copyWith(
        step: 0,
        nameError: nameErr,
        saveFailure: failure,
      );
      return Failure(failure);
    }

    state = state.copyWith(isSaving: true, clearSaveFailure: true);

    final now = ref.read(clockProvider)();
    final sortedAreas = state.painAreas.toList()..sort();
    final res = await ref.read(profileRepositoryProvider).completeOnboarding(
          displayName: state.displayName,
          workType: state.workType,
          painAreas: sortedAreas,
          remindersEnabled: state.remindersEnabled,
          acceptedAt: now,
        );

    res.fold(
      onSuccess: (_) => state = state.copyWith(
        isSaving: false,
        clearSaveFailure: true,
      ),
      onFailure: (failure) => state = state.copyWith(
        isSaving: false,
        saveFailure: failure,
      ),
    );
    return res;
  }
}

/// Provides [OnboardingNotifier].
final onboardingProvider =
    NotifierProvider<OnboardingNotifier, OnboardingState>(
  OnboardingNotifier.new,
);
