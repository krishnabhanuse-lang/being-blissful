import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Light, clean look for the sign-in / sign-up screens (white page, purple action).
abstract final class AuthColors {
  static const purple = Color(0xFF6A3FBF);
  static const ink = Color(0xFF17171C);
  static const grey = Color(0xFF6B6B76);
  static const hint = Color(0xFF9A9AA3);
  static const field = Color(0xFFF4F4F6);
  static const border = Color(0xFFE2E2E8);
  static const required = Color(0xFFD32F2F);
}

ThemeData authTheme(BuildContext context) {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AuthColors.purple,
      primary: AuthColors.purple,
      surface: Colors.white,
      onSurface: AuthColors.ink,
      error: AuthColors.required,
    ),
  );
  OutlineInputBorder outline(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: c, width: w));
  return base.copyWith(
    scaffoldBackgroundColor: Colors.white,
    textTheme: GoogleFonts.interTextTheme(base.textTheme).apply(bodyColor: AuthColors.ink, displayColor: AuthColors.ink),
    appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white, foregroundColor: AuthColors.ink, elevation: 0, scrolledUnderElevation: 0),
    textSelectionTheme: const TextSelectionThemeData(cursorColor: AuthColors.purple),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AuthColors.field,
      hintStyle: const TextStyle(color: AuthColors.hint),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: outline(AuthColors.border),
      enabledBorder: outline(AuthColors.border),
      focusedBorder: outline(AuthColors.purple, 1.5),
      errorBorder: outline(AuthColors.required),
      focusedErrorBorder: outline(AuthColors.required, 1.5),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

/// White, scrollable page used by every auth screen.
class AuthPage extends StatelessWidget {
  const AuthPage({super.key, required this.children, this.topBar, this.showBack = false});
  final List<Widget> children;
  final Widget? topBar;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: authTheme(context),
      child: Builder(
        builder: (context) => Scaffold(
          appBar: showBack ? AppBar() : null,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [if (topBar != null) topBar!, ...children],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AuthTitle extends StatelessWidget {
  const AuthTitle(this.title, this.subtitle, {super.key});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: AuthColors.ink, height: 1.2)),
          if (subtitle.isNotEmpty) const SizedBox(height: 12),
          if (subtitle.isNotEmpty) Text(subtitle, style: const TextStyle(fontSize: 15, color: AuthColors.grey, height: 1.4)),
        ],
      );
}

/// Label with a red asterisk, then the field.
class AuthField extends StatefulWidget {
  const AuthField({
    super.key,
    required this.label,
    required this.controller,
    required this.validator,
    this.hint,
    this.password = false,
    this.keyboardType,
    this.textInputAction = TextInputAction.next,
    this.autofillHints,
    this.onSubmitted,
    this.autofocus = false,
  });

  final String label;
  final String? hint;
  final TextEditingController controller;
  final FormFieldValidator<String> validator;
  final bool password;
  final TextInputType? keyboardType;
  final TextInputAction textInputAction;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;

  @override
  State<AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<AuthField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) {
    final fieldKey = widget.key is ValueKey<String> ? (widget.key! as ValueKey<String>).value : widget.label;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(TextSpan(
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AuthColors.ink),
          children: [TextSpan(text: widget.label), const TextSpan(text: '*', style: TextStyle(color: AuthColors.required))],
        )),
        const SizedBox(height: 8),
        TextFormField(
          key: Key('$fieldKey-input'),
          controller: widget.controller,
          validator: widget.validator,
          autofocus: widget.autofocus,
          obscureText: widget.password && _obscure,
          enableSuggestions: !widget.password,
          autocorrect: false,
          keyboardType: widget.password ? TextInputType.visiblePassword : widget.keyboardType,
          textInputAction: widget.textInputAction,
          autofillHints: widget.autofillHints,
          onFieldSubmitted: widget.onSubmitted,
          style: const TextStyle(fontSize: 16, color: AuthColors.ink),
          decoration: InputDecoration(
            hintText: widget.hint,
            suffixIcon: widget.password
                ? IconButton(
                    key: Key('$fieldKey-toggle'),
                    tooltip: _obscure ? 'Show password' : 'Hide password',
                    icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                        color: AuthColors.ink),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  )
                : null,
          ),
        ),
      ],
    );
  }
}

class AuthPrimaryButton extends StatelessWidget {
  const AuthPrimaryButton({super.key, required this.label, required this.onPressed, this.loading = false});
  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: loading ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AuthColors.purple,
          disabledBackgroundColor: AuthColors.purple.withValues(alpha: 0.6),
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
        ),
        child: loading
            ? const SizedBox(
                width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
            : Text(label),
      );
}

class AuthError extends StatelessWidget {
  const AuthError(this.message, {super.key});
  final String? message;

  @override
  Widget build(BuildContext context) => message == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(message!, key: const Key('authError'), style: const TextStyle(color: AuthColors.required)),
        );
}

/// "Don't Have Account? Sign Up" style line.
class AuthSwitchLink extends StatelessWidget {
  const AuthSwitchLink({super.key, required this.question, required this.action, required this.onTap});
  final String question;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(question, style: const TextStyle(color: AuthColors.hint, fontSize: 15)),
          TextButton(
            key: Key('switch-$action'),
            onPressed: onTap,
            style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6)),
            child: Text(action,
                style: const TextStyle(color: AuthColors.ink, fontWeight: FontWeight.w700, fontSize: 15)),
          ),
        ],
      );
}

class AuthDivider extends StatelessWidget {
  const AuthDivider(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => Row(children: [
        const Expanded(child: Divider(color: AuthColors.border)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(label, style: const TextStyle(color: AuthColors.grey, fontSize: 15)),
        ),
        const Expanded(child: Divider(color: AuthColors.border)),
      ]);
}

class GoogleButton extends StatelessWidget {
  const GoogleButton({super.key, required this.onPressed, this.loading = false});
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) => OutlinedButton(
        onPressed: loading ? null : onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: AuthColors.ink,
          backgroundColor: Colors.white,
          minimumSize: const Size.fromHeight(52),
          side: const BorderSide(color: AuthColors.border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
        ),
        child: loading
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
            : const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                SizedBox(width: 22, height: 22, child: CustomPaint(painter: _GoogleGPainter())),
                SizedBox(width: 12),
                Flexible(child: Text('Continue with Google', overflow: TextOverflow.ellipsis)),
              ]),
      );
}

/// Four-colour "G" mark drawn in code (no image asset needed).
class _GoogleGPainter extends CustomPainter {
  const _GoogleGPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final stroke = s * 0.2;
    final rect = Rect.fromCircle(center: Offset(s / 2, s / 2), radius: (s - stroke) / 2);
    Paint p(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    double deg(double d) => d * math.pi / 180;
    canvas.drawArc(rect, deg(-40), deg(-100), false, p(const Color(0xFFEA4335))); // red, top
    canvas.drawArc(rect, deg(-140), deg(-90), false, p(const Color(0xFFFBBC05))); // yellow, left
    canvas.drawArc(rect, deg(130), deg(-95), false, p(const Color(0xFF34A853))); // green, bottom
    canvas.drawArc(rect, deg(35), deg(-35), false, p(const Color(0xFF4285F4))); // blue, right
    canvas.drawRect(
      Rect.fromLTWH(s / 2, s / 2 - stroke / 2, (s - stroke / 2) - s / 2, stroke),
      Paint()..color = const Color(0xFF4285F4),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
