import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../core/router/routes.dart';
import '../../domain/email_address.dart';
import '../auth_controller.dart';
import '../auth_providers.dart';
import '../widgets/auth_ui.dart';

/// Email + password sign-in, with Google as the alternative. On success the router redirects.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _googleBusy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, {bool google = false}) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      google ? _googleBusy = true : _busy = true;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = _googleBusy = false);
    }
  }

  void _signIn() {
    if (!_formKey.currentState!.validate()) return;
    _run(() => ref.read(authControllerProvider.notifier).signIn(_email.text, _password.text));
  }

  void _google() => _run(() => ref.read(authControllerProvider.notifier).signInWithGoogle(), google: true);

  /// Browse the course list without an account.
  void _skip() {
    ref.read(guestModeProvider.notifier).enter();
    context.go(Routes.guest);
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      topBar: Align(
        alignment: Alignment.centerRight,
        child: OutlinedButton(
          key: const Key('skipButton'),
          onPressed: _skip,
          style: OutlinedButton.styleFrom(
            foregroundColor: AuthColors.ink,
            side: const BorderSide(color: AuthColors.border),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          child: const Text('Skip'),
        ),
      ),
      children: [
        const SizedBox(height: 28),
        const AuthTitle('Sign In', 'Sign in with your registered Email.'),
        const SizedBox(height: 40),
        AutofillGroup(
          child: Form(
            key: _formKey,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AuthField(
                key: const ValueKey('email'),
                label: 'Email',
                hint: 'example@gmail.com',
                controller: _email,
                validator: EmailAddress.validate,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
              ),
              const SizedBox(height: 20),
              AuthField(
                key: const ValueKey('password'),
                label: 'Password',
                hint: '••••••••',
                controller: _password,
                validator: Password.validateExisting,
                password: true,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                onSubmitted: (_) => _signIn(),
              ),
            ]),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            key: const Key('forgotPassword'),
            onPressed: () => context.push(Routes.forgotPassword, extra: _email.text.trim()),
            style: TextButton.styleFrom(foregroundColor: AuthColors.grey, padding: const EdgeInsets.symmetric(vertical: 12)),
            child: const Text('Forgot Password?', style: TextStyle(fontSize: 15)),
          ),
        ),
        AuthError(_error),
        const SizedBox(height: 8),
        AuthPrimaryButton(key: const Key('signInButton'), label: 'Sign In', loading: _busy, onPressed: _signIn),
        const SizedBox(height: 12),
        AuthSwitchLink(
            question: "Don't Have Account?", action: 'Sign Up', onTap: () => context.push(Routes.signUp)),
        const SizedBox(height: 20),
        const AuthDivider('or sign in with'),
        const SizedBox(height: 28),
        GoogleButton(key: const Key('googleButton'), loading: _googleBusy, onPressed: _google),
      ],
    );
  }
}
