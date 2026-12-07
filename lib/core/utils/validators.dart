/// Reusable form and repository validators returning user-friendly error
/// strings, or `null` when the input is valid.
abstract final class Validators {
  static final RegExp _emailRegex = RegExp(
    r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$',
  );
  static final RegExp _letterRegex = RegExp(r'[A-Za-z]');
  static final RegExp _digitRegex = RegExp(r'[0-9]');

  /// Validates that [value] is non-null and not blank.
  static String? requiredField(String? value, {String fieldName = 'This field'}) {
    if (value == null || value.trim().isEmpty) {
      return '$fieldName is required.';
    }
    return null;
  }

  /// Validates an email address.
  static String? email(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Email is required.';
    }
    if (!_emailRegex.hasMatch(trimmed)) {
      return 'Please enter a valid email address.';
    }
    return null;
  }

  /// Validates a password (>= 8 characters, at least one letter and one digit).
  static String? password(String? value) {
    final raw = value ?? '';
    if (raw.isEmpty) {
      return 'Password is required.';
    }
    if (raw.length < 8) {
      return 'Password must be at least 8 characters long.';
    }
    if (!_letterRegex.hasMatch(raw) || !_digitRegex.hasMatch(raw)) {
      return 'Password must include at least one letter and one number.';
    }
    return null;
  }

  /// Validates a person's display name (2 to 50 characters).
  static String? name(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Name is required.';
    }
    if (trimmed.length < 2 || trimmed.length > 50) {
      return 'Name must be between 2 and 50 characters.';
    }
    return null;
  }

  /// Validates a pain level on the 0 to 10 scale.
  static String? painLevel(int? value) {
    if (value == null) {
      return 'Pain level is required.';
    }
    if (value < 0 || value > 10) {
      return 'Pain level must be between 0 and 10.';
    }
    return null;
  }

  /// Validates a routine name (2 to 40 characters).
  static String? routineName(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Routine name is required.';
    }
    if (trimmed.length < 2 || trimmed.length > 40) {
      return 'Routine name must be between 2 and 40 characters.';
    }
    return null;
  }

  /// Validates an exercise duration in seconds (5 to 600 seconds).
  static String? exerciseDuration(int? value) {
    if (value == null) {
      return 'Exercise duration is required.';
    }
    if (value < 5 || value > 600) {
      return 'Duration must be between 5 and 600 seconds.';
    }
    return null;
  }

  /// Validates optional notes (at most 300 characters).
  static String? notes(String? value) {
    if (value == null) {
      return null;
    }
    if (value.trim().length > 300) {
      return 'Notes must be 300 characters or fewer.';
    }
    return null;
  }

  /// Validates a break reminder interval in minutes (15 to 240 minutes).
  static String? breakInterval(int? value) {
    if (value == null) {
      return 'Break interval is required.';
    }
    if (value < 15 || value > 240) {
      return 'Break interval must be between 15 and 240 minutes.';
    }
    return null;
  }

  /// Validates that [endMinutes] is strictly after [startMinutes] within a day.
  static String? endAfterStart(int startMinutes, int endMinutes) {
    if (startMinutes < 0 ||
        startMinutes >= 1440 ||
        endMinutes < 0 ||
        endMinutes >= 1440) {
      return 'Start and end times must be valid times of day.';
    }
    if (endMinutes <= startMinutes) {
      return 'End time must be after start time.';
    }
    return null;
  }
}
