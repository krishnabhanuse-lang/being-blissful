import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../domain/affirmations.dart';
import '../domain/board_scene.dart';
import '../domain/goal_area.dart';
import '../domain/vision_board.dart';
import 'render/scene_art.dart';
import 'widgets/board_widgets.dart';

/// What the editor hands back. [next] asks the maker to open the next need.
class GoalEditorResult {
  const GoalEditorResult(this.goal, {this.next = false, this.removed = false});
  final VisionGoal goal;
  final bool next;
  final bool removed;
}

/// Asks the guided questions for one goal.
class GoalEditorScreen extends ConsumerStatefulWidget {
  const GoalEditorScreen({super.key, required this.goal, required this.board, required this.isNew, this.nextLabel, this.progressLabel});
  final VisionGoal goal;
  final VisionBoard board;
  final bool isNew;

  /// Name of the next unanswered need, when there is one.
  final String? nextLabel;
  final String? progressLabel;

  @override
  ConsumerState<GoalEditorScreen> createState() => _GoalEditorScreenState();
}

class _GoalEditorScreenState extends ConsumerState<GoalEditorScreen> {
  late VisionGoal _g = widget.goal;
  late final _title = TextEditingController(text: _g.title);
  late final _why = TextEditingController(text: _g.why);
  late final _affirmation = TextEditingController(text: _g.affirmation ?? '');
  final _step = TextEditingController();
  bool _uploading = false;
  bool _titleError = false;
  late bool _ownWords = _g.affirmation != null;

  GoalArea get _area => _g.area;

  @override
  void dispose() {
    for (final c in [_title, _why, _affirmation, _step]) {
      c.dispose();
    }
    super.dispose();
  }

  VisionGoal get _current => _g.copyWith(
        title: _title.text.trim(),
        why: _why.text.trim(),
        affirmation: () => _ownWords && _affirmation.text.trim().isNotEmpty ? _affirmation.text.trim() : null,
      );

  void _addStep(String text) {
    final t = text.trim();
    if (t.isEmpty || _g.steps.length >= VisionBoard.maxSteps || _g.steps.any((s) => s.text == t)) return;
    setState(() => _g = _g.copyWith(steps: [..._g.steps, ActionStep(t)]));
  }

  void _save({bool next = false}) {
    if (_title.text.trim().isEmpty) {
      setState(() => _titleError = true);
      showBoardMessage(context, 'Write your goal first.');
      return;
    }
    _addStep(_step.text); // a step typed but not added yet
    Navigator.pop(context, GoalEditorResult(_current, next: next));
  }

  Future<void> _pickPhoto() async {
    final path = await pickAndUploadPhoto(context, ref, onBusy: (b) => mounted ? setState(() => _uploading = b) : null);
    if (path != null && mounted) setState(() => _g = _g.copyWith(photoPath: () => path));
  }

