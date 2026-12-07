import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/utils/validators.dart';
import 'package:suvamove/providers/auth_provider.dart';

/// Registration screen with work-type selection and medical disclaimer check.
class RegisterScreen extends ConsumerStatefulWidget {
  /// Creates a [RegisterScreen].
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  static const List<({String id, String label})> _workTypes = [
    (id: 'desk', label: 'Desk worker'),
    (id: 'student', label: 'Student'),
    (id: 'driver', label: 'Driver'),
    (id: 'other', label: 'Other'),
  ];

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nameFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();

  bool _obscurePassword = true;
  String _selectedWorkType = 'desk';
  bool _disclaimerAccepted = false;

  String? _nameError;
  String? _emailError;
  String? _passwordError;
  String? _disclaimerError;

  @override
  void initState() {
    super.initState();
    _nameFocus.addListener(() {
      if (!_nameFocus.hasFocus) {
        setState(() => _nameError = Validators.name(_nameController.text));
      }
    });
    _emailFocus.addListener(() {
      if (!_emailFocus.hasFocus) {
        setState(() => _emailError = Validators.email(_emailController.text));
      }
    });
    _passwordFocus.addListener(() {
      if (!_passwordFocus.hasFocus) {
        setState(
          () => _passwordError = Validators.password(_passwordController.text),
        );
      }
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _nameFocus.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final nameErr = Validators.name(_nameController.text);
    final emailErr = Validators.email(_emailController.text);
    final passwordErr = Validators.password(_passwordController.text);
    final disclaimerErr = _disclaimerAccepted
        ? null
        : 'Please confirm you understand this app is not medical advice.';

    setState(() {
      _nameError = nameErr;
      _emailError = emailErr;
      _passwordError = passwordErr;
      _disclaimerError = disclaimerErr;
    });

    if (nameErr != null ||
        emailErr != null ||
        passwordErr != null ||
        disclaimerErr != null) {
      return;
    }

    await ref.read(authViewModelProvider.notifier).register(
          name: _nameController.text,
          email: _emailController.text,
          password: _passwordController.text,
          workType: _selectedWorkType,
          disclaimerAccepted: _disclaimerAccepted,
        );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final authState = ref.watch(authViewModelProvider);
    final isLoading = authState.isLoading;
    final failureMessage = authState.hasError
        ? (authState.error is AppFailure
            ? (authState.error! as AppFailure).message
            : 'Unable to create account. Please try again.')
        : null;

    return Scaffold(
      appBar: AppBar(title: const Text('Create account')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (failureMessage != null) ...[
                    Semantics(
                      liveRegion: true,
                      label: 'Error: $failureMessage',
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.error.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: theme.colorScheme.error),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.error_outline,
                              color: theme.colorScheme.error,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                failureMessage,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.error,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  TextFormField(
                    controller: _nameController,
                    focusNode: _nameFocus,
                    enabled: !isLoading,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.name],
                    decoration: InputDecoration(
                      labelText: 'Name',
                      errorText: _nameError,
                    ),
                    onChanged: (_) {
                      if (_nameError != null) {
                        setState(
                          () => _nameError =
                              Validators.name(_nameController.text),
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _emailController,
                    focusNode: _emailFocus,
                    enabled: !isLoading,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.email],
                    decoration: InputDecoration(
                      labelText: 'Email',
                      errorText: _emailError,
                    ),
                    onChanged: (_) {
                      if (_emailError != null) {
                        setState(
                          () => _emailError =
                              Validators.email(_emailController.text),
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _passwordController,
                    focusNode: _passwordFocus,
                    enabled: !isLoading,
                    obscureText: _obscurePassword,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.newPassword],
                    decoration: InputDecoration(
                      labelText: 'Password',
                      hintText: 'At least 8 characters',
                      errorText: _passwordError,
                      suffixIcon: Semantics(
                        label: _obscurePassword
                            ? 'Show password'
                            : 'Hide password',
                        button: true,
                        child: IconButton(
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () {
                            setState(
                              () => _obscurePassword = !_obscurePassword,
                            );
                          },
                        ),
                      ),
                    ),
                    onChanged: (_) {
                      if (_passwordError != null) {
                        setState(
                          () => _passwordError =
                              Validators.password(_passwordController.text),
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'What best describes your day?',
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _workTypes.map((type) {
                      final selected = _selectedWorkType == type.id;
                      return ChoiceChip(
                        label: Text(type.label),
                        selected: selected,
                        onSelected: isLoading
                            ? null
                            : (_) => setState(() => _selectedWorkType = type.id),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  CheckboxListTile(
                    value: _disclaimerAccepted,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: isLoading
                        ? null
                        : (checked) {
                            setState(() {
                              _disclaimerAccepted = checked ?? false;
                              if (_disclaimerAccepted) {
                                _disclaimerError = null;
                              }
                            });
                          },
                    title: const Text(
                      'I understand this app is not medical advice',
                    ),
                  ),
                  if (_disclaimerError != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 12, bottom: 8),
                      child: Text(
                        _disclaimerError!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: isLoading ? null : _submit,
                    child: isLoading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          )
                        : const Text('Create account'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: isLoading ? null : () => context.go('/login'),
                    child: const Text('Already registered? Log in'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
