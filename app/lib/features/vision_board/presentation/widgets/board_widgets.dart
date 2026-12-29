import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/vision_board.dart';
import '../vision_board_providers.dart';

void showBoardMessage(BuildContext context, Object message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message is String ? message : AppException.from(message).message)));
}

/// Explains the full version and leads to the usual course checkout.
Future<void> showUnlockSheet(BuildContext context, VisionBoardAccess access, {required String reason}) =>
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.deepInk,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Unlock the full Vision Board Maker', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: 24)),
            const SizedBox(height: 8),
            Text(reason, style: const TextStyle(color: AppColors.mistGrey)),
            const SizedBox(height: 16),
            for (final f in const [
              'Download your board and affirmations as PDF and JPG',
              'Phone wallpaper of your vision board',
              'Create as many vision boards as you like',
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.check_circle, color: AppColors.royalGold, size: 20),
                  const SizedBox(width: 10),
                  Expanded(child: Text(f)),
                ]),
              ),
            const SizedBox(height: 10),
            if (access.unlockCourseId != null)
              FilledButton(
                key: const Key('unlockBoards'),
                onPressed: () {
                  Navigator.pop(sheet);
                  context.go(Routes.course(access.unlockCourseId!));
                },
                child: Text(access.priceInr == null ? 'See the offer' : 'Unlock for ${Fmt.inr(access.priceInr!)}'),
              ),
            const SizedBox(height: 4),
            Center(child: TextButton(onPressed: () => Navigator.pop(sheet), child: const Text('Not now'))),
          ]),
        ),
      ),
    );

/// Gallery or camera, then a private upload. Returns the stored path, or null if cancelled or failed.
Future<String?> pickAndUploadPhoto(BuildContext context, WidgetRef ref, {ValueChanged<bool>? onBusy}) async {
  final camera = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: AppColors.deepInk,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          key: const Key('fromGallery'),
          leading: const Icon(Icons.photo_library_outlined, color: AppColors.royalGold),
          title: const Text('Choose from my photos'),
          onTap: () => Navigator.pop(sheet, false),
        ),
        ListTile(
          leading: const Icon(Icons.photo_camera_outlined, color: AppColors.royalGold),
          title: const Text('Take a photo'),
          onTap: () => Navigator.pop(sheet, true),
        ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (camera == null) return null;
  final pick = ref.read(boardPhotoPickerProvider);
  final repo = ref.read(visionBoardRepositoryProvider);
  try {
    final photo = await pick(camera: camera);
    if (photo == null) return null;
    onBusy?.call(true);
    return await repo.uploadPhoto(photo.bytes, photo.extension);
  } catch (e) {
    if (context.mounted) showBoardMessage(context, e);
    return null;
  } finally {
    onBusy?.call(false);
  }
}

/// A stored photo, cropped to fill its box.
class BoardPhoto extends ConsumerWidget {
  const BoardPhoto(this.path, {super.key});
  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref.watch(boardPhotoProvider(path)).when(
        data: (image) => RawImage(image: image, fit: BoxFit.cover, width: double.infinity, height: double.infinity),
        loading: () => const Center(child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))),
        error: (_, __) => const ColoredBox(
            color: AppColors.midnightNavy, child: Center(child: Icon(Icons.broken_image_outlined, color: AppColors.mistGrey))),
      );
}

class DateField extends StatelessWidget {
  const DateField({super.key, required this.label, required this.value, required this.first, required this.last, required this.onChanged});
  final String label;
  final DateTime value;
  final DateTime first;
  final DateTime last;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          final d = await showDatePicker(context: context, initialDate: value, firstDate: first, lastDate: last, helpText: label);
          if (d != null) onChanged(dateOnly(d));
        },
        child: InputDecorator(
          decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.calendar_month, color: AppColors.royalGold, size: 20)),
          child: Text('${value.day} ${Fmt.dayMonth(value).split(' ').last} ${value.year}'),
        ),
      );
}