  Widget _label(String text, [String? hint]) => Padding(
        padding: const EdgeInsets.only(top: 26, bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          if (hint != null)
            Padding(padding: const EdgeInsets.only(top: 3), child: Text(hint, style: const TextStyle(color: AppColors.mistGrey, fontSize: 13))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final preview = _current;
    final suggestions = [for (final s in _area.steps) if (!_g.steps.any((x) => x.text == s)) s];
    return Scaffold(
      appBar: AppBar(
        title: Text(_area.label),
        actions: [
          if (widget.progressLabel != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Text(widget.progressLabel!, style: const TextStyle(color: AppColors.mistGrey)),
              ),
            ),
          if (!widget.isNew)
            IconButton(
              key: const Key('removeGoal'),
              tooltip: 'Remove this goal',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => Navigator.pop(context, GoalEditorResult(_g, removed: true)),
            ),
        ],
      ),
      body: ListView(
        key: const Key('goalEditorList'),
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          Text(_area.question, style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: 25, height: 1.25)),
          const SizedBox(height: 16),
          TextField(
            key: const Key('goalTitle'),
            controller: _title,
            maxLength: 90,
            maxLines: null,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: 'My goal',
              hintText: 'e.g. ${_area.example}',
              hintMaxLines: 2,
              errorText: _titleError ? 'Write your goal, for example: ${_area.example}' : null,
              errorMaxLines: 2,
            ),
            onChanged: (_) => setState(() => _titleError = false),
          ),
          _label('Why does this matter to you?', 'A strong reason keeps you going.'),
          TextField(
            key: const Key('goalWhy'),
            controller: _why,
            maxLength: 160,
            maxLines: null,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(hintText: 'Because…'),
          ),
          _label('When will you do it?'),
          Row(children: [
            Expanded(
              child: DateField(
                key: const Key('goalStart'),
                label: 'Start',
                value: _g.startDate,
                first: widget.board.startDate,
                last: widget.board.deadline,
                onChanged: (d) => setState(() => _g = _g.copyWith(startDate: d, deadline: _g.deadline.isBefore(d) ? d : _g.deadline)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DateField(
                key: const Key('goalDeadline'),
                label: 'Deadline',
                value: _g.deadline,
                first: _g.startDate,
                last: widget.board.deadline,
                onChanged: (d) => setState(() => _g = _g.copyWith(deadline: d)),
              ),
            ),
          ]),
          _label('What steps will take you there?', 'Tap an idea or write your own.'),
          for (final (i, s) in _g.steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                const Icon(Icons.check_circle_outline, color: AppColors.royalGold, size: 20),
                const SizedBox(width: 10),
                Expanded(child: Text(s.text)),
                IconButton(
                  tooltip: 'Remove step',
                  icon: const Icon(Icons.close, size: 18, color: AppColors.mistGrey),
                  onPressed: () => setState(() => _g = _g.copyWith(steps: [..._g.steps]..removeAt(i))),
                ),
              ]),
            ),
          if (_g.steps.length < VisionBoard.maxSteps) ...[
            TextField(
              key: const Key('stepInput'),
              controller: _step,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 100,
              onSubmitted: (v) {
                _addStep(v);
                _step.clear();
              },
              decoration: InputDecoration(
                hintText: 'Add my own step',
                counterText: '',
                suffixIcon: IconButton(
                  key: const Key('addStep'),
                  tooltip: 'Add step',
                  icon: const Icon(Icons.add_circle, color: AppColors.royalGold),
                  onPressed: () {
                    _addStep(_step.text);
                    _step.clear();
                  },
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in suggestions)
                ActionChip(
                  avatar: const Icon(Icons.add, size: 16, color: AppColors.royalGold),
                  label: Text(s, overflow: TextOverflow.ellipsis),
                  backgroundColor: AppColors.deepInk,
                  onPressed: () => _addStep(s),
                ),
            ]),
          ],
          _label('Picture for this goal', 'Your own photo makes it real. Or use one of ours.'),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 190,
              child: _uploading
                  ? const ColoredBox(color: AppColors.deepInk, child: Center(child: CircularProgressIndicator()))
                  : _g.photoPath != null
                      ? BoardPhoto(_g.photoPath!)
                      : ScenePicture(preview.picture),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const Key('goalPhoto'),
            onPressed: _uploading ? null : _pickPhoto,
            icon: const Icon(Icons.add_a_photo_outlined),
            label: Text(_g.photoPath == null ? 'Use my own photo' : 'Change photo'),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 66,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: BoardScene.values.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final s = BoardScene.values[i];
                final selected = _g.photoPath == null && preview.picture == s;
                return Tooltip(
                  message: s.label,
                  child: InkWell(
                    key: Key('scene-${s.name}'),
                    onTap: () => setState(() => _g = _g.copyWith(scene: () => s, photoPath: () => null)),
                    child: Container(
                      width: 66,
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: selected ? AppColors.royalGold : Colors.transparent, width: 2),
                      ),
                      child: ClipRRect(borderRadius: BorderRadius.circular(8), child: ScenePicture(s)),
                    ),
                  ),
                );
              },
            ),
          ),
          if (preview.title.isNotEmpty) ...[
            _label('Your affirmation'),
            if (_ownWords)
              TextField(
                key: const Key('goalAffirmation'),
                controller: _affirmation,
                maxLength: 300,
                maxLines: null,
                decoration: const InputDecoration(hintText: 'I am…'),
              )
            else
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(Affirmations.forGoal(preview),
                      key: const Key('affirmationPreview'),
                      style: const TextStyle(fontStyle: FontStyle.italic, height: 1.5, color: AppColors.champagne)),
                ),
              ),
            Wrap(spacing: 8, children: [
              if (!_ownWords)
                TextButton.icon(
                  key: const Key('tryAnother'),
                  onPressed: () => setState(() => _g = _g.copyWith(variant: _g.variant + 1)),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Try another'),
                ),
              TextButton.icon(
                key: const Key('ownWords'),
                onPressed: () => setState(() {
                  if (!_ownWords) _affirmation.text = Affirmations.forGoal(preview);
                  _ownWords = !_ownWords;
                }),
                icon: Icon(_ownWords ? Icons.auto_awesome : Icons.edit_outlined, size: 18),
                label: Text(_ownWords ? 'Use the suggested one' : 'Edit the words'),
              ),
            ]),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 12 + MediaQuery.viewInsetsOf(context).bottom),
          child: Row(children: [
            if (widget.nextLabel != null) ...[
              Expanded(
                child: OutlinedButton(
                  key: const Key('saveGoal'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: _uploading ? null : _save,
                  child: const Text('Save'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton(
                  key: const Key('saveAndNext'),
                  onPressed: _uploading ? null : () => _save(next: true),
                  child: Text('Next: ${widget.nextLabel}', maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ] else
              Expanded(
                child: FilledButton(
                  key: const Key('saveGoal'),
                  onPressed: _uploading ? null : _save,
                  child: const Text('Save goal'),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
