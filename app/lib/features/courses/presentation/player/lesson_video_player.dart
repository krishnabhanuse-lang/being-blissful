import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/course_models.dart';
import 'vimeo_web_player.dart';

/// Events the lesson screen cares about.
class PlayerCallbacks {
  const PlayerCallbacks({required this.onProgress, required this.onEnded, required this.onError});
  final void Function(int seconds, int duration) onProgress;
  final void Function(int seconds) onEnded;
  final void Function(String message) onError;
}

typedef VideoPlayerBuilder = Widget Function(LessonPlayback playback, PlayerCallbacks callbacks);

/// Swappable so widget tests don't need a real WebView.
final videoPlayerBuilderProvider = Provider<VideoPlayerBuilder>(
  (ref) => (playback, callbacks) => VimeoWebPlayer(
        key: ValueKey(playback.vimeoVideoId),
        playback: playback,
        callbacks: callbacks,
      ),
);
