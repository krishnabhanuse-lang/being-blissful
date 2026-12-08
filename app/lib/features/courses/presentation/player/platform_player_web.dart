import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/course_models.dart';
import 'lesson_video_player.dart';

/// Browser preview: the Vimeo player runs only inside the Android app
/// (domain-locked embed). Here we show a stand-in with working completion.
Widget buildPlatformPlayer(LessonPlayback playback, PlayerCallbacks callbacks) => _WebPreviewPlayer(callbacks);

class _WebPreviewPlayer extends StatelessWidget {
  const _WebPreviewPlayer(this.callbacks);
  final PlayerCallbacks callbacks;

  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [Color(0xFF1B2440), AppColors.midnightNavy]),
        ),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.play_circle_fill, size: 56, color: AppColors.royalGold),
          const SizedBox(height: 8),
          const Text('Vimeo video plays here in the Android app',
              textAlign: TextAlign.center, style: TextStyle(color: AppColors.ivory)),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => callbacks.onEnded(0),
            child: const Text('Simulate: finish this video'),
          ),
        ]),
      );
}
