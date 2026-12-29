import 'dart:typed_data';

import 'board_scene.dart';
import 'goal_area.dart';

/// Calendar dates only (no time zone shifts).
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
DateTime _date(Object? v, DateTime fallback) {
  final d = v is String ? DateTime.tryParse(v) : null;
  return d == null ? fallback : dateOnly(d);
}

/// Adds calendar months, keeping to the last day of shorter months.
DateTime addMonths(DateTime d, int months) {
  final lastDay = DateTime(d.year, d.month + months + 1, 0).day;
  return DateTime(d.year, d.month + months, d.day > lastDay ? lastDay : d.day);
}

enum BoardPalette {
  midnightGold('Midnight Gold'),
  ivoryGold('Ivory Gold'),
  roseBlush('Rose Blush'),
  emerald('Emerald'),
  ocean('Ocean'),
  lavender('Lavender');

  const BoardPalette(this.label);
  final String label;
}

enum BoardLayout {
  gallery('Gallery'),
  scrapbook('Scrapbook');

  const BoardLayout(this.label);
  final String label;
}

class ActionStep {
  const ActionStep(this.text, {this.done = false});
  final String text;
  final bool done;

  ActionStep toggled() => ActionStep(text, done: !done);
  Map<String, dynamic> toMap() => {'text': text, 'done': done};
  factory ActionStep.fromMap(Map<dynamic, dynamic> m) =>
      ActionStep((m['text'] as String?) ?? '', done: m['done'] == true);
}

class VisionGoal {
  const VisionGoal({
    required this.id,
    required this.area,
    required this.title,
    required this.startDate,
    required this.deadline,
    this.why = '',
    this.steps = const [],
    this.scene,
    this.photoPath,
    this.affirmation,
    this.variant = 0,
  });

  final String id;
  final GoalArea area;
  final String title;
  final String why;
  final DateTime startDate;
  final DateTime deadline;
  final List<ActionStep> steps;

  /// Built-in picture chosen by the student (null = matched to the goal's words).
  final BoardScene? scene;

  /// The student's own photo; wins over [scene].
  final String? photoPath;

  /// Student's own wording (null = written by the app).
  final String? affirmation;

  /// Which wording the app uses; "Try another" moves to the next.
  final int variant;

  /// On a board use [VisionBoard.pictureOf], which avoids repeats.
  BoardScene get picture => scene ?? BoardScene.forGoal(title, area.scene);
  int get stepsDone => steps.where((s) => s.done).length;

  VisionGoal copyWith({
    String? title,
    String? why,
    DateTime? startDate,
    DateTime? deadline,
    List<ActionStep>? steps,
    BoardScene? Function()? scene,
    String? Function()? photoPath,
    String? Function()? affirmation,
    int? variant,
  }) =>
      VisionGoal(
        id: id,
        area: area,
        title: title ?? this.title,
        why: why ?? this.why,
        startDate: startDate ?? this.startDate,
        deadline: deadline ?? this.deadline,
        steps: steps ?? this.steps,
        scene: scene == null ? this.scene : scene(),
        photoPath: photoPath == null ? this.photoPath : photoPath(),
        affirmation: affirmation == null ? this.affirmation : affirmation(),
        variant: variant ?? this.variant,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'area': area.name,
        'title': title,
        'why': why,
        'start': _iso(startDate),
        'deadline': _iso(deadline),
        'steps': [for (final s in steps) s.toMap()],
        'scene': scene?.name,
        'photo': photoPath,
        'affirmation': affirmation,
        'variant': variant,
      };

  factory VisionGoal.fromMap(Map<dynamic, dynamic> m, {required DateTime start, required DateTime end}) => VisionGoal(
        id: m['id'] as String,
        area: GoalArea.parse(m['area']),
        title: (m['title'] as String?) ?? '',
        why: (m['why'] as String?) ?? '',
        startDate: _date(m['start'], start),
        deadline: _date(m['deadline'], end),
        steps: [for (final s in (m['steps'] as List?) ?? const []) ActionStep.fromMap(s as Map)],
        scene: BoardScene.tryParse(m['scene']),
        photoPath: m['photo'] as String?,
        affirmation: m['affirmation'] as String?,
        variant: (m['variant'] as num?)?.toInt() ?? 0,
      );
}

