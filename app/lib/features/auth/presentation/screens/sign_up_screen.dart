import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/errors/app_exception.dart';
import '../../domain/email_address.dart';
import '../auth_controller.dart';
import '../widgets/auth_ui.dart';

/// Create an account with email + password. Name and photo come next on the profile screen.
class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  bool _googleBusy = false;
  String? _error;
  String? _sentTo;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _signUp() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final needsConfirm = await ref.read(authControllerProvider.notifier).signUp(_email.text, _password.text);
      if (needsConfirm && mounted) setState(() => _sentTo = EmailAddress.normalize(_email.text));
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _google() async {
    setState(() {
      _googleBusy = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).signInWithGoogle();
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _googleBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_sentTo != null) {
      return AuthPage(showBack: true, children: [
        const SizedBox(height: 12),
        const Icon(Icons.mark_email_read_outlined, size: 56, color: AuthColors.purple),
        const SizedBox(height: 20),
        const AuthTitle('Confirm your email', ''),
        const SizedBox(height: 12),
        Text.rich(
          key: const Key('confirmEmailSent'),
          TextSpan(style: const TextStyle(fontSize: 15, color: AuthColors.grey, height: 1.5), children: [
            const TextSpan(text: 'We sent a confirmation link to '),
            TextSpan(text: _sentTo, style: const TextStyle(color: AuthColors.ink, fontWeight: FontWeight.w600)),
            const TextSpan(
                text: '. Open it on this phone to finish creating your account. '
                    "Can't find it? Check Spam or Promotions."),
          ]),
        ),
        const SizedBox(height: 28),
        AuthPrimaryButton(label: 'Back to Sign In', onPressed: () => context.pop()),
      ]);
    }

    return AuthPage(
      showBack: true,
      children: [
        const AuthTitle('Sign Up', 'Create your account with your Email.'),
        const SizedBox(height: 32),
        AutofillGroup(
          child: Form(
            key: _formKey,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AuthField(
                key: const ValueKey('signUpEmail'),
                label: 'Email',
                hint: 'example@gmail.com',
                controller: _email,
                validator: EmailAddress.validate,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
              ),
              const SizedBox(height: 20),
              AuthField(
                key: const ValueKey('signUpPassword'),
                label: 'Password',
                hint: 'At least ${Password.minLength} characters',
                controller: _password,
                validator: Password.validateNew,
                password: true,
                autofillHints: const [AutofillHints.newPassword],
              ),
              const SizedBox(height: 20),
              AuthField(
                key: const ValueKey('signUpConfirm'),
                label: 'Confirm Password',
                hint: 'Re-enter your password',
                controller: _confirm,
                validator: (v) => v != _password.text ? 'Passwords do not match' : null,
                password: true,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _signUp(),
              ),
            ]),
          ),
        ),
        AuthError(_error),
        const SizedBox(height: 24),
        AuthPrimaryButton(key: const Key('signUpButton'), label: 'Sign Up', loading: _busy, onPressed: _signUp),
        const SizedBox(height: 12),
        AuthSwitchLink(question: 'Already Have Account?', action: 'Sign In', onTap: () => context.pop()),
        const SizedBox(height: 20),
        const AuthDivider('or sign up with'),
        const SizedBox(height: 28),
        GoogleButton(loading: _googleBusy, onPressed: _google),
        const SizedBox(height: 20),
        const Text('By continuing, you agree to our Terms of Service and Privacy Policy.',
            textAlign: TextAlign.center, style: TextStyle(color: AuthColors.hint, fontSize: 12)),
      ],
    );
  }
}
