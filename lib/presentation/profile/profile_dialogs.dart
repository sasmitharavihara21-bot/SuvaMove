import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/providers/profile_providers.dart';

/// Opens a dialog to edit the user's display name (`2–50` chars).
Future<bool> showEditNameDialog(
  BuildContext context, {
  required String currentName,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _EditNameDialog(currentName: currentName),
  );
  return result ?? false;
}

class _EditNameDialog extends ConsumerStatefulWidget {
  const _EditNameDialog({required this.currentName});

  final String currentName;

  @override
  ConsumerState<_EditNameDialog> createState() => _EditNameDialogState();
}

class _EditNameDialogState extends ConsumerState<_EditNameDialog> {
  late final TextEditingController _controller;
  String? _errorText;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _errorText = null;
    });
    final res = await ref
        .read(profileEditProvider.notifier)
        .updateDisplayName(_controller.text);
    if (!mounted) return;
    res.fold(
      onSuccess: (_) => Navigator.of(context).pop(true),
      onFailure: (failure) {
        setState(() {
          _saving = false;
          if (failure is ValidationFailure) {
            _errorText =
                failure.fieldErrors['displayName'] ?? failure.message;
          } else {
            _errorText = failure.message;
          }
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit name'),
      content: SingleChildScrollView(
        child: SuvaTextField(
          label: 'Display name',
          controller: _controller,
          errorText: _errorText,
          enabled: !_saving,
          onChanged: (_) {
            if (_errorText != null) setState(() => _errorText = null);
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ],
    );
  }
}

/// Shows the full medical safety disclaimer dialog.
Future<void> showDisclaimerDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Safety disclaimer'),
      content: const SingleChildScrollView(
        child: Text(
          'SuvaMove offers general stiffness relief, not medical advice. '
          'It does not diagnose, treat, or cure any medical condition.\n\n'
          'Stop immediately if anything feels sharp, causes numbness, tingling, '
          'or dizziness, and consult a qualified doctor or physiotherapist if '
          'pain is severe or keeps coming back.',
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

/// Shows the Exercise Illustrations & Licences credits dialog.
Future<void> showCreditsDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Illustration credits'),
      content: const SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'SuvaMove exercise and body-map illustrations:',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            SizedBox(height: 10),
            Text(
              '• Body map silhouette & zone vectors — SuvaMove original SVG assets (placeholder licence: CC-BY 4.0 / Proprietary).',
            ),
            SizedBox(height: 8),
            Text(
              '• Mobility exercise illustrations (28 movements) — Placeholder vector illustrations (source & licence attribution to be finalised prior to store release).',
            ),
            SizedBox(height: 8),
            Text(
              '• UI iconography — Material Symbols / Material Icons (Apache License 2.0).',
            ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

/// Opens the permanent account deletion confirmation dialog requiring the user
/// to type `DELETE` (and re-enter their password if Firebase requires recent login).
///
/// Returns `true` only if the account was completely deleted.
Future<bool> showDeleteAccountDialog(BuildContext context) async {
  final deleted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _DeleteAccountDialog(),
  );
  return deleted ?? false;
}

class _DeleteAccountDialog extends ConsumerStatefulWidget {
  const _DeleteAccountDialog();

  @override
  ConsumerState<_DeleteAccountDialog> createState() =>
      _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<_DeleteAccountDialog> {
  final TextEditingController _confirmController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool get _typedDelete => _confirmController.text.trim() == 'DELETE';

  @override
  void dispose() {
    _confirmController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final actionState = ref.read(accountCommandProvider);
    final password = actionState.needsPasswordReauth
        ? _passwordController.text
        : (_passwordController.text.isNotEmpty
            ? _passwordController.text
            : null);

    final res = await ref
        .read(accountCommandProvider.notifier)
        .deleteAccount(password: password);
    if (!mounted) return;
    res.fold(
      onSuccess: (_) => Navigator.of(context).pop(true),
      onFailure: (_) {},
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = ref.watch(accountCommandProvider);
    final canSubmit = _typedDelete &&
        !state.isBusy &&
        (!state.needsPasswordReauth || _passwordController.text.isNotEmpty);

    return AlertDialog(
      title: const Text('Delete account permanently?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'This permanently deletes your cloud backups, local routines, '
              'pain history, session logs, break schedules, and SuvaMove account. '
              'This cannot be undone.',
            ),
            const SizedBox(height: 14),
            SuvaTextField(
              label: 'Type DELETE to confirm',
              controller: _confirmController,
              hintText: 'DELETE',
              enabled: !state.isBusy,
              onChanged: (_) => setState(() {}),
            ),
            if (state.needsPasswordReauth) ...[
              const SizedBox(height: 12),
              SuvaTextField(
                label: 'Confirm your password',
                controller: _passwordController,
                obscureText: true,
                enabled: !state.isBusy,
                onChanged: (_) => setState(() {}),
              ),
            ],
            if (state.isBusy && state.progressLabel != null) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      state.progressLabel!,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ],
            if (state.failure != null && !state.isBusy) ...[
              const SizedBox(height: 12),
              Text(
                state.failure!.message,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: state.isBusy
              ? null
              : () {
                  ref.read(accountCommandProvider.notifier).clearError();
                  Navigator.of(context).pop(false);
                },
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: theme.colorScheme.error,
            foregroundColor: theme.colorScheme.onError,
          ),
          onPressed: canSubmit ? _submit : null,
          child: Text(state.failure != null ? 'Retry' : 'Delete account'),
        ),
      ],
    );
  }
}
