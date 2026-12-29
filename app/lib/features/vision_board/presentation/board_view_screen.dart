import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../activity/activity_repository.dart';
import '../domain/affirmations.dart';
import '../domain/vision_board.dart';
import 'render/board_exporter.dart';
import 'render/board_renderer.dart';
import 'vision_board_providers.dart';
import 'widgets/board_widgets.dart';

/// A finished board: picture, affirmations, action plan and downloads.
class BoardViewScreen extends ConsumerWidget {
  const BoardViewScreen({super.key, required this.boardId});
  final String boardId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final boards = ref.watch(myVisionBoardsProvider);
    return AsyncValueView<List<VisionBoard>>(
      value: boards,
      onRetry: () => ref.invalidate(myVisionBoardsProvider),
      data: (list) {
        final board = list.where((b) => b.id == boardId).firstOrNull;
        if (board == null) {
          return Scaffold(appBar: AppBar(), body: const Center(child: Text('This vision board is no longer here.')));
        }
        return _BoardView(board: board);
      },
    );
  }
}

class _BoardView extends ConsumerStatefulWidget {
  const _BoardView({required this.board});
  final VisionBoard board;

  @override
  ConsumerState<_BoardView> createState() => _BoardViewState();
}

class _BoardViewState extends ConsumerState<_BoardView> {
  /// Shown at once when a step is ticked, while the save runs.
  late VisionBoard _board = widget.board;
  late final VisionBoardRepository _repo = ref.read(visionBoardRepositoryProvider);
  Future<void> _saves = Future.value();
  int _pendingSaves = 0;
  bool _working = false;

  @override
  void didUpdateWidget(_BoardView old) {
    super.didUpdateWidget(old);
    // While ticks are being saved, what is on screen is newer than the server copy.
    if (old.board != widget.board && _pendingSaves == 0) _board = widget.board;
  }

  void _toggle(VisionGoal g, int i) {
    _repo; // read while mounted: saving continues if the student leaves
    final next = _board.toggleStep(g.id, i);
    setState(() => _board = next);
    final done = next.goals.firstWhere((x) => x.id == g.id).steps[i].done;
    if (done && next.stepsDone == next.totalSteps) showBoardMessage(context, 'Every step is done. Celebrate yourself! 🎉');
    // One save at a time, so quick taps cannot overwrite each other.
    _pendingSaves++;
    _saves = _saves.then((_) async {
      Object? error;
      // If a newer tick is waiting, its save includes this one.
      if (_pendingSaves == 1 || !mounted) {
        try {
          await _repo.save(next);
        } catch (e) {
          error = e;
        }
      }
      _pendingSaves--;
      if (!mounted) return;
      if (error != null && _pendingSaves == 0) {
        showBoardMessage(context, error);
        setState(() => _board = widget.board);
      }
      if (_pendingSaves == 0) ref.invalidate(myVisionBoardsProvider);
    });
  }

