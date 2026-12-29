import 'dart:typed_data';

import '../../../core/errors/app_exception.dart';
import '../domain/vision_board.dart';

/// Used by the demo build and tests. Nothing leaves the phone.
class InMemoryVisionBoardRepository implements VisionBoardRepository {
  InMemoryVisionBoardRepository({List<VisionBoard>? boards, this.currentAccess = const VisionBoardAccess()})
      : boards = boards ?? [];

  final List<VisionBoard> boards;
  final photos = <String, Uint8List>{};
  VisionBoardAccess currentAccess;
  int _seq = 0;

  @override
  Future<List<VisionBoard>> myBoards() async => List.of(boards);

  @override
  Future<VisionBoard> save(VisionBoard board) async {
    if (board.id == null) {
      if (!currentAccess.canCreate(boards.length)) {
        throw const AppException('You have reached the number of vision boards in your plan.');
      }
      final saved = board.copyWith(id: 'board-${_seq++}');
      boards.insert(0, saved);
      return saved;
    }
    boards[boards.indexWhere((b) => b.id == board.id)] = board;
    return board;
  }

  @override
  Future<void> delete(VisionBoard board) async {
    boards.removeWhere((b) => b.id == board.id);
    await removePhotos(board.photoPaths);
  }

  @override
  Future<String> uploadPhoto(Uint8List bytes, String extension) async {
    final path = 'photo-${_seq++}.$extension';
    photos[path] = bytes;
    return path;
  }

  @override
  Future<Uint8List> loadPhoto(String path) async =>
      photos[path] ?? (throw const AppException('Photo not found.'));

  @override
  Future<void> removePhotos(Iterable<String> paths) async => paths.forEach(photos.remove);

  @override
  Future<VisionBoardAccess> access() async => currentAccess;
}
