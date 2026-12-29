import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../courses/presentation/courses_providers.dart';
import '../data/supabase_vision_board_repository.dart';
import '../domain/vision_board.dart';

final visionBoardRepositoryProvider =
    Provider<VisionBoardRepository>((ref) => SupabaseVisionBoardRepository(ref.watch(supabaseClientProvider)));

final myVisionBoardsProvider = FutureProvider<List<VisionBoard>>((ref) {
  ref.watch(authUserIdProvider);
  return ref.watch(visionBoardRepositoryProvider).myBoards();
});

/// Free / paid state. Checked again whenever the student gains or loses a course.
final visionBoardAccessProvider = FutureProvider<VisionBoardAccess>((ref) {
  ref.watch(authUserIdProvider);
  ref.watch(catalogueProvider.select((c) => c.valueOrNull?.where((x) => x.hasAccess).length));
  return ref.watch(visionBoardRepositoryProvider).access();
});

/// A student's photo, decoded for drawing. Kept small enough for low-memory phones.
final boardPhotoProvider = FutureProvider.autoDispose.family<ui.Image, String>((ref, path) async {
  final link = ref.keepAlive();
  Timer? timer;
  ref.onCancel(() => timer = Timer(const Duration(minutes: 2), link.close));
  ref.onResume(() => timer?.cancel());
  ref.onDispose(() => timer?.cancel());
  final Uint8List bytes;
  try {
    bytes = await ref.watch(visionBoardRepositoryProvider).loadPhoto(path);
  } catch (_) {
    link.close(); // try again next time
    rethrow;
  }
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
});

/// The decoded photos of a board. [missing] counts photos that could not be loaded.
class BoardPhotos {
  const BoardPhotos({this.images = const {}, this.loading = false, this.missing = 0});
  final Map<String, ui.Image> images;
  final bool loading;
  final int missing;
}

BoardPhotos watchBoardPhotos(WidgetRef ref, VisionBoard board) {
  final images = <String, ui.Image>{};
  var loading = false;
  var missing = 0;
  for (final p in board.photoPaths) {
    final v = ref.watch(boardPhotoProvider(p));
    if (v.valueOrNull != null) {
      images[p] = v.value!;
    } else if (v.hasError) {
      missing++;
    } else {
      loading = true;
    }
  }
  return BoardPhotos(images: images, loading: loading, missing: missing);
}

class PickedPhoto {
  const PickedPhoto(this.bytes, this.extension);
  final Uint8List bytes;
  final String extension;
}

/// Opens the phone's photo picker or camera (replaced in tests).
typedef BoardPhotoPicker = Future<PickedPhoto?> Function({required bool camera});

final boardPhotoPickerProvider = Provider<BoardPhotoPicker>((ref) => ({required bool camera}) async {
      final file = await ImagePicker().pickImage(
        source: camera ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (file == null) return null;
      final mime = file.mimeType ?? '';
      final ext = mime.startsWith('image/') ? mime.substring(6) : file.name.split('.').last;
      return PickedPhoto(await file.readAsBytes(), ext);
    });

/// Saves boards and keeps lists in sync.
class VisionBoardController {
  VisionBoardController(this.ref);
  final Ref ref;
  VisionBoardRepository get _repo => ref.read(visionBoardRepositoryProvider);

  Future<VisionBoard> save(VisionBoard board, {VisionBoard? previous}) async {
    final saved = await _repo.save(board);
    ref.invalidate(myVisionBoardsProvider);
    // Photos no longer on the board are removed from storage.
    if (previous != null) {
      unawaited(_repo.removePhotos(previous.photoPaths.difference(saved.photoPaths)));
    }
    return saved;
  }

  Future<void> delete(VisionBoard board) async {
    await _repo.delete(board);
    ref.invalidate(myVisionBoardsProvider);
  }
}

final visionBoardControllerProvider = Provider<VisionBoardController>(VisionBoardController.new);
