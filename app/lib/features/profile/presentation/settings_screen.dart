import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../activity/activity_repository.dart';
import '../../auth/domain/indian_phone.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../auth/presentation/auth_providers.dart';
import '../domain/profile.dart';
import '../domain/student_settings.dart';

/// Settings tab: profile picture, name, mobile number, learning and notification preferences.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _busy = false;

  void _toast(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _run(Future<void> Function() action, {String? success}) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(myProfileProvider);
      if (success != null && mounted) _toast(success);
    } catch (e) {
      if (mounted) _toast(AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changePhoto() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 512, maxHeight: 512, imageQuality: 85);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (bytes.lengthInBytes > 2 * 1024 * 1024) return _toast('Please choose an image under 2 MB.');
    await _run(() async {
      final repo = ref.read(profileRepositoryProvider);
      final url = await repo.uploadAvatar(bytes: bytes, fileExtension: file.name.split('.').last);
      await repo.updateProfile(avatarUrl: url);
    }, success: 'Profile picture updated');
  }

  Future<String?> _prompt({required String title, required String label, String initial = '',
      TextInputType? keyboard, String? prefix, List<TextInputFormatter>? formatters,
      String? Function(String)? validate, bool allowEmpty = false}) {
    final controller = TextEditingController(text: initial);
    String? error;
    return showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setLocal) => AlertDialog(
          backgroundColor: AppColors.deepInk,
          title: Text(title),
          content: TextField(
            key: const Key('promptField'),
            controller: controller,
            autofocus: true,
            keyboardType: keyboard,
            inputFormatters: formatters,
            decoration: InputDecoration(labelText: label, prefixText: prefix, errorText: error),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
            TextButton(
              key: const Key('promptSave'),
              onPressed: () {
                final v = controller.text.trim();
                final problem = (v.isEmpty && allowEmpty) ? null : validate?.call(v);
                if (problem != null) return setLocal(() => error = problem);
                Navigator.pop(c, v);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editName(Profile p) async {
    final v = await _prompt(
      title: 'Your name', label: 'Full name', initial: p.fullName,
      validate: (v) => v.length < 2 ? 'Please enter your name' : (v.length > 100 ? 'Name is too long' : null));
    if (v != null && v != p.fullName) await _run(() => ref.read(profileRepositoryProvider).updateProfile(fullName: v), success: 'Name updated');
  }

  Future<void> _editPhone(Profile p) async {
    final v = await _prompt(
      title: p.phone == null ? 'Add mobile number' : 'Mobile number',
      label: 'Mobile number', prefix: '+91  ',
      initial: p.phone?.replaceFirst('+91', '') ?? '',
      keyboard: TextInputType.phone,
      formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
      validate: IndianPhone.validate, allowEmpty: true);
    if (v == null) return;
    await _run(
      () => v.isEmpty
          ? ref.read(profileRepositoryProvider).updateProfile(clearPhone: true)
          : ref.read(profileRepositoryProvider).updateProfile(phoneE164: IndianPhone.toE164(v)),
      success: v.isEmpty ? 'Mobile number removed' : 'Mobile number saved');
  }

  Future<void> _save(StudentSettings s) => _run(() async {
        await ref.read(profileRepositoryProvider).saveSettings(s);
        ref.read(activityRepositoryProvider).log('settings_changed');
      });

  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppColors.deepInk,
        title: const Text('Log out?'),
        content: const Text('You can sign in again any time with a code sent to your email.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(key: const Key('confirmLogout'), onPressed: () => Navigator.pop(c, true), child: const Text('Log out')),
        ],
      ),
    );
    if (ok == true) await ref.read(authControllerProvider.notifier).signOut();
  }

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(myProfileProvider).valueOrNull;
    if (p == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final s = p.settings;
    Widget section(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 6),
          child: Text(t.toUpperCase(), style: const TextStyle(color: AppColors.champagne, fontSize: 12, letterSpacing: 1.2)),
        );
    Widget toggle(String key, String title, String? sub, bool value, StudentSettings Function(bool) apply) =>
        SwitchListTile(
          key: Key(key),
          title: Text(title),
          subtitle: sub == null ? null : Text(sub, style: const TextStyle(color: AppColors.mistGrey, fontSize: 12)),
          value: value,
          activeThumbColor: AppColors.royalGold,
          onChanged: _busy ? null : (v) => _save(apply(v)),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Settings'), bottom: _busy ? const PreferredSize(preferredSize: Size.fromHeight(2), child: LinearProgressIndicator(minHeight: 2)) : null),
      body: ListView(
        key: const Key('settingsList'),
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const SizedBox(height: 20),
          Center(
            child: GestureDetector(
              key: const Key('changePhoto'),
              onTap: _busy ? null : _changePhoto,
              child: Stack(children: [
                UserAvatar(url: p.avatarUrl, initials: p.initials, radius: 46),
                const Positioned(
                  right: 0, bottom: 0,
                  child: CircleAvatar(radius: 15, backgroundColor: AppColors.royalGold,
                      child: Icon(Icons.camera_alt, size: 16, color: AppColors.midnightNavy)),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 10),
          Center(child: Text(p.displayName, style: Theme.of(context).textTheme.titleLarge)),
          Center(child: Text(p.email ?? '', style: const TextStyle(color: AppColors.mistGrey))),
          section('Account'),
          ListTile(
            leading: const Icon(Icons.person_outline, color: AppColors.royalGold),
            title: const Text('Name'),
            subtitle: Text(p.fullName.isEmpty ? 'Add your name' : p.fullName),
            trailing: const Icon(Icons.chevron_right),
            onTap: _busy ? null : () => _editName(p),
          ),
          ListTile(
            leading: const Icon(Icons.email_outlined, color: AppColors.royalGold),
            title: const Text('Email'),
            subtitle: Text(p.email ?? '-'),
            trailing: const Icon(Icons.verified, color: AppColors.royalGold, size: 18),
          ),
          ListTile(
            key: const Key('editPhone'),
            leading: const Icon(Icons.phone_android, color: AppColors.royalGold),
            title: const Text('Mobile number'),
            subtitle: Text(p.phone != null ? IndianPhone.pretty(p.phone!) : 'Add mobile number (optional)'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _busy ? null : () => _editPhone(p),
          ),
          section('Learning'),
          toggle('autoplayNext', 'Autoplay next lesson', 'Start the next lesson when a video ends', s.autoplayNext,
              (v) => s.copyWith(autoplayNext: v)),
          ListTile(
            leading: const Icon(Icons.speed, color: AppColors.royalGold),
            title: const Text('Default playback speed'),
            trailing: DropdownButton<double>(
              key: const Key('speedPicker'),
              value: s.playbackSpeed,
              underline: const SizedBox(),
              dropdownColor: AppColors.deepInk,
              items: [for (final x in StudentSettings.speeds) DropdownMenuItem(value: x, child: Text('${x}x'))],
              onChanged: _busy ? null : (v) => v == null ? null : _save(s.copyWith(playbackSpeed: v)),
            ),
          ),
          toggle('dailyReminder', 'Daily learning reminder', 'A gentle nudge to keep your streak', s.dailyReminder,
              (v) => s.copyWith(dailyReminder: v)),
          section('Notifications'),
          toggle('notifyCourses', 'New lessons & enrollment', null, s.notifyCourses, (v) => s.copyWith(notifyCourses: v)),
          toggle('notifyWorkshops', 'Workshop reminders', null, s.notifyWorkshops, (v) => s.copyWith(notifyWorkshops: v)),
          toggle('notifyCommunity', 'Community & announcements', null, s.notifyCommunity, (v) => s.copyWith(notifyCommunity: v)),
          toggle('notifyMessages', 'Messages', null, s.notifyMessages, (v) => s.copyWith(notifyMessages: v)),
          section('Purchases'),
          ListTile(
            leading: const Icon(Icons.shopping_cart_outlined, color: AppColors.royalGold),
            title: const Text('My cart'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.cart),
          ),
          ListTile(
            key: const Key('myOrders'),
            leading: const Icon(Icons.receipt_long_outlined, color: AppColors.royalGold),
            title: const Text('My orders'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.orders),
          ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: OutlinedButton.icon(
              key: const Key('logoutButton'),
              onPressed: _logout,
              icon: const Icon(Icons.logout),
              label: const Text('Log out'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.champagne,
                side: const BorderSide(color: AppColors.royalGold),
                minimumSize: const Size.fromHeight(50),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
