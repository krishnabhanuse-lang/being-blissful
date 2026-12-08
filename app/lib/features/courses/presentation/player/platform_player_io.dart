import 'package:flutter/widgets.dart';

import '../../domain/course_models.dart';
import 'lesson_video_player.dart';
import 'vimeo_web_player.dart';

Widget buildPlatformPlayer(LessonPlayback playback, PlayerCallbacks callbacks) =>
    VimeoWebPlayer(key: ValueKey(playback.vimeoVideoId), playback: playback, callbacks: callbacks);
