import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/brand_logo.dart';
import '../../../../core/widgets/gold_button.dart';
import '../../domain/indian_phone.dart';
import '../auth_controller.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phone = TextEditingController();
  bool _signUp = false;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final phone = await ref.read(authControllerProvider.notifier).sendOtp(_phone.text);
    if (phone != null && mounted) context.push(Routes.otp, extra: phone);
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
                                    ? 'Create your account with your mobile number.'
                                    : 'Welcome back! Please enter your details.',
                                style: const TextStyle(color: AppColors.mistGrey)),
                            const SizedBox(height: 22),
                            TextFormField(
                              key: const Key('phoneField'),
                              controller: _phone,
                              keyboardType: TextInputType.phone,
                              autofillHints: const [AutofillHints.telephoneNumberNational],
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(10),
                              ],
                              validator: IndianPhone.validate,
                              onFieldSubmitted: (_) => _submit(),
                              style: const TextStyle(fontSize: 17, letterSpacing: 1.2),
                              decoration: const InputDecoration(
                                hintText: 'Mobile number',
                                prefixIcon: Padding(
                                  padding: EdgeInsets.only(left: 16, right: 8),
                                  child: Text('🇮🇳  +91',
                                      style: TextStyle(fontSize: 16, color: AppColors.champagne)),
                                ),
                                prefixIconConstraints: BoxConstraints(minWidth: 0, minHeight: 0),
                              ),
                            ),
                            if (error != null) ...[
                              const SizedBox(height: 10),
                              Text(error, style: const TextStyle(color: AppColors.error)),
                            ],
                            const SizedBox(height: 20),
                            GoldButton(
                              key: const Key('requestOtp'),
                              label: 'Request OTP',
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
