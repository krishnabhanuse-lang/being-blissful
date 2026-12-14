import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/errors/app_exception.dart';
import '../../domain/email_address.dart';
import '../auth_controller.dart';
import '../widgets/auth_ui.dart';

/// Sends a password-reset link. Opening it brings the student to [NewPasswordScreen].
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail = ''});
  final String initialEmail;

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail);
  bool _busy = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).sendPasswordReset(_email.text);
      if (mounted) setState(() => _sent = true);
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      showBack: true,
      children: [
        const AuthTitle('Forgot Password', "Enter your registered Email and we'll send you a link to set a new password."),
        const SizedBox(height: 32),
        if (_sent) ...[
          Text.rich(
            key: const Key('resetSent'),
            TextSpan(style: const TextStyle(fontSize: 15, color: AuthColors.grey, height: 1.5), children: [
              const TextSpan(text: 'If an account exists for '),
              TextSpan(
                  text: EmailAddress.normalize(_email.text),
                  style: const TextStyle(color: AuthColors.ink, fontWeight: FontWeight.w600)),
              const TextSpan(
                  text: ", you'll get an email with a reset link. Open it on this phone. "
                      "Can't find it? Check Spam or Promotions."),
            ]),
          ),
          const SizedBox(height: 28),
          AuthPrimaryButton(label: 'Back to Sign In', onPressed: () => context.pop()),
        ] else ...[
          Form(
            key: _formKey,
            child: AuthField(
              key: const ValueKey('resetEmail'),
              label: 'Email',
              hint: 'example@gmail.com',
              controller: _email,
              validator: EmailAddress.validate,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.email],
              onSubmitted: (_) => _send(),
            ),
          ),
          AuthError(_error),
          const SizedBox(height: 24),
          AuthPrimaryButton(
              key: const Key('sendResetButton'), label: 'Send Reset Link', loading: _busy, onPressed: _send),
        ],
      ],
    );
  }
}

/// Shown after the student opens a reset link (they are signed in with a recovery session).
class NewPasswordScreen extends ConsumerStatefulWidget {
  const NewPasswordScreen({super.key});

  @override
  ConsumerState<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends ConsumerState<NewPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).setNewPassword(_password.text);
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      children: [
        const SizedBox(height: 28),
        const AuthTitle('Set New Password', 'Choose a new password for your account.'),
        const SizedBox(height: 32),
        Form(
          key: _formKey,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AuthField(
              key: const ValueKey('newPassword'),
              label: 'New Password',
              hint: 'At least ${Password.minLength} characters',
              controller: _password,
              validator: Password.validateNew,
              password: true,
              autofillHints: const [AutofillHints.newPassword],
            ),
            const SizedBox(height: 20),
            AuthField(
              key: const ValueKey('newPasswordConfirm'),
              label: 'Confirm Password',
              hint: 'Re-enter your password',
              controller: _confirm,
              validator: (v) => v != _password.text ? 'Passwords do not match' : null,
              password: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
            ),
          ]),
        ),
        AuthError(_error),
        const SizedBox(height: 24),
        AuthPrimaryButton(key: const Key('savePasswordButton'), label: 'Save Password', loading: _busy, onPressed: _save),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
          style: TextButton.styleFrom(foregroundColor: AuthColors.grey),
          child: const Text('Cancel and sign out'),
        ),
      ],
    );
  }
}