class VisionBoard {
  const VisionBoard({
    this.id,
    required this.clientName,
    required this.themeName,
    required this.startDate,
    required this.deadline,
    this.goals = const [],
    this.palette = BoardPalette.midnightGold,
    this.layout = BoardLayout.gallery,
    this.heroPhotoPath,
    this.extraPhotoPaths = const [],
    this.declaration,
    this.isComplete = false,
  });

  static const maxGoals = 16;
  static const maxExtraPhotos = 6;
  static const maxSteps = 10;

  /// Null until first saved.
  final String? id;
  final String clientName;
  final String themeName;
  final DateTime startDate;
  final DateTime deadline;
  final List<VisionGoal> goals;
  final BoardPalette palette;
  final BoardLayout layout;
  final String? heroPhotoPath;
  final List<String> extraPhotoPaths;

  /// Student's own wording of the whole-board affirmation (null = written by the app).
  final String? declaration;
  final bool isComplete;

  Set<String> get photoPaths => {
        if (heroPhotoPath != null) heroPhotoPath!,
        for (final g in goals)
          if (g.photoPath != null) g.photoPath!,
        ...extraPhotoPaths,
      };

  int get totalSteps => goals.fold(0, (n, g) => n + g.steps.length);
  int get stepsDone => goals.fold(0, (n, g) => n + g.stepsDone);
  double get progress => totalSteps == 0 ? 0 : stepsDone / totalSteps;

  /// Whole days left (0 once the deadline has passed).
  int daysLeft(DateTime now) {
    final d = DateTime.utc(deadline.year, deadline.month, deadline.day)
        .difference(DateTime.utc(now.year, now.month, now.day))
        .inDays;
    return d < 0 ? 0 : d;
  }

  /// The built-in picture for [goal], avoiding repeats: a goal that matches its own
  /// area's picture keeps it, and others fall back to theirs when a picture is taken.
  BoardScene pictureOf(VisionGoal goal) {
    bool fixed(VisionGoal g) => g.scene != null || g.picture == g.area.scene;
    if (fixed(goal)) return goal.picture;
    final used = {
      for (final g in goals)
        if (g.photoPath == null && fixed(g)) g.picture,
    };
    for (final g in goals) {
      if (g.photoPath != null || fixed(g)) continue;
      final pick = [g.picture, g.area.scene].firstWhere((s) => !used.contains(s), orElse: () => g.picture);
      if (g.id == goal.id) return pick;
      used.add(pick);
    }
    return goal.picture;
  }

  VisionGoal? goalFor(GoalArea area) => goals.where((g) => g.area == area).firstOrNull;

  /// Adds the goal, or replaces the one with the same id. Order follows [GoalArea].
  VisionBoard withGoal(VisionGoal goal) {
    final next = [for (final g in goals) if (g.id != goal.id) g, goal];
    final order = {for (final (i, g) in next.indexed) g.id: i};
    next.sort((a, b) {
      final byArea = a.area.index.compareTo(b.area.index);
      return byArea != 0 ? byArea : order[a.id]!.compareTo(order[b.id]!);
    });
    return copyWith(goals: next);
  }

  VisionBoard withoutGoal(String goalId) => copyWith(goals: [for (final g in goals) if (g.id != goalId) g]);

  VisionBoard toggleStep(String goalId, int index) => copyWith(goals: [
        for (final g in goals)
          g.id != goalId
              ? g
              : g.copyWith(steps: [for (final (i, s) in g.steps.indexed) i == index ? s.toggled() : s]),
      ]);

  /// Changes the board dates; goal dates that used the old board dates follow, others are kept inside.
  VisionBoard withDates(DateTime start, DateTime end) {
    DateTime clamp(DateTime d) => d.isBefore(start) ? start : (d.isAfter(end) ? end : d);
    return copyWith(startDate: start, deadline: end, goals: [
      for (final g in goals)
        g.copyWith(
          startDate: g.startDate == startDate ? start : clamp(g.startDate),
          deadline: g.deadline == deadline ? end : clamp(g.deadline),
        ),
    ]);
  }

