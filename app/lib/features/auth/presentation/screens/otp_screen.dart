import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/gold_button.dart';
import '../auth_controller.dart';

/// Enter the code from the email. On success the router redirects automatically.
class OtpScreen extends ConsumerStatefulWidget {
  const OtpScreen({super.key, required this.email});
  final String email;

  @override
  ConsumerState<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends ConsumerState<OtpScreen> {
  static const resendSeconds = 30;
  final _code = TextEditingController();
  Timer? _timer;
  int _secondsLeft = resendSeconds;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _secondsLeft = resendSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) t.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    FocusScope.of(context).unfocus();
    await ref.read(authControllerProvider.notifier).verifyOtp(widget.email, _code.text.trim());
  }

  Future<void> _resend() async {
    final ok = await ref.read(authControllerProvider.notifier).sendOtp(widget.email);
    if (ok != null && mounted) {
      _startTimer();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('A new code is on its way. Check spam too.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(authControllerProvider);
    final error = state.hasError ? AppException.from(state.error!).message : null;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text('Check your email', style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text.rich(TextSpan(
              style: const TextStyle(color: AppColors.mistGrey),
              children: [
                const TextSpan(text: 'Enter the code we sent to '),
                TextSpan(
                    text: widget.email,
                    style: const TextStyle(color: AppColors.champagne, fontWeight: FontWeight.w600)),
              ],
            )),
            const SizedBox(height: 28),
            TextField(
              key: const Key('otpField'),
              controller: _code,
              autofocus: true,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              textAlign: TextAlign.center,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
              style: const TextStyle(fontSize: 28, letterSpacing: 10, fontWeight: FontWeight.w600),
              decoration: const InputDecoration(hintText: '••••••', counterText: ''),
              onSubmitted: (_) => _verify(),
            ),
            const SizedBox(height: 8),
            const Text("Can't find it? Check your Spam or Promotions folder.",
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.mistGrey, fontSize: 12)),
            if (error != null) ...[
              const SizedBox(height: 12),
              Text(error, key: const Key('otpError'), style: const TextStyle(color: AppColors.error)),
            ],
            const SizedBox(height: 24),
            GoldButton(
                key: const Key('verifyOtp'), label: 'Verify', loading: state.isLoading, onPressed: _verify),
            const SizedBox(height: 16),
            Center(
              child: _secondsLeft > 0
                  ? Text('Resend code in ${_secondsLeft}s', style: const TextStyle(color: AppColors.mistGrey))
                  : TextButton(onPressed: state.isLoading ? null : _resend, child: const Text('Resend code')),
            ),
            Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('Use a different email', style: TextStyle(color: AppColors.mistGrey)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
