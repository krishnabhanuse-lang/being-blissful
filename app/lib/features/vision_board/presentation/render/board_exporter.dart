import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import 'board_renderer.dart';

enum BoardFormat {
  pdf('Full book (PDF)', 'Vision board, affirmations and action plan. Ready to print on A4.', 'pdf', 'application/pdf'),
  boardJpg('Vision board (JPG)', 'High-quality picture to print or share.', 'jpg', 'image/jpeg'),
  affirmationsJpg('Affirmations (JPG)', 'All your affirmations in one picture.', 'jpg', 'image/jpeg'),
  wallpaperJpg('Phone wallpaper (JPG)', 'Fits your lock screen, so you see your vision every day.', 'jpg', 'image/jpeg');

  const BoardFormat(this.label, this.description, this.extension, this.mime);
  final String label;
  final String description;
  final String extension;
  final String mime;
}

class BoardFile {
  const BoardFile(this.name, this.mime, this.bytes);
  final String name;
  final String mime;
  final Uint8List bytes;
}

abstract final class BoardExporter {
  /// Builds the file on the device.
  static Future<BoardFile> build(BoardRenderer r, BoardFormat format) async {
    final slug = r.board.themeName.trim().replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]+'), '').replaceAll(RegExp(r'\s+'), '-');
    final base = slug.isEmpty ? 'Vision-Board' : String.fromCharCodes(slug.runes.take(40));
    final suffix = switch (format) {
      BoardFormat.pdf => 'Vision-Board',
      BoardFormat.boardJpg => 'Board',
      BoardFormat.affirmationsJpg => 'Affirmations',
      BoardFormat.wallpaperJpg => 'Wallpaper',
    };
    final bytes = switch (format) {
      BoardFormat.pdf => await _pdf([r.boardPage(), ...r.affirmationPages(), ...r.planPages()], r.board.themeName),
      BoardFormat.boardJpg => await jpg(r.boardPage(), scale: 2),
      BoardFormat.affirmationsJpg => await jpg(r.affirmationPoster(), scale: 1.5),
      BoardFormat.wallpaperJpg => await jpg(r.boardPage(BoardRenderer.phone)),
    };
    return BoardFile('$base-$suffix.${format.extension}', format.mime, bytes);
  }

  static Future<Uint8List> jpg(BoardPage page, {double scale = 1}) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)..scale(scale);
    page.paint(canvas);
    final picture = recorder.endRecording();
    final w = (page.size.width * scale).round(), h = (page.size.height * scale).round();
    final image = await picture.toImage(w, h);
    picture.dispose();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return compute(_encodeJpg, (data!.buffer.asUint8List(), w, h));
  }

  static Future<Uint8List> _pdf(List<BoardPage> pages, String title) async {
    final doc = pw.Document(title: title, creator: 'BEING BLISSFUL');
    for (final p in pages) {
      final image = pw.MemoryImage(await jpg(p, scale: 1.6));
      doc.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Center(child: pw.Image(image, fit: pw.BoxFit.contain)),
      ));
    }
    return doc.save();
  }
}

Uint8List _encodeJpg((Uint8List, int, int) a) => img.encodeJpg(
      img.Image.fromBytes(width: a.$2, height: a.$3, bytes: a.$1.buffer, bytesOffset: a.$1.offsetInBytes, numChannels: 4),
      quality: 90,
    );

/// Saving and sharing on the device (replaced in tests).
abstract interface class BoardFileActions {
  /// Asks where to save. Returns false if the student cancelled.
  Future<bool> save(BoardFile file);
  Future<void> share(BoardFile file);
}

class DeviceBoardFileActions implements BoardFileActions {
  const DeviceBoardFileActions();

  @override
  Future<bool> save(BoardFile f) async {
    final uri = await FilePicker.saveFile(fileName: f.name, bytes: f.bytes, mimeType: f.mime);
    return kIsWeb || uri != null; // browsers download without telling us where
  }

  @override
  Future<void> share(BoardFile f) => SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(f.bytes, mimeType: f.mime, name: f.name)],
        fileNameOverrides: [f.name],
      ));
}

final boardFileActionsProvider = Provider<BoardFileActions>((ref) => const DeviceBoardFileActions());
