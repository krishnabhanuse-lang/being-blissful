import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/presentation/auth_providers.dart';
import '../domain/goal_area.dart';
import '../domain/vision_board.dart';
import 'goal_editor_screen.dart';
import 'render/board_renderer.dart';
import 'render/scene_art.dart';
import 'vision_board_providers.dart';
import 'widgets/board_widgets.dart';

/// Loads the board being edited (or starts a new one), then shows the maker.
class BoardMakerScreen extends ConsumerWidget {
  const BoardMakerScreen({super.key, this.boardId});
  final String? boardId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (boardId == null) return const _Maker();
    // Read once: saving a draft must not reset the screen.
    return FutureBuilder(
      future: ref.read(myVisionBoardsProvider.future),
      builder: (context, snap) {
        final board = snap.data?.where((b) => b.id == boardId).firstOrNull;
        if (board != null) return _Maker(initial: board);
        return Scaffold(
          appBar: AppBar(),
          body: Center(
            child: snap.connectionState == ConnectionState.done
                ? const Text('This vision board could not be opened.')
                : const CircularProgressIndicator(),
          ),
        );
      },
    );
  }
}

class _Maker extends ConsumerStatefulWidget {
  const _Maker({this.initial});
  final VisionBoard? initial;

  @override
  ConsumerState<_Maker> createState() => _MakerState();
}

class _MakerState extends ConsumerState<_Maker> {
  static const _titles = ['About you', 'Your six needs', 'Special goals', 'The look'];
  static const _themeIdeas = ['My Year of Abundance', 'Becoming My Best Self', 'Dream Big, Live Free', 'Peace, Love & Purpose'];

  late VisionBoard _b;
  late final TextEditingController _name;
  late final TextEditingController _theme;

  /// Last version on the server: drafts are saved at every step.
  VisionBoard? _saved;
  int _step = 0;
  bool _busy = false;
  bool _uploading = false;
  bool _themeError = false;

  @override
  void initState() {
    super.initState();
    final today = dateOnly(DateTime.now());
    _saved = widget.initial;
    _b = widget.initial ??
        VisionBoard(
          clientName: ref.read(myProfileProvider).valueOrNull?.fullName.trim() ?? '',
          themeName: '',
          startDate: today,
          deadline: addMonths(today, 12),
        );
    _name = TextEditingController(text: _b.clientName);
    _theme = TextEditingController(text: _b.themeName);
  }

  @override
  void dispose() {
    _name.dispose();
    _theme.dispose();
    super.dispose();
  }

