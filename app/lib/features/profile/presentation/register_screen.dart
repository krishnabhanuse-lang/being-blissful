import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/gold_button.dart';
import '../../auth/domain/indian_phone.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../auth/presentation/auth_providers.dart';
import 'registration_controller.dart';

/// Student registration after first OTP login: name, email, profile picture.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  Uint8List? _avatar;
  String _avatarExt = 'jpg';
  bool _prefilled = false;

  static final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    final file = await ImagePicker()
        .pickImage(source: ImageSource.gallery, maxWidth: 512, maxHeight: 512, imageQuality: 85);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (bytes.lengthInBytes > 2 * 1024 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Please choose an image under 2 MB.')));
      }
      return;
    }
    setState(() {
      _avatar = bytes;
      _avatarExt = file.name.split('.').last;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    await ref.read(registrationControllerProvider.notifier).submit(
          fullName: _name.text,
          email: _email.text,
          avatarBytes: _avatar,
          avatarExtension: _avatarExt,
        );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(registrationControllerProvider);
    final profile = ref.watch(myProfileProvider).valueOrNull;
    if (!_prefilled && profile != null) {
      _prefilled = true;
      _name.text = profile.fullName;
      _email.text = profile.email ?? '';
    }
    final error = state.hasError ? AppException.from(state.error!).message : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Create your profile'),
        actions: [
          TextButton(
            onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
            child: const Text('Log out', style: TextStyle(color: AppColors.mistGrey)),
          ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Center(
                child: GestureDetector(
                  onTap: _pickAvatar,
                  child: Stack(children: [
                    CircleAvatar(
                      radius: 52,
                      backgroundColor: AppColors.deepInk,
                      backgroundImage: _avatar != null ? MemoryImage(_avatar!) : null,
                      child: _avatar == null
                          ? const Icon(Icons.person, size: 52, color: AppColors.mistGrey)
                          : null,
                    ),
                    const Positioned(
                      right: 0,
                      bottom: 0,
                      child: CircleAvatar(
                        radius: 17,
                        backgroundColor: AppColors.royalGold,
                        child: Icon(Icons.camera_alt, size: 18, color: AppColors.midnightNavy),
                      ),
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 8),
              const Center(child: Text('Add a profile photo', style: TextStyle(color: AppColors.mistGrey))),
              const SizedBox(height: 28),
              TextFormField(
                key: const Key('nameField'),
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Full name *'),
                validator: (v) {
                  final t = v?.trim() ?? '';
                  if (t.length < 2) return 'Please enter your name';
                  if (t.length > 100) return 'Name is too long';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('emailField'),
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email'),
                validator: (v) {
                  final t = v?.trim() ?? '';
                  if (t.isEmpty) return null;
                  return _emailRe.hasMatch(t) ? null : 'Enter a valid email';
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                enabled: false,
                initialValue: profile?.phone != null ? IndianPhone.pretty(profile!.phone!) : '',
                decoration: const InputDecoration(labelText: 'Mobile number (verified)'),
              ),
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(error, style: const TextStyle(color: AppColors.error)),
              ],
              const SizedBox(height: 28),
              GoldButton(
                  key: const Key('saveProfile'),
                  label: 'Continue',
                  loading: state.isLoading,
                  onPressed: _submit),
            ],
          ),
        ),
      ),
    );
  }
}