  VisionBoard copyWith({
    String? id,
    String? clientName,
    String? themeName,
    DateTime? startDate,
    DateTime? deadline,
    List<VisionGoal>? goals,
    BoardPalette? palette,
    BoardLayout? layout,
    String? Function()? heroPhotoPath,
    List<String>? extraPhotoPaths,
    String? Function()? declaration,
    bool? isComplete,
  }) =>
      VisionBoard(
        id: id ?? this.id,
        clientName: clientName ?? this.clientName,
        themeName: themeName ?? this.themeName,
        startDate: startDate ?? this.startDate,
        deadline: deadline ?? this.deadline,
        goals: goals ?? this.goals,
        palette: palette ?? this.palette,
        layout: layout ?? this.layout,
        heroPhotoPath: heroPhotoPath == null ? this.heroPhotoPath : heroPhotoPath(),
        extraPhotoPaths: extraPhotoPaths ?? this.extraPhotoPaths,
        declaration: declaration == null ? this.declaration : declaration(),
        isComplete: isComplete ?? this.isComplete,
      );

  /// Database columns (everything except id).
  Map<String, dynamic> toRow() => {
        'client_name': clientName.trim(),
        'theme_name': themeName.trim(),
        'start_date': _iso(startDate),
        'deadline': _iso(deadline),
        'is_complete': isComplete,
        'content': {
          'goals': [for (final g in goals) g.toMap()],
          'palette': palette.name,
          'layout': layout.name,
          'hero': heroPhotoPath,
          'photos': extraPhotoPaths,
          'declaration': declaration,
        },
      };

  factory VisionBoard.fromRow(Map<String, dynamic> m) {
    final c = Map<String, dynamic>.from((m['content'] as Map?) ?? const {});
    final start = DateTime.parse(m['start_date'] as String);
    final end = DateTime.parse(m['deadline'] as String);
    return VisionBoard(
      id: m['id'] as String,
      clientName: m['client_name'] as String,
      themeName: m['theme_name'] as String,
      startDate: dateOnly(start),
      deadline: dateOnly(end),
      isComplete: m['is_complete'] == true,
      goals: [for (final g in (c['goals'] as List?) ?? const []) VisionGoal.fromMap(g as Map, start: start, end: end)],
      palette: BoardPalette.values.firstWhere((p) => p.name == c['palette'], orElse: () => BoardPalette.midnightGold),
      layout: BoardLayout.values.firstWhere((l) => l.name == c['layout'], orElse: () => BoardLayout.gallery),
      heroPhotoPath: c['hero'] as String?,
      extraPhotoPaths: List<String>.from((c['photos'] as List?) ?? const []),
      declaration: c['declaration'] as String?,
    );
  }
}

/// Free / paid state, decided by the server.
class VisionBoardAccess {
  const VisionBoardAccess({this.paidMode = false, this.unlocked = true, this.unlockCourseId, this.priceInr, this.freeBoards = 1});

  /// The admin has switched the maker to the paid version.
  final bool paidMode;

  /// This student may use everything.
  final bool unlocked;

  /// Buying this course unlocks the maker (same cart, Razorpay and bank-transfer flow as any course).
  final String? unlockCourseId;
  final num? priceInr;
  final int freeBoards;

  bool get canDownload => unlocked;
  bool canCreate(int existing) => unlocked || existing < freeBoards;

  factory VisionBoardAccess.fromMap(Map<String, dynamic> m) => VisionBoardAccess(
        paidMode: m['paid_mode'] == true,
        unlocked: m['unlocked'] == true,
        unlockCourseId: m['course_id'] as String?,
        priceInr: m['price_inr'] as num?,
        freeBoards: (m['free_boards'] as num?)?.toInt() ?? 1,
      );
}

abstract interface class VisionBoardRepository {
  Future<List<VisionBoard>> myBoards();

  /// Inserts or updates; returns the saved board with its id.
  Future<VisionBoard> save(VisionBoard board);
  Future<void> delete(VisionBoard board);

  /// Stores a photo privately and returns its path.
  Future<String> uploadPhoto(Uint8List bytes, String extension);
  Future<Uint8List> loadPhoto(String path);

  /// Best effort: never throws.
  Future<void> removePhotos(Iterable<String> paths);
  Future<VisionBoardAccess> access();
}
