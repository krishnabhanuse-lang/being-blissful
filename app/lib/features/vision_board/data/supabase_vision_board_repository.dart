import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../domain/vision_board.dart';

class SupabaseVisionBoardRepository implements VisionBoardRepository {
  SupabaseVisionBoardRepository(this._db);
  final SupabaseClient _db;

  static const _bucket = 'vision-board-photos';
  static const _columns = 'id, client_name, theme_name, start_date, deadline, is_complete, content';

  String get _uid => _db.auth.currentUser?.id ?? (throw const AppException('Please sign in again.'));

  AppException _friendly(Object e) {
    if (e is PostgrestException && e.message.contains('row-level security')) {
      return const AppException('You have reached the number of vision boards in your plan.');
    }
    return AppException.from(e);
  }

  @override
  Future<List<VisionBoard>> myBoards() async {
    try {
      final rows =
          await _db.from('vision_boards').select(_columns).eq('user_id', _uid).order('updated_at', ascending: false);
      return [for (final r in rows) VisionBoard.fromRow(r)];
    } catch (e) {
      throw _friendly(e);
    }
  }

  @override
  Future<VisionBoard> save(VisionBoard board) async {
    try {
      final table = _db.from('vision_boards');
      final row = board.id == null
          ? await table.insert(board.toRow()).select(_columns).single()
          : await table.update(board.toRow()).eq('id', board.id!).select(_columns).single();
      return VisionBoard.fromRow(row);
    } catch (e) {
      throw _friendly(e);
    }
  }

  @override
  Future<void> delete(VisionBoard board) async {
    try {
      await _db.from('vision_boards').delete().eq('id', board.id!);
    } catch (e) {
      throw _friendly(e);
    }
    await removePhotos(board.photoPaths);
  }

  @override
  Future<String> uploadPhoto(Uint8List bytes, String extension) async {
    final ext = extension.toLowerCase().replaceAll('.', '');
    final mime = switch (ext) { 'png' => 'image/png', 'webp' => 'image/webp', _ => 'image/jpeg' };
    final path = '$_uid/${DateTime.now().microsecondsSinceEpoch}_${Random().nextInt(1 << 30)}.${mime.split('/').last}';
    try {
      await _db.storage.from(_bucket).uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime));
      return path;
    } catch (e) {
      throw AppException.from(e);
    }
  }

  @override
  Future<Uint8List> loadPhoto(String path) async {
    try {
      return await _db.storage.from(_bucket).download(path);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  @override
  Future<void> removePhotos(Iterable<String> paths) async {
    if (paths.isEmpty) return;
    try {
      await _db.storage.from(_bucket).remove(paths.toList());
    } catch (_) {
      // A leftover private photo is harmless.
    }
  }

  @override
  Future<VisionBoardAccess> access() async {
    try {
      return VisionBoardAccess.fromMap(Map<String, dynamic>.from(await _db.rpc('get_vision_board_access') as Map));
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
