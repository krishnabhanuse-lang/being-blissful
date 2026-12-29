import 'dart:async';

import 'package:being_blissful/features/vision_board/presentation/render/board_renderer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

/// Runs before every test file: loads the bundled fonts, so they do not arrive in the middle of a test.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.playfairDisplay();
    await BoardRenderer.loadFonts();
  });
  await testMain();
}
