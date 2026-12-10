import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:suvamove/core/notifications/notification_gateway.dart';
import 'package:suvamove/core/theme/suva_tokens.dart';
import 'package:suvamove/core/widgets/success_check.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/core/widgets/suva_sync_chip.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/services/logout_policy.dart';
import 'package:suvamove/data/sync/sync_models.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/presentation/profile/profile_dialogs.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/break_planner_providers.dart';
import 'package:suvamove/providers/daily_checkin_provider.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/haptics_provider.dart';
import 'package:suvamove/providers/profile_providers.dart';
import 'package:suvamove/providers/sync_providers.dart';
import 'package:suvamove/providers/theme_provider.dart';
import 'package:suvamove/providers/voice_guidance_provider.dart';

/// Profile and Settings screen (`/profile`).
class ProfileScreen extends ConsumerStatefulWidget {
  /// Creates a [ProfileScreen].
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _syncingNow = false;

  static const List<(String, String)> _workTypes = [
    ('desk', 'Desk worker'),
    ('student', 'Student'),
    ('driver', 'Driver'),
    ('other', 'Other'),
  ];

  static const List<(String, String)> _themeModes = [
    ('system', 'System'),
    ('light', 'Light'),
    ('dark', 'Dark'),
  ];

  List<String> _parsePainAreas(UserProfile? profile) {
    if (profile == null || profile.painAreasJson.isEmpty) return const [];
    try {
      final decoded = jsonDecode(profile.painAreasJson);
      if (decoded is List) {
        return decoded.whereType<String>().toList();
      }
    } catch (_) {
      // Ignore malformed JSON.
    }
    return const [];
  }

  String _initials(String name, String? email) {
    final trimmed = name.trim();
    if (trimmed.isNotEmpty) {
      final parts = trimmed.split(RegExp(r'\s+'));
      if (parts.length >= 2 && parts[0].isNotEmpty && parts[1].isNotEmpty) {
        return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
      }
      return trimmed[0].toUpperCase();
    }
    if (email != null && email.isNotEmpty) {
      return email[0].toUpperCase();
    }
    return 'S';
  }

  void _showSavedSnack(BuildContext context, [String message = 'Saved']) {
    if (!mounted) return;
    showSuvaSuccessSnackBar(context, message);
  }

  void _showErrorSnack(BuildContext context, String message) {
    if (!mounted) return;
    showSuvaErrorSnackBar(context, message);
  }

  Future<void> _handleSyncNow() async {
    setState(() => _syncingNow = true);
    final res = await ref.read(settingsCommandProvider.notifier).syncNow();
    if (!mounted) return;
    setState(() => _syncingNow = false);
    res.fold(
      onSuccess: (summary) {
        final total = summary.pushed + summary.pulled;
        final text = total == 0
            ? 'Already up to date'
            : 'Synced $total ${total == 1 ? 'change' : 'changes'}';
        _showSavedSnack(context, text);
      },
      onFailure: (failure) => _showErrorSnack(context, failure.message),
    );
  }

  Future<void> _handleLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('Sign out of your SuvaMove account on this phone?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await _runLogout(confirmOfflinePending: false);
  }

