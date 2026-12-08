import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/async_value_view.dart';
import '../domain/course_models.dart';
import 'courses_providers.dart';
import 'player/lesson_video_player.dart';

class LessonScreen extends ConsumerStatefulWidget {
  const LessonScreen({super.key, required this.courseId, required this.lessonId});
  final String courseId;
  final String lessonId;

  @override
  ConsumerState<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends ConsumerState<LessonScreen> {
  static const saveEverySeconds = 15;

  late final CoursesRepository _repo;
  int _lastPosition = 0;
  int _lastSavedPosition = -saveEverySeconds;
  bool? _completedOverride;
  bool _fullscreen = false;

  @override
  void initState() {
    super.initState();
    _repo = ref.read(coursesRepositoryProvider); // kept for dispose()
  }

  @override
  void dispose() {
    if (_lastPosition > 0 && _lastPosition != _lastSavedPosition) {
      _repo.saveProgress(widget.lessonId, positionSeconds: _lastPosition).catchError((_) {});
    }
    _exitFullscreen();
    super.dispose();
  }

  void _onProgress(int seconds, int duration) {
    _lastPosition = seconds;
    if ((seconds - _lastSavedPosition).abs() >= saveEverySeconds) {
      _lastSavedPosition = seconds;
      _repo.saveProgress(widget.lessonId, positionSeconds: seconds).catchError((_) {});
    }
  }

  Future<void> _onEnded(int seconds, CourseDetail d) async {
    _lastPosition = 0;
    _lastSavedPosition = 0;
    await _setCompleted(true, position: 0);
    if (!mounted) return;
    final next = _neighbour(d, 1);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: const Text('Lesson completed'),
      action: next != null && d.canOpen(next)
          ? SnackBarAction(label: 'Next lesson', onPressed: () => _go(next))
          : null,
    ));
  }

  Future<void> _setCompleted(bool value, {int? position}) async {
    setState(() => _completedOverride = value);
    try {
      await _repo.saveProgress(widget.lessonId, positionSeconds: position ?? _lastPosition, completed: value);
      invalidateLearningState(ref.invalidate, widget.courseId);
    } catch (e) {
      if (!mounted) return;
      setState(() => _completedOverride = !value);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppException.from(e).message)));
    }
  }

  LessonItem? _neighbour(CourseDetail d, int step) {
    final all = d.orderedLessons;
    final i = all.indexWhere((l) => l.id == widget.lessonId);
    final j = i + step;
    return (i < 0 || j < 0 || j >= all.length) ? null : all[j];
  }

  void _go(LessonItem l) => context.pushReplacement(Routes.lesson(widget.courseId, l.id));

  void _toggleFullscreen() {
    setState(() => _fullscreen = !_fullscreen);
    if (_fullscreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      SystemChrome.setPreferredOrientations(
          [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    } else {
      _exitFullscreen();
    }
  }

  void _exitFullscreen() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
  }

  Future<void> _openResource(LessonResource r) async {
    try {
      final url = await _repo.resourceUrl(r.storagePath);
      final ok = await launchUrl(url, mode: LaunchMode.inAppBrowserView);
      if (!ok) throw const AppException('Could not open the PDF.');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppException.from(e).message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(courseDetailProvider(widget.courseId));
    return AsyncValueView<CourseDetail>(
      value: detail,
      onRetry: () => ref.invalidate(courseDetailProvider(widget.courseId)),
      data: (d) {
        final lesson = d.lesson(widget.lessonId);
        if (lesson == null) {
          return Scaffold(appBar: AppBar(), body: const Center(child: Text('Lesson not found.')));
        }
        if (!d.canOpen(lesson)) {
          return Scaffold(
            appBar: AppBar(),
            body: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.lock, size: 48, color: AppColors.royalGold),
                const SizedBox(height: 12),
                const Text('This lesson is locked.', key: Key('lessonLocked')),
                TextButton(
                  onPressed: () => context.push(Routes.purchase(widget.courseId)),
                  child: const Text('Unlock course'),
                ),
              ]),
            ),
          );
        }
        final player = _Player(
          lessonId: lesson.id,
          callbacks: PlayerCallbacks(
            onProgress: _onProgress,
            onEnded: (s) => _onEnded(s, d),
            onError: (m) => debugPrint('Vimeo: $m'),
          ),
        );
        if (_fullscreen) {
          return Scaffold(
            backgroundColor: Colors.black,
            body: Stack(children: [
              Positioned.fill(child: player),
              Positioned(
                top: 8,
                right: 8,
                child: IconButton(
                  tooltip: 'Exit full screen',
                  onPressed: _toggleFullscreen,
                  icon: const Icon(Icons.fullscreen_exit, color: Colors.white),
                ),
              ),
            ]),
          );
        }
        final all = d.orderedLessons;
        final index = all.indexWhere((l) => l.id == lesson.id);
        final prev = _neighbour(d, -1), next = _neighbour(d, 1);
        final completed = _completedOverride ?? lesson.completed;
        return Scaffold(
          appBar: AppBar(
            title: Text(d.course.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            actions: [
              IconButton(
                key: const Key('fullscreen'),
                tooltip: 'Full screen',
                onPressed: _toggleFullscreen,
                icon: const Icon(Icons.fullscreen),
              ),
            ],
          ),
          body: Column(children: [
            AspectRatio(aspectRatio: 16 / 9, child: player),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text('Lesson ${index + 1} of ${all.length}',
                      style: const TextStyle(color: AppColors.champagne, fontSize: 12)),
                  const SizedBox(height: 4),
                  Text(lesson.title,
                      key: const Key('lessonTitle'), style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 12),
                  if (d.course.hasAccess)
                    OutlinedButton.icon(
                      key: const Key('markComplete'),
                      onPressed: () => _setCompleted(!completed),
                      icon: Icon(completed ? Icons.check_circle : Icons.radio_button_unchecked),
                      label: Text(completed ? 'Completed' : 'Mark as completed'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: completed ? AppColors.midnightNavy : AppColors.champagne,
                        backgroundColor: completed ? AppColors.royalGold : null,
                        side: const BorderSide(color: AppColors.royalGold),
                      ),
                    ),
                  if (lesson.description != null && lesson.description!.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(lesson.description!, style: const TextStyle(height: 1.5)),
                  ],
                  _Resources(lessonId: lesson.id, onOpen: _openResource),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('prevLesson'),
                      onPressed: prev == null || !d.canOpen(prev) ? null : () => _go(prev),
                      icon: const Icon(Icons.chevron_left),
                      label: const Text('Previous'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('nextLesson'),
                      onPressed: next == null || !d.canOpen(next) ? null : () => _go(next),
                      icon: const Icon(Icons.chevron_right),
                      label: const Text('Next'),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                    ),
                  ),
                ]),
              ),
            ),
          ]),
        );
      },
    );
  }
}

class _Player extends ConsumerWidget {
  const _Player({required this.lessonId, required this.callbacks});
  final String lessonId;
  final PlayerCallbacks callbacks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playback = ref.watch(lessonPlaybackProvider(lessonId));
    return ColoredBox(
      color: Colors.black,
      child: playback.when(
        data: (p) => ref.watch(videoPlayerBuilderProvider)(p, callbacks),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(AppException.from(e).message,
                key: const Key('playbackError'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.ivory)),
          ),
        ),
      ),
    );
  }
}

class _Resources extends ConsumerWidget {
  const _Resources({required this.lessonId, required this.onOpen});
  final String lessonId;
  final ValueChanged<LessonResource> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(lessonResourcesProvider(lessonId)).valueOrNull ?? const [];
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 20),
      Text('Resources', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 4),
      for (final r in items)
        Card(
          child: ListTile(
            key: Key('resource-${r.id}'),
            leading: const Icon(Icons.picture_as_pdf, color: AppColors.royalGold),
            title: Text(r.title),
            subtitle: r.sizeLabel == null ? null : Text(r.sizeLabel!),
            trailing: const Icon(Icons.open_in_new, size: 18),
            onTap: () => onOpen(r),
          ),
        ),
    ]);
  }
}
