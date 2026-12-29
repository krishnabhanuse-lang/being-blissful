import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/async_value_view.dart';
import '../domain/affirmations.dart';
import '../domain/board_scene.dart';
import '../domain/vision_board.dart';
import 'render/board_renderer.dart';
import 'render/scene_art.dart';
import 'vision_board_providers.dart';
import 'widgets/board_widgets.dart';

/// All of the student's boards.
class VisionBoardsScreen extends ConsumerWidget {
  const VisionBoardsScreen({super.key});

  Future<void> _create(BuildContext context, WidgetRef ref, int existing) async {
    try {
      final access = await ref.read(visionBoardAccessProvider.future);
      if (!context.mounted) return;
      if (access.canCreate(existing)) {
        context.push(Routes.newVisionBoard);
      } else {
        showUnlockSheet(context, access, reason: 'Your free plan includes ${access.freeBoards == 1 ? 'one vision board' : '${access.freeBoards} vision boards'}.');
      }
    } catch (e) {
      ref.invalidate(visionBoardAccessProvider);
      if (context.mounted) showBoardMessage(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final boards = ref.watch(myVisionBoardsProvider);
    ref.watch(visionBoardAccessProvider); // ready before the first tap
    return Scaffold(
      appBar: AppBar(title: const Text('Vision boards')),
      body: AsyncValueView<List<VisionBoard>>(
        value: boards,
        onRetry: () => ref.invalidate(myVisionBoardsProvider),
        data: (list) => list.isEmpty
            ? _Intro(onStart: () => _create(context, ref, 0))
            : ListView(padding: const EdgeInsets.all(20), children: [
                for (final b in list) _BoardCard(board: b),
                const SizedBox(height: 4),
                OutlinedButton.icon(
                  key: const Key('newBoard'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: () => _create(context, ref, list.length),
                  icon: const Icon(Icons.add),
                  label: const Text('Make another vision board'),
                ),
              ]),
      ),
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro({required this.onStart});
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(20), children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: const SizedBox(height: 220, child: ScenePicture(BoardScene.sunrise)),
        ),
        const SizedBox(height: 24),
        Text('See your dreams every day', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 10),
        const Text(
          'Answer a few questions about what you want, by when, and the steps to get there. '
          'You get a beautiful vision board with your own photos, and affirmations written for your goals.',
          style: TextStyle(color: AppColors.mistGrey, height: 1.5),
        ),
        const SizedBox(height: 24),
        FilledButton(key: const Key('newBoard'), onPressed: onStart, child: const Text('Make my vision board')),
      ]);
}

class _BoardCard extends ConsumerWidget {
  const _BoardCard({required this.board});
  final VisionBoard board;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photos = watchBoardPhotos(ref, board);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('board-${board.id}'),
          onTap: () => context.push(board.isComplete ? Routes.visionBoard(board.id!) : Routes.editVisionBoard(board.id!)),
          child: Row(children: [
            SizedBox(width: 110, child: BoardPageView(BoardRenderer(board, photos.images).boardPage())),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(board.themeName, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                  if (board.clientName.isNotEmpty) Text(board.clientName, style: const TextStyle(color: AppColors.mistGrey, fontSize: 13)),
                  const SizedBox(height: 10),
                  if (!board.isComplete)
                    const Text('Not finished. Tap to continue.', style: TextStyle(color: AppColors.champagne, fontSize: 13))
                  else ...[
                    LinearProgressIndicator(value: board.progress, minHeight: 5, backgroundColor: AppColors.midnightNavy),
                    const SizedBox(height: 6),
                    Text('${board.stepsDone} of ${board.totalSteps} steps · ${board.daysLeft(DateTime.now())} days left',
                        style: const TextStyle(color: AppColors.mistGrey, fontSize: 12)),
                  ],
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Home screen entry: today's affirmation, or an invitation to make a board.
class VisionBoardHomeCard extends ConsumerWidget {
  const VisionBoardHomeCard({super.key, required this.now});
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final board = ref.watch(myVisionBoardsProvider).valueOrNull?.where((b) => b.isComplete).firstOrNull;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('visionBoardCard'),
          onTap: () => context.push(Routes.visionBoards),
          child: Row(children: [
            SizedBox(width: 92, height: 112, child: ScenePicture(board?.goals.firstOrNull?.picture ?? BoardScene.sunrise)),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(board == null ? 'Make my vision board' : 'Today’s affirmation',
                      style: const TextStyle(color: AppColors.royalGold, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(
                    board == null
                        ? 'Turn your goals into a board and affirmations you can see every day.'
                        : Affirmations.ofTheDay(board, now),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, height: 1.45),
                  ),
                ]),
              ),
            ),
            const Padding(padding: EdgeInsets.only(right: 8), child: Icon(Icons.chevron_right, color: AppColors.mistGrey)),
          ]),
        ),
      ),
    );
  }
}
