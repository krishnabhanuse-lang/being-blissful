import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/brand_logo.dart';
import '../../../../core/widgets/gold_button.dart';
import '../../domain/email_address.dart';
import '../auth_controller.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  bool _signUp = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final email = await ref.read(authControllerProvider.notifier).sendOtp(_email.text);
    if (email != null && mounted) context.push(Routes.otp, extra: email);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(authControllerProvider);
    final error = state.hasError ? AppException.from(state.error!).message : null;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: LayoutBuilder(
        builder: (context, c) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: c.maxHeight),
            child: IntrinsicHeight(
              child: Column(
                children: [
                  // Brand hero
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      constraints: const BoxConstraints(minHeight: 260),
                      decoration: const BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(0, -0.2),
                          radius: 1.1,
                          colors: [AppColors.deepInk, AppColors.midnightNavy],
                        ),
                      ),
                      child: SafeArea(
                        bottom: false,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const BrandLogo(size: 104),
                            const SizedBox(height: 20),
                            Text('BEING BLISSFUL™', style: text.headlineMedium),
                            const SizedBox(height: 6),
                            const Text('Transform Your Life. Unlock Your Potential.',
                                style: TextStyle(color: AppColors.mistGrey)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Login card
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.fromLTRB(24, 28, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
                    decoration: BoxDecoration(
                      color: AppColors.deepInk,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                      border: Border(top: BorderSide(color: AppColors.royalGold.withValues(alpha: 0.4))),
                    ),
                    child: SafeArea(
                      top: false,
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(_signUp ? 'Join BEING BLISSFUL™' : 'Login to BEING BLISSFUL™',
                                style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w600)),
                            const SizedBox(height: 6),
                            Text(
                                _signUp
                                    ? 'Create your account with your email address.'
                                    : 'Welcome back! Please enter your details.',
                                style: const TextStyle(color: AppColors.mistGrey)),
                            const SizedBox(height: 22),
                            TextFormField(
                              key: const Key('emailField'),
                              controller: _email,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.go,
                              autocorrect: false,
                              autofillHints: const [AutofillHints.email],
                              validator: EmailAddress.validate,
                              onFieldSubmitted: (_) => _submit(),
                              style: const TextStyle(fontSize: 16),
                              decoration: const InputDecoration(
                                hintText: 'Email address',
                                prefixIcon: Icon(Icons.mail_outline, color: AppColors.champagne),
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text('We\'ll email you a one-time code. No password needed.',
                                style: TextStyle(color: AppColors.mistGrey, fontSize: 12)),
                            if (error != null) ...[
                              const SizedBox(height: 10),
                              Text(error, style: const TextStyle(color: AppColors.error)),
                            ],
                            const SizedBox(height: 20),
                            GoldButton(
                              key: const Key('requestOtp'),
                              label: _signUp ? 'Sign up with email' : 'Send login code',
                              loading: state.isLoading,
                              onPressed: _submit,
                            ),
                            const SizedBox(height: 16),
                            Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(_signUp ? 'Already registered?' : 'Not registered?',
                                    style: const TextStyle(color: AppColors.mistGrey)),
                                TextButton(
                                  onPressed: () => setState(() => _signUp = !_signUp),
                                  child: Text(_signUp ? 'Log in' : 'Sign up'),
                                ),
                              ],
                            ),
                            const Text(
                              'By continuing, you agree to our Terms of Service and Privacy Policy.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppColors.mistGrey, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ),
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