  Future<void> _editDeclaration() async {
    final ctrl = TextEditingController(text: Affirmations.forBoard(_board));
    final text = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: AppColors.deepInk,
        title: const Text('My main affirmation'),
        content: TextField(key: const Key('declarationInput'), controller: ctrl, maxLines: 9, minLines: 5, maxLength: 900),
        actions: [
          if (_board.declaration != null)
            TextButton(onPressed: () => Navigator.pop(d, ''), child: const Text('Use the suggested one')),
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          TextButton(key: const Key('saveDeclaration'), onPressed: () => Navigator.pop(d, ctrl.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (text == null || !mounted || text == Affirmations.forBoard(_board)) return;
    try {
      await ref.read(visionBoardControllerProvider).save(_board.copyWith(declaration: () => text.isEmpty ? null : text));
    } catch (e) {
      if (mounted) showBoardMessage(context, e);
    }
  }

  Future<void> _download() async {
    final VisionBoardAccess access;
    try {
      access = await ref.read(visionBoardAccessProvider.future);
    } catch (e) {
      ref.invalidate(visionBoardAccessProvider);
      if (mounted) showBoardMessage(context, e);
      return;
    }
    if (!mounted) return;
    if (!access.canDownload) {
      return showUnlockSheet(context, access, reason: 'Your board is saved. Unlock to download, print and share it.');
    }
    final choice = await showModalBottomSheet<(BoardFormat, bool)>(
      context: context,
      backgroundColor: AppColors.deepInk,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final f in BoardFormat.values)
              ListTile(
                key: Key('download-${f.name}'),
                leading: Icon(f == BoardFormat.pdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined, color: AppColors.royalGold),
                title: Text(f.label),
                subtitle: Text(f.description, style: const TextStyle(color: AppColors.mistGrey)),
                onTap: () => Navigator.pop(sheet, (f, false)),
                trailing: IconButton(
                  key: Key('share-${f.name}'),
                  tooltip: 'Share ${f.label}',
                  icon: const Icon(Icons.share_outlined),
                  onPressed: () => Navigator.pop(sheet, (f, true)),
                ),
              ),
            const SizedBox(height: 12),
          ]),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    final (format, share) = choice;
    setState(() => _working = true);
    try {
      final images = {for (final p in _board.photoPaths) p: await ref.read(boardPhotoProvider(p).future)};
      await BoardRenderer.loadFonts();
      // Let the progress indicator appear before the heavy work starts.
      await Future<void>.delayed(const Duration(milliseconds: 60));
      final file = await BoardExporter.build(BoardRenderer(_board, images), format);
      final actions = ref.read(boardFileActionsProvider);
      final bool done;
      if (share) {
        await actions.share(file);
        done = true;
      } else {
        done = await actions.save(file);
        if (done && mounted) showBoardMessage(context, 'Saved: ${file.name}');
      }
      if (done) {
        ref.read(activityRepositoryProvider).log('vision_board_downloaded',
            entityType: 'vision_board', entityId: _board.id, meta: {'format': format.name});
      }
    } catch (e) {
      if (mounted) showBoardMessage(context, e);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _delete() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: AppColors.deepInk,
        title: const Text('Delete this vision board?'),
        content: const Text('Its goals and photos will be removed. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Keep it')),
          TextButton(key: const Key('confirmDelete'), onPressed: () => Navigator.pop(d, true), child: const Text('Delete')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final router = GoRouter.of(context);
    try {
      await ref.read(visionBoardControllerProvider).delete(_board);
      router.canPop() ? router.pop() : router.go(Routes.visionBoards);
    } catch (e) {
      if (mounted) showBoardMessage(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final photos = watchBoardPhotos(ref, _board);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_board.themeName),
          actions: [
            IconButton(
              key: const Key('editBoard'),
              tooltip: 'Edit',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => context.pushReplacement(Routes.editVisionBoard(_board.id!)),
            ),
            IconButton(key: const Key('deleteBoard'), tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: _delete),
          ],
          bottom: const TabBar(tabs: [Tab(text: 'Board'), Tab(text: 'Affirmations'), Tab(text: 'Action plan')]),
        ),
        body: TabBarView(children: [
          _boardTab(photos),
          _affirmationsTab(),
          _planTab(),
        ]),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: FilledButton.icon(
              key: const Key('downloadBoard'),
              onPressed: _working || photos.loading ? null : _download,
              icon: _working
                  ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : const Icon(Icons.download),
              label: Text(_working ? 'Preparing your file…' : 'Download or share'),
            ),
          ),
        ),
      ),
    );
  }

  Widget _boardTab(BoardPhotos photos) => ListView(padding: const EdgeInsets.all(16), children: [
        if (photos.missing > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(children: [
              Expanded(child: Text('${photos.missing} photo${photos.missing == 1 ? '' : 's'} could not be loaded.')),
              TextButton(
                onPressed: () {
                  for (final p in _board.photoPaths) {
                    if (!photos.images.containsKey(p)) ref.invalidate(boardPhotoProvider(p));
                  }
                },
                child: const Text('Try again'),
              ),
            ]),
          ),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: BoardPageView(BoardRenderer(_board, photos.images).boardPage(),
                key: const Key('boardPicture'), semanticLabel: 'Vision board: ${_board.themeName}'),
          ),
        ),
      ]);

  Widget _affirmationsTab() => ListView(padding: const EdgeInsets.all(20), children: [
        Container(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          decoration: BoxDecoration(
            color: AppColors.deepInk,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.royalGold.withValues(alpha: .6)),
          ),
          child: Column(children: [
            Text(Affirmations.forBoard(_board),
                key: const Key('declaration'),
                textAlign: TextAlign.center,
                style: GoogleFonts.playfairDisplay(fontSize: 18, height: 1.55, fontWeight: FontWeight.w500, fontStyle: FontStyle.italic, color: AppColors.champagne)),
            TextButton.icon(
              key: const Key('editDeclaration'),
              onPressed: _editDeclaration,
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Edit the words'),
            ),
          ]),
        ),
        const SizedBox(height: 8),
        const Text('Read these aloud every morning and night.', style: TextStyle(color: AppColors.mistGrey, fontSize: 13)),
        for (final g in _board.goals)
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(g.area.label, style: const TextStyle(color: AppColors.royalGold, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(Affirmations.forGoal(g), style: const TextStyle(fontSize: 16, height: 1.5)),
            ]),
          ),
      ]);

  Widget _planTab() {
    final left = _board.daysLeft(DateTime.now());
    return ListView(padding: const EdgeInsets.all(20), children: [
      Row(children: [
        Expanded(child: Text(_board.totalSteps == 0 ? 'No action steps yet' : '${_board.stepsDone} of ${_board.totalSteps} steps done', key: const Key('stepsDone'), style: const TextStyle(fontWeight: FontWeight.w600))),
        Text(left == 1 ? '1 day left' : '$left days left', style: const TextStyle(color: AppColors.champagne)),
      ]),
      const SizedBox(height: 10),
      ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(value: _board.progress, minHeight: 8, backgroundColor: AppColors.deepInk),
      ),
      for (final g in _board.goals) ...[
        const SizedBox(height: 24),
        Text(g.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text('${g.area.label} · ${BoardRenderer.range(g.startDate, g.deadline)}', style: const TextStyle(color: AppColors.mistGrey, fontSize: 13)),
        if (g.why.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 6), child: Text(g.why, style: const TextStyle(fontStyle: FontStyle.italic, color: AppColors.champagne))),
        for (final (i, s) in g.steps.indexed)
          CheckboxListTile(
            key: Key('step-${g.id}-$i'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            dense: true,
            value: s.done,
            onChanged: (_) => _toggle(g, i),
            title: Text(s.text,
                style: TextStyle(
                    fontSize: 15,
                    color: s.done ? AppColors.mistGrey : AppColors.ivory,
                    decoration: s.done ? TextDecoration.lineThrough : null)),
          ),
        if (g.steps.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('No steps yet. Tap the pencil above to add some.', style: TextStyle(color: AppColors.mistGrey, fontSize: 13)),
          ),
      ],
    ]);
  }
}