  Future<bool> _persist({bool complete = false}) async {
    setState(() => _busy = true);
    try {
      final saved = await ref
          .read(visionBoardControllerProvider)
          .save(_b.copyWith(isComplete: _b.isComplete || complete), previous: _saved);
      _saved = saved;
      _b = saved;
      return true;
    } catch (e) {
      if (mounted) showBoardMessage(context, e);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _next() async {
    FocusScope.of(context).unfocus();
    if (_step == 0) {
      if (_theme.text.trim().isEmpty) {
        setState(() => _themeError = true);
        return;
      }
      _b = _b.copyWith(clientName: _name.text.trim(), themeName: _theme.text.trim());
    }
    if (_step == 2 && _b.goals.isEmpty) {
      showBoardMessage(context, 'Add at least one goal to make your board.');
      return;
    }
    final last = _step == _titles.length - 1;
    if (!await _persist(complete: last) || !mounted) return;
    if (last) {
      final router = GoRouter.of(context);
      if (router.canPop()) router.pop();
      router.push(Routes.visionBoard(_b.id!));
    } else {
      setState(() => _step++);
    }
  }

  void _back() {
    if (_step > 0) {
      setState(() => _step--);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _editGoal(GoalArea area, {VisionGoal? existing}) async {
    var current = area;
    var goal = existing;
    while (mounted) {
      if (goal == null && _b.goals.length >= VisionBoard.maxGoals) {
        showBoardMessage(context, 'A board holds up to ${VisionBoard.maxGoals} goals.');
        return;
      }
      final here = current;
      final next = !here.isNeed
          ? null
          : GoalArea.needs.skip(here.index + 1).where((a) => _b.goalFor(a) == null).firstOrNull;
      final result = await Navigator.of(context).push<GoalEditorResult>(MaterialPageRoute(
        builder: (_) => GoalEditorScreen(
          key: ValueKey(here),
          board: _b,
          isNew: goal == null,
          goal: goal ??
              VisionGoal(
                id: 'g${DateTime.now().microsecondsSinceEpoch}',
                area: here,
                title: '',
                startDate: _b.startDate,
                deadline: _b.deadline,
              ),
          nextLabel: next?.label,
          progressLabel: here.isNeed ? '${here.index + 1} of ${GoalArea.needs.length}' : null,
        ),
      ));
      if (result == null || !mounted) return;
      setState(() => _b = result.removed ? _b.withoutGoal(result.goal.id) : _b.withGoal(result.goal));
      if (!result.next || next == null) return;
      current = next;
      goal = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final last = _step == _titles.length - 1;
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) => didPop ? null : _back(),
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(icon: const Icon(Icons.arrow_back), tooltip: 'Back', onPressed: _back),
          title: Text(_titles[_step]),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(4),
            child: LinearProgressIndicator(
              value: (_step + 1) / _titles.length,
              backgroundColor: AppColors.deepInk,
              semanticsLabel: 'Step ${_step + 1} of ${_titles.length}',
            ),
          ),
        ),
        body: ListView(
          key: ValueKey('makerStep$_step'),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          children: switch (_step) { 0 => _about(), 1 => _needs(), 2 => _special(), _ => _look() },
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 12 + MediaQuery.viewInsetsOf(context).bottom),
            child: FilledButton(
              key: const Key('makerNext'),
              onPressed: _busy || _uploading ? null : _next,
              child: _busy
                  ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : Text(last ? 'Create my vision board' : 'Continue'),
            ),
          ),
        ),
      ),
    );
  }

  Widget _heading(String text, [String? sub]) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(text, style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: 26, height: 1.25)),
          if (sub != null) ...[
            const SizedBox(height: 6),
            Text(sub, style: const TextStyle(color: AppColors.mistGrey, height: 1.4)),
          ],
        ]),
      );

  Widget _label(String t) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 10), child: Text(t, style: const TextStyle(fontWeight: FontWeight.w600)));

  // ───────── 1. About you ─────────
  List<Widget> _about() {
    final months = {3: '3 months', 6: '6 months', 12: '1 year', 36: '3 years'};
    return [
      _heading('Whose dreams are we bringing to life?'),
      TextField(
        key: const Key('clientName'),
        controller: _name,
        maxLength: 60,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.done,
        decoration: const InputDecoration(labelText: 'Name on the board', counterText: ''),
      ),
      const SizedBox(height: 16),
      TextField(
        key: const Key('themeName'),
        controller: _theme,
        maxLength: 60,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.done,
        onChanged: (_) => setState(() => _themeError = false),
        decoration: InputDecoration(
          labelText: 'Theme name',
          hintText: 'e.g. ${_themeIdeas.first}',
          counterText: '',
          errorText: _themeError ? 'Give your vision board a theme name.' : null,
        ),
      ),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final t in _themeIdeas)
          ActionChip(
            label: Text(t),
            backgroundColor: AppColors.deepInk,
            onPressed: () => setState(() {
              _theme.text = t;
              _themeError = false;
            }),
          ),
      ]),
      _label('How long is this vision?'),
      Row(children: [
        Expanded(
          child: DateField(
            key: const Key('boardStart'),
            label: 'Start date',
            value: _b.startDate,
            first: DateTime(2020),
            last: DateTime(2060),
            onChanged: (d) => setState(() => _b = _b.withDates(d, _b.deadline.isAfter(d) ? _b.deadline : addMonths(d, 12))),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: DateField(
            key: const Key('boardDeadline'),
            label: 'Deadline',
            value: _b.deadline,
            first: _b.startDate,
            last: DateTime(2080),
            onChanged: (d) => setState(() => _b = _b.withDates(_b.startDate, d)),
          ),
        ),
      ]),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in months.entries)
          ChoiceChip(
            key: Key('months-${e.key}'),
            label: Text(e.value),
            selected: _b.deadline == addMonths(_b.startDate, e.key),
            onSelected: (_) => setState(() => _b = _b.withDates(_b.startDate, addMonths(_b.startDate, e.key))),
          ),
      ]),
      _label('Your photo (optional)'),
      Row(children: [
        ClipOval(
          child: SizedBox.square(
            dimension: 76,
            child: _b.heroPhotoPath != null
                ? BoardPhoto(_b.heroPhotoPath!)
                : const ColoredBox(color: AppColors.deepInk, child: Icon(Icons.person, color: AppColors.mistGrey, size: 36)),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Wrap(children: [
            TextButton.icon(
              key: const Key('heroPhoto'),
              onPressed: _uploading ? null : () => _photo((p) => _b = _b.copyWith(heroPhotoPath: () => p)),
              icon: const Icon(Icons.add_a_photo_outlined),
              label: Text(_uploading ? 'Uploading…' : (_b.heroPhotoPath == null ? 'Add my photo' : 'Change photo')),
            ),
            if (_b.heroPhotoPath != null)
              TextButton(onPressed: () => setState(() => _b = _b.copyWith(heroPhotoPath: () => null)), child: const Text('Remove')),
          ]),
        ),
      ]),
    ];
  }

  Future<void> _photo(void Function(String path) apply) async {
    final path = await pickAndUploadPhoto(context, ref, onBusy: (b) => mounted ? setState(() => _uploading = b) : null);
    if (path != null && mounted) setState(() => apply(path));
  }

  // ───────── 2. Six human needs ─────────
  List<Widget> _needs() => [
        _heading('What do you need to feel fulfilled?',
            'Every goal feeds one of six human needs. Answer the ones that speak to you, and skip any you like.'),
        for (final a in GoalArea.needs) _areaCard(a, _b.goalFor(a)),
      ];

  Widget _areaCard(GoalArea a, VisionGoal? g) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: Key('area-${a.name}'),
            onTap: () => _editGoal(a, existing: g),
            child: Row(children: [
              SizedBox(
                width: 88,
                height: 88,
                child: g?.photoPath != null ? BoardPhoto(g!.photoPath!) : ScenePicture(g == null ? a.scene : _b.pictureOf(g)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(a.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                    const SizedBox(height: 3),
                    Text(g?.title ?? a.meaning,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: g == null ? AppColors.mistGrey : AppColors.champagne, fontSize: 13)),
                  ]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Icon(g == null ? Icons.add_circle_outline : Icons.check_circle, color: AppColors.royalGold),
              ),
            ]),
          ),
        ),
      );

  // ───────── 3. Special goals ─────────
  List<Widget> _special() {
    final mine = [for (final g in _b.goals) if (!g.area.isNeed) g];
    return [
      _heading('Any special dreams to add?', 'Pick as many as you like. You can add more than one of the same kind.'),
      for (final g in mine) _areaCardForGoal(g),
      if (mine.isNotEmpty) const SizedBox(height: 8),
      Wrap(spacing: 10, runSpacing: 10, children: [
        for (final a in GoalArea.special)
          ActionChip(
            key: Key('add-${a.name}'),
            avatar: const Icon(Icons.add, size: 18, color: AppColors.royalGold),
            label: Text(a.label),
            backgroundColor: AppColors.deepInk,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            onPressed: () => _editGoal(a),
          ),
      ]),
    ];
  }

  Widget _areaCardForGoal(VisionGoal g) => KeyedSubtree(key: Key('goal-${g.id}'), child: _areaCard(g.area, g));

  // ───────── 4. Look ─────────
  List<Widget> _look() {
    final photos = watchBoardPhotos(ref, _b);
    return [
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: BoardPageView(BoardRenderer(_b, photos.images).boardPage(), semanticLabel: 'Preview of your vision board'),
        ),
      ),
      _label('Colours'),
      Wrap(spacing: 12, runSpacing: 12, children: [
        for (final p in BoardPalette.values)
          Semantics(
            button: true,
            selected: _b.palette == p,
            label: p.label,
            child: Tooltip(
              message: p.label,
              child: InkWell(
                key: Key('palette-${p.name}'),
                customBorder: const CircleBorder(),
                onTap: () => setState(() => _b = _b.copyWith(palette: p)),
                child: Builder(builder: (_) {
                  final c = BoardColors.of(p);
                  return Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(colors: [c.top, c.accent], stops: const [.55, .55], begin: Alignment.topLeft, end: Alignment.bottomRight),
                      border: Border.all(color: _b.palette == p ? AppColors.royalGold : AppColors.mistGrey.withValues(alpha: .3), width: _b.palette == p ? 3 : 1),
                    ),
                  );
                }),
              ),
            ),
          ),
      ]),
      _label('Layout'),
      SegmentedButton<BoardLayout>(
        segments: [for (final l in BoardLayout.values) ButtonSegment(value: l, label: Text(l.label))],
        selected: {_b.layout},
        onSelectionChanged: (s) => setState(() => _b = _b.copyWith(layout: s.first)),
      ),
      _label('More photos for your board (${_b.extraPhotoPaths.length} of ${VisionBoard.maxExtraPhotos})'),
      Wrap(spacing: 10, runSpacing: 10, children: [
        for (final p in _b.extraPhotoPaths)
          SizedBox.square(
            dimension: 84,
            child: Stack(fit: StackFit.expand, children: [
              ClipRRect(borderRadius: BorderRadius.circular(12), child: BoardPhoto(p)),
              Align(
                alignment: Alignment.topRight,
                child: IconButton.filled(
                  tooltip: 'Remove photo',
                  style: IconButton.styleFrom(backgroundColor: Colors.black54, minimumSize: const Size(32, 32), padding: EdgeInsets.zero),
                  icon: const Icon(Icons.close, size: 16, color: Colors.white),
                  onPressed: () => setState(() => _b = _b.copyWith(extraPhotoPaths: [for (final x in _b.extraPhotoPaths) if (x != p) x])),
                ),
              ),
            ]),
          ),
        if (_b.extraPhotoPaths.length < VisionBoard.maxExtraPhotos)
          InkWell(
            key: const Key('extraPhoto'),
            borderRadius: BorderRadius.circular(12),
            onTap: _uploading ? null : () => _photo((p) => _b = _b.copyWith(extraPhotoPaths: [..._b.extraPhotoPaths, p])),
            child: Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: AppColors.deepInk,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.royalGold.withValues(alpha: .5)),
              ),
              child: Center(
                child: _uploading
                    ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.add_photo_alternate_outlined, color: AppColors.royalGold),
              ),
            ),
          ),
      ]),
    ];
  }
}