  Future<void> _runLogout({required bool confirmOfflinePending}) async {
    final outcome = await ref
        .read(accountCommandProvider.notifier)
        .logout(confirmOfflinePending: confirmOfflinePending);
    if (!mounted) return;

    switch (outcome) {
      case LogoutCompleted():
        context.go('/login');
      case LogoutNeedsOfflineConfirmation(:final warningMessage):
        final force = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Unsynced changes on this phone'),
            content: Text(warningMessage),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Stay signed in'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Log out anyway'),
              ),
            ],
          ),
        );
        if (force == true && mounted) {
          await _runLogout(confirmOfflinePending: true);
        }
      case LogoutFailed(:final failure):
        _showSavedSnack(context, failure.message);
    }
  }

  Future<void> _handleDeleteAccount() async {
    ref.read(accountCommandProvider.notifier).clearError();
    final deleted = await showDeleteAccountDialog(context);
    if (deleted && mounted) {
      context.go('/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = SuvaTokens.of(context);
    final authUser = ref.watch(currentUserProvider);
    final profile = ref.watch(profileProvider).asData?.value ??
        ref.watch(userProfileProvider).asData?.value;
    final themeMode = ref.watch(themeModeProvider);
    final hapticsEnabled = ref.watch(hapticsEnabledProvider);
    final dailyCheckIn = ref.watch(dailyCheckInProvider);
    final voiceGuidanceEnabled = ref.watch(voiceGuidanceEnabledProvider);
    final voiceCountdownEnabled = ref.watch(voiceCountdownEnabledProvider);
    final themePref = themeModeToPrefString(themeMode);
    final syncStatus = ref.watch(syncStatusProvider).asData?.value ??
        const SyncStatus.synced(null);
    final lastSyncedAt = ref.watch(lastSyncedAtProvider).asData?.value;
    final pendingCount = ref.watch(pendingCountProvider).asData?.value ?? 0;
    final failedCount = ref.watch(failedCountProvider).asData?.value ?? 0;
    final permissionStatus =
        ref.watch(notificationPermissionProvider).asData?.value ??
            NotificationPermissionStatus.unknown;
    final versionInfo = ref.watch(appVersionInfoProvider);
    final accountAction = ref.watch(accountCommandProvider);

    final displayName = profile?.displayName ??
        authUser?.displayName ??
        'SuvaMove User';
    final email = authUser?.email ?? '';
    final workType = profile?.workType ?? 'desk';
    final painAreas = _parsePainAreas(profile);
    final remindersEnabled = profile?.remindersEnabled ?? true;

    final lastSyncText = lastSyncedAt != null
        ? DateFormat('d MMM, HH:mm').format(lastSyncedAt.toLocal())
        : 'Not synced yet';

    return Scaffold(
      appBar: AppBar(title: const Text('Profile & settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 48),
        children: [
          if (accountAction.isBusy && accountAction.progressLabel != null) ...[
            SuvaCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(accountAction.progressLabel!)),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          // 1. Header card
          SuvaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: theme.colorScheme.primaryContainer,
                      child: Text(
                        _initials(displayName, email),
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: theme.colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            displayName,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (email.isNotEmpty)
                            Text(
                              email,
                              style: theme.textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SuvaSyncChip(
                  status: syncStatus,
                  onTap: _syncingNow ? null : _handleSyncNow,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 2. About you
          SuvaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('About you', style: theme.textTheme.titleMedium),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Name', style: theme.textTheme.labelMedium),
                          Text(displayName, style: theme.textTheme.bodyLarge),
                        ],
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: () async {
                          final saved = await showEditNameDialog(
                            context,
                            currentName: displayName,
                          );
                          if (saved && context.mounted) {
                            _showSavedSnack(context);
                          }
                        },
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Edit name'),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 24),
                Text('Work type', style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                SuvaChipGroup<String>(
                  items: _workTypes.map((e) => e.$1).toList(),
                  selected: {workType},
                  labelBuilder: (key) => _workTypes
                      .firstWhere((e) => e.$1 == key, orElse: () => (key, key))
                      .$2,
                  onToggle: (selected) async {
                    final res = await ref
                        .read(profileEditProvider.notifier)
                        .updateWorkType(selected);
                    if (!context.mounted) return;
                    res.fold(
                      onSuccess: (_) => _showSavedSnack(context),
                      onFailure: (f) => _showSavedSnack(context, f.message),
                    );
                  },
                ),
                const SizedBox(height: 16),
                Text('Usual stiffness areas', style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                SuvaChipGroup<String>(
                  items: BodyArea.values.map((e) => e.name).toList(),
                  selected: painAreas.toSet(),
                  multiSelect: true,
                  labelBuilder: (key) => BodyArea.fromString(key).label,
                  onToggle: (area) async {
                    final res = await ref
                        .read(profileEditProvider.notifier)
                        .togglePainArea(painAreas, area);
                    if (!context.mounted) return;
                    res.fold(
                      onSuccess: (_) => _showSavedSnack(context),
                      onFailure: (f) => _showSavedSnack(context, f.message),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 3. Appearance
          SuvaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Appearance', style: theme.textTheme.titleMedium),
                SizedBox(height: tokens.spaceXs),
                Text('Theme mode', style: theme.textTheme.bodySmall),
                SizedBox(height: tokens.spaceSm),
                SuvaChipGroup<String>(
                  items: _themeModes.map((e) => e.$1).toList(),
                  selected: {themePref},
                  labelBuilder: (key) => _themeModes
                      .firstWhere((e) => e.$1 == key, orElse: () => (key, key))
                      .$2,
                  onToggle: (pref) async {
                    final res = await ref
                        .read(settingsCommandProvider.notifier)
                        .setThemeModePref(pref);
                    if (!context.mounted) return;
                    res.fold(
                      onSuccess: (_) => _showSavedSnack(context),
                      onFailure: (f) => _showErrorSnack(context, f.message),
                    );
                  },
                ),
                Divider(height: tokens.spaceXl),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Haptic feedback',
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            'Gentle vibration on sliders and saves',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Semantics(
                      label: 'Haptic feedback',
                      toggled: hapticsEnabled,
                      child: SizedBox(
                        height: tokens.minTouchTarget,
                        child: Switch(
                          value: hapticsEnabled,
                          onChanged: (enabled) => ref
                              .read(hapticsEnabledProvider.notifier)
                              .setEnabled(enabled),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Voice guidance',
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Semantics(
                      label: 'Voice guidance',
                      toggled: voiceGuidanceEnabled,
                      child: SizedBox(
                        height: tokens.minTouchTarget,
                        child: Switch(
                          value: voiceGuidanceEnabled,
                          onChanged: (enabled) => ref
                              .read(voiceGuidanceEnabledProvider.notifier)
                              .setEnabled(enabled),
                        ),
                      ),
                    ),
                  ],
                ),
                if (voiceGuidanceEnabled) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '3-2-1 countdown voice',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Semantics(
                        label: '3-2-1 countdown voice',
                        toggled: voiceCountdownEnabled,
                        child: SizedBox(
                          height: tokens.minTouchTarget,
                          child: Switch(
                            value: voiceCountdownEnabled,
                            onChanged: (enabled) => ref
                                .read(voiceCountdownEnabledProvider.notifier)
                                .setEnabled(enabled),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 4. Reminders
          SuvaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Reminders', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Break reminders',
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Semantics(
                      label: 'Break reminders',
                      toggled: remindersEnabled,
                      child: SizedBox(
                        height: 48,
                        child: Switch(
                          value: remindersEnabled,
                          onChanged: (enabled) async {
                            final res = await ref
                                .read(settingsCommandProvider.notifier)
                                .setRemindersEnabled(enabled);
                            if (!context.mounted) return;
                            res.fold(
                              onSuccess: (_) => _showSavedSnack(context),
                              onFailure: (f) =>
                                  _showSavedSnack(context, f.message),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),
                if ((remindersEnabled || dailyCheckIn.enabled) &&
                    permissionStatus == NotificationPermissionStatus.denied) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Notifications are currently blocked for SuvaMove. Open system settings to allow break alerts.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () => ref
                        .read(notificationPermissionProvider.notifier)
                        .openSettings(),
                    child: const Text('Open settings'),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Daily check-in',
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            'How does your body feel today?',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Semantics(
                      label: 'Daily check-in',
                      toggled: dailyCheckIn.enabled,
                      child: SizedBox(
                        height: 48,
                        child: Switch(
                          value: dailyCheckIn.enabled,
                          onChanged: (enabled) async {
                            if (enabled &&
                                permissionStatus !=
                                    NotificationPermissionStatus.granted) {
                              final allow = await showDialog<bool>(
                                context: context,
                                builder: (dialogContext) => AlertDialog(
                                  title: const Text('Allow check-in reminders?'),
                                  content: const Text(
                                    'SuvaMove uses local notifications to send a gentle daily check-in reminder. Nothing is sent over the network.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.of(dialogContext).pop(false),
                                      child: const Text('Not now'),
                                    ),
                                    FilledButton(
                                      onPressed: () =>
                                          Navigator.of(dialogContext).pop(true),
                                      child: const Text('Allow'),
                                    ),
                                  ],
                                ),
                              );
                              if (allow == true && context.mounted) {
                                await ref
                                    .read(
                                      notificationPermissionProvider.notifier,
                                    )
                                    .request();
                              }
                            }
                            await ref
                                .read(dailyCheckInProvider.notifier)
                                .setEnabled(enabled);
                            if (context.mounted) _showSavedSnack(context);
                          },
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Check-in time',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: dailyCheckIn.timeOfDay,
                        );
                        if (picked != null) {
                          await ref
                              .read(dailyCheckInProvider.notifier)
                              .setTime(picked);
                          if (context.mounted) _showSavedSnack(context);
                        }
                      },
                      child: Text(dailyCheckIn.timeOfDay.format(context)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () => context.go('/breaks'),
                    icon: const Icon(Icons.notifications_active_outlined),
                    label: const Text('Manage break schedules'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 5. Data and sync
          SuvaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Data and sync', style: theme.textTheme.titleMedium),
                SizedBox(height: tokens.spaceSm),
                Text(
                  'Last synced: $lastSyncText',
                  style: theme.textTheme.bodyMedium?.tabular,
                ),
                SizedBox(height: tokens.spaceXs),
                Text(
                  'Pending local changes: $pendingCount',
                  style: theme.textTheme.bodyMedium?.tabular,
                ),
                if (failedCount > 0) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Failed sync items: $failedCount',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w700,
                    ).tabular,
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  'Your data is saved on this phone and synced when you are online.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                SecondaryButton(
                  label: failedCount > 0
                      ? 'Retry failed ($failedCount)'
                      : 'Sync now',
                  icon: Icons.sync,
                  isLoading: _syncingNow,
                  onPressed: _syncingNow ? null : _handleSyncNow,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 6. Safety
          SuvaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Safety', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(
                  'SuvaMove offers general stiffness relief, not medical advice. Stop if anything feels sharp, and see a doctor if pain is severe or keeps coming back.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () => showDisclaimerDialog(context),
                    child: const Text('Read full disclaimer'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 7. About
          SuvaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('About', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(
                  '${versionInfo.appName} · Version ${versionInfo.version}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Exercise illustrations: see credits',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () => showCreditsDialog(context),
                    child: const Text('View credits'),
                  ),
                ),
                if (kDebugMode) ...[
                  const Divider(),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: () => context.push('/gallery'),
                      icon: const Icon(Icons.widgets_outlined),
                      label: const Text('Component gallery (Debug)'),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 8. Account
          SuvaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Account', style: theme.textTheme.titleMedium),
                const SizedBox(height: 12),
                SecondaryButton(
                  label: 'Log out',
                  icon: Icons.logout,
                  isLoading: accountAction.isBusy,
                  onPressed: accountAction.isBusy ? null : _handleLogout,
                ),
                const SizedBox(height: 10),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: theme.colorScheme.error,
                  ),
                  onPressed:
                      accountAction.isBusy ? null : _handleDeleteAccount,
                  icon: const Icon(Icons.delete_forever_outlined),
                  label: const Text('Delete account'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
