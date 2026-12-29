import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:being_blissful/app.dart';
import 'package:being_blissful/features/courses/domain/course_models.dart';
import 'package:being_blissful/features/profile/domain/profile.dart';
import 'package:being_blissful/features/vision_board/data/in_memory_vision_board_repository.dart';
import 'package:being_blissful/features/vision_board/domain/affirmations.dart';
import 'package:being_blissful/features/vision_board/domain/board_scene.dart';
import 'package:being_blissful/features/vision_board/domain/goal_area.dart';
import 'package:being_blissful/features/vision_board/domain/vision_board.dart';
import 'package:being_blissful/features/vision_board/presentation/render/board_exporter.dart';
import 'package:being_blissful/features/vision_board/presentation/render/board_renderer.dart';
import 'package:being_blissful/features/vision_board/presentation/vision_board_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'helpers/fakes.dart';

final _start = DateTime(2027, 1, 1);
final _end = DateTime(2027, 12, 31);

VisionGoal goal(String title, {GoalArea area = GoalArea.other, List<ActionStep> steps = const [], String? photo, String id = 'g'}) =>
    VisionGoal(id: id, area: area, title: title, startDate: _start, deadline: _end, steps: steps, photoPath: photo);

VisionBoard board({List<VisionGoal>? goals, BoardLayout layout = BoardLayout.gallery, String? id = 'b1', bool complete = true}) => VisionBoard(
      id: id,
      clientName: 'Asha Patil',
      themeName: 'My Year of Abundance',
      startDate: _start,
      deadline: _end,
      layout: layout,
      isComplete: complete,
      goals: goals ??
          [
            goal('Build an emergency fund', area: GoalArea.certainty, id: 'g1', steps: const [ActionStep('Open account'), ActionStep('Save monthly')]),
            goal('Travel to Bali', area: GoalArea.travel, id: 'g2'),
          ],
    );

class FakeFiles implements BoardFileActions {
  final saved = <BoardFile>[];
  final shared = <BoardFile>[];
  @override
  Future<bool> save(BoardFile file) async {
    saved.add(file);
    return true;
  }

  @override
  Future<void> share(BoardFile file) async => shared.add(file);
}

final _photo = Uint8List.fromList(img.encodePng(img.Image(width: 40, height: 60)..clear(img.ColorRgb8(10, 200, 30))));

Future<ProviderContainer> pump(WidgetTester tester, InMemoryVisionBoardRepository repo,
    {Size size = const Size(390, 844), FakeFiles? files, List<CourseListItem> courses = const []}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      ...fakeOverrides(
        FakeAuthRepository(signedInAs: 'user-1'),
        FakeProfileRepository(profile: const Profile(id: 'user-1', fullName: 'Asha Patil', onboarded: true)),
        boards: repo,
        courses: FakeCoursesRepository(courses: courses),
      ),
      boardFileActionsProvider.overrideWithValue(files ?? FakeFiles()),
      boardPhotoPickerProvider.overrideWithValue(({required bool camera}) async => PickedPhoto(_photo, 'png')),
    ],
    child: const BeingBlissfulApp(),
  ));
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(BeingBlissfulApp)));
}

Future<void> tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(Key(key));
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> scrollTapKey(WidgetTester tester, String key, String list) async {
  await tester.scrollUntilVisible(find.byKey(Key(key)), 200,
      scrollable: find.descendant(of: find.byKey(ValueKey(list)), matching: find.byType(Scrollable)).first);
  await tapKey(tester, key);
}

void main() {
  group('affirmations', () {
    String s(String title) => Affirmations.goalSentence(goal(title));
    test('fit the way the goal was written', () {
      expect(s('Buy a sunny home'), 'By 31 December 2027, I buy a sunny home. Every step brings me closer.');
      expect(s('I want to run a marathon.'), startsWith('By 31 December 2027, I run a marathon.'));
      expect(s('to be debt free'), startsWith('By 31 December 2027, I am debt free.'));
      expect(s('A loving partner'), 'By 31 December 2027, I joyfully welcome a loving partner into my life.');
      expect(s('Learning the guitar'), startsWith('By 31 December 2027, I am learning the guitar'));
      expect(s('10 lakh rupees'), contains('my goal “10 lakh rupees” is my reality'));
      expect(s('स्वतःचे घर'), contains('“स्वतःचे घर”'));
      expect(s('MBA from IIM'), contains('“MBA from IIM”'));
    });
    test('every suggested example reads naturally', () {
      for (final a in GoalArea.values) {
        expect(Affirmations.goalSentence(goal(a.example, area: a)), isNot(contains('my goal “')), reason: a.example);
        for (var v = 0; v < 3; v++) {
          expect(Affirmations.forGoal(goal(a.example, area: a).copyWith(variant: v)), isNotEmpty);
        }
      }
    });
    test('the main affirmation covers the entire board, and own words win', () {
      final text = Affirmations.forBoard(board());
      for (final part in ['Asha Patil', 'My Year of Abundance', 'certainty', 'I build an emergency fund.', 'I travel to Bali.', '1 January 2027', '31 December 2027']) {
        expect(text, contains(part));
      }
      expect(Affirmations.forBoard(board().copyWith(declaration: () => 'I shine.')), 'I shine.');
      expect(Affirmations.forGoal(goal('Buy a car').copyWith(affirmation: () => 'Mine.')), 'Mine.');
    });
    test('the daily affirmation moves on each day', () {
      expect(Affirmations.ofTheDay(board(), DateTime(2027, 3, 1)), isNot(Affirmations.ofTheDay(board(), DateTime(2027, 3, 2))));
    });
  });

  group('model', () {
    test('survives a database round trip', () {
      final b = board(goals: [goal('Buy a home', area: GoalArea.home, photo: 'u/p.png', steps: const [ActionStep('Save', done: true)])])
          .copyWith(palette: BoardPalette.ocean, layout: BoardLayout.scrapbook, heroPhotoPath: () => 'u/h.png', extraPhotoPaths: ['u/e.png']);
      final row = jsonDecode(jsonEncode({...b.toRow(), 'id': 'b1'})) as Map<String, dynamic>;
      final back = VisionBoard.fromRow(row);
      expect(back.toRow(), b.toRow());
      expect(back.photoPaths, {'u/p.png', 'u/h.png', 'u/e.png'});
    });
    test('goal dates follow the board dates and stay inside them', () {
      final b = board(goals: [goal('A', id: '1'), goal('B', id: '2').copyWith(deadline: DateTime(2027, 11, 1))]);
      final moved = b.withDates(_start, DateTime(2027, 6, 30));
      expect(moved.goals.map((g) => g.deadline), [DateTime(2027, 6, 30), DateTime(2027, 6, 30)]);
      final longer = b.withDates(_start, DateTime(2028, 1, 1));
      expect(longer.goals.map((g) => g.deadline), [DateTime(2028, 1, 1), DateTime(2027, 11, 1)]);
    });
    test('months end on real dates', () => expect(addMonths(DateTime(2026, 8, 31), 6), DateTime(2027, 2, 28)));
    test('pictures match the words of the goal', () {
      expect(BoardScene.forGoal('Buy a new car', BoardScene.sunrise), BoardScene.car);
      expect(BoardScene.forGoal('Careful planning', BoardScene.sunrise), BoardScene.sunrise);
      expect(goal('Travel to Bali').picture, BoardScene.beach);
      // Two goals about places: the second one keeps the picture of its own area
      final b = board(goals: [goal('Visit Goa', id: '1', area: GoalArea.variety), goal('Trip to Bali', id: '2', area: GoalArea.relationship)]);
      expect(b.goals.map(b.pictureOf), [BoardScene.beach, BoardScene.hearts]);
      final money = board(goals: [goal('Build an emergency fund', id: '1', area: GoalArea.certainty), goal('Earn 1 lakh', id: '2', area: GoalArea.wealth)]);
      expect(money.goals.map(money.pictureOf), [BoardScene.lighthouse, BoardScene.wealth]);
    });
  });

  group('drawing', () {
    test('tiles: every goal gets a place', () {
      for (var n = 1; n <= 22; n++) {
        for (final aspect in [.5, .8, 1.2]) {
          final rows = BoardRenderer.rowsFor(n, aspect);
          expect(rows.fold(0, (a, b) => a + b), n);
          expect(rows.every((r) => r > 0), isTrue);
        }
      }
    });

    testWidgets('every size, layout and colour draws; long text stays on the page', (tester) async {
      await tester.runAsync(() async {
        final long = List.filled(12, 'extraordinary').join(' ');
        for (final n in [1, 5, 16]) {
          for (final layout in BoardLayout.values) {
            final b = board(layout: layout, goals: [
              for (var i = 0; i < n; i++)
                goal(i.isEven ? long.substring(0, 90) : 'Run', id: '$i', area: GoalArea.values[i], steps: [for (var k = 0; k < 10; k++) ActionStep(long.substring(0, 100), done: k.isEven)])
                    .copyWith(why: long.substring(0, 160)),
            ]).copyWith(palette: BoardPalette.values[n % 6], themeName: long.substring(0, 60));
            final r = BoardRenderer(b, const {});
            for (final page in [r.boardPage(), r.boardPage(BoardRenderer.phone), r.affirmationPoster(), ...r.affirmationPages(), ...r.planPages()]) {
              final rec = ui.PictureRecorder();
              page.paint(Canvas(rec));
              rec.endRecording().dispose();
            }
            for (final page in [...r.affirmationPages(), ...r.planPages()]) {
              expect(page.size, BoardRenderer.a4);
            }
          }
        }
      });
    });

    testWidgets('exports are real PDF and JPG files', (tester) async {
      await tester.runAsync(() async {
        final r = BoardRenderer(board().copyWith(themeName: 'Peace / Love: 2027?'), const {});
        final pdf = await BoardExporter.build(r, BoardFormat.pdf);
        expect(ascii.decode(pdf.bytes.sublist(0, 5)), '%PDF-');
        expect(RegExp(r'/Type\s*/Page\b').allMatches(latin1.decode(pdf.bytes)).length, 3);
        expect(pdf.name, 'Peace-Love-2027-Vision-Board.pdf');
        final jpg = await BoardExporter.build(r, BoardFormat.wallpaperJpg);
        final decoded = img.decodeJpg(jpg.bytes)!;
        expect((decoded.width, decoded.height), (1080, 2340));
      });
    });
  });

  testWidgets('make a board from start to finish', (tester) async {
    final repo = InMemoryVisionBoardRepository();
    await pump(tester, repo);
    await tapKey(tester, 'visionBoardCard');
    await tapKey(tester, 'newBoard');

    // About you: name is filled in, theme is required
    expect(find.widgetWithText(TextField, 'Asha Patil'), findsOneWidget);
    await tapKey(tester, 'makerNext');
    expect(find.text('Give your vision board a theme name.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('themeName')), 'My Best Year');
    await tapKey(tester, 'months-6');
    await tapKey(tester, 'makerNext');
    expect(repo.boards.single.isComplete, isFalse); // draft kept

    // Six needs: answer two in a row
    await tapKey(tester, 'area-certainty');
    expect(find.text(GoalArea.certainty.question), findsOneWidget);
    await tapKey(tester, 'saveGoal');
    expect(find.textContaining('Write your goal, for example'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('goalTitle')), 'Build an emergency fund');
    await tester.pumpAndSettle();
    await scrollTapKey(tester, 'addStep', 'goalEditorList');
    await tester.enterText(find.byKey(const Key('stepInput')), 'Open a savings account');
    await tapKey(tester, 'addStep');
    expect(find.text('Open a savings account'), findsOneWidget);
    await scrollTapKey(tester, 'goalPhoto', 'goalEditorList');
    await tester.tap(find.byKey(const Key('fromGallery')));
    // Photo decoding is real work, so give it real time.
    for (var i = 0; i < 50 && find.byType(RawImage).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    }
    expect(repo.photos, hasLength(1));
    await tapKey(tester, 'saveAndNext');
    expect(find.text(GoalArea.variety.question), findsOneWidget);
    await tester.enterText(find.byKey(const Key('goalTitle')), 'Visit three new places');
    await tapKey(tester, 'saveGoal');
    await tapKey(tester, 'makerNext');

    // Special goal
    await tapKey(tester, 'add-home');
    await tester.enterText(find.byKey(const Key('goalTitle')), 'Buy a sunny home');
    await tapKey(tester, 'saveGoal');
    await tapKey(tester, 'makerNext');

    // Look
    await scrollTapKey(tester, 'palette-emerald', 'makerStep3');
    await tapKey(tester, 'makerNext');

    final saved = repo.boards.single;
    expect(saved.isComplete, isTrue);
    expect(saved.goals.map((g) => g.area), [GoalArea.certainty, GoalArea.variety, GoalArea.home]);
    expect(saved.goals.first.steps.single.text, 'Open a savings account');
    expect(saved.goals.first.photoPath, isNotNull);
    expect(saved.palette, BoardPalette.emerald);
    expect(saved.deadline, addMonths(saved.startDate, 6));
    expect(find.byKey(const Key('boardPicture')), findsOneWidget);

    await tester.tap(find.text('Affirmations'));
    await tester.pumpAndSettle();
    expect(find.textContaining('I buy a sunny home.'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tick steps, edit the affirmation, delete', (tester) async {
    final repo = InMemoryVisionBoardRepository(boards: [board()]);
    await pump(tester, repo);
    expect(find.text('Today’s affirmation'), findsOneWidget);
    await tapKey(tester, 'visionBoardCard');
    await tapKey(tester, 'board-b1');
    await tester.tap(find.text('Action plan'));
    await tester.pumpAndSettle();
    // Two quick taps: both must be kept
    await tester.tap(find.byKey(const Key('step-g1-0')));
    await tester.tap(find.byKey(const Key('step-g1-1')));
    await tester.pumpAndSettle();
    expect(find.text('2 of 2 steps done'), findsOneWidget);
    expect(repo.boards.single.stepsDone, 2);

    await tester.tap(find.text('Affirmations'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'editDeclaration');
    await tester.enterText(find.byKey(const Key('declarationInput')), 'I am unstoppable.');
    await tapKey(tester, 'saveDeclaration');
    expect(repo.boards.single.declaration, 'I am unstoppable.');
    expect(repo.boards.single.stepsDone, 2);

    await tapKey(tester, 'deleteBoard');
    await tapKey(tester, 'confirmDelete');
    expect(repo.boards, isEmpty);
    expect(find.text('Make my vision board'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('download saves the chosen file', (tester) async {
    final files = FakeFiles();
    await pump(tester, InMemoryVisionBoardRepository(boards: [board()]), files: files);
    await tapKey(tester, 'visionBoardCard');
    await tapKey(tester, 'board-b1');
    await tapKey(tester, 'downloadBoard');
    await tester.tap(find.byKey(const Key('download-wallpaperJpg')));
    await tester.pump();
    for (var i = 0; i < 100 && files.saved.isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(files.saved.single.name, 'My-Year-of-Abundance-Wallpaper.jpg');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('paid version: view one board free, pay to download or add more', (tester) async {
    final repo = InMemoryVisionBoardRepository(
        boards: [board()],
        currentAccess: const VisionBoardAccess(paidMode: true, unlocked: false, unlockCourseId: 'vb', priceInr: 499));
    await pump(tester, repo, courses: const [CourseListItem(id: 'vb', title: 'Vision Board Maker', priceInr: 499, isFree: false)]);
    await tapKey(tester, 'visionBoardCard');
    await tapKey(tester, 'newBoard');
    expect(find.text('Your free plan includes one vision board.'), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'board-b1');
    expect(find.byKey(const Key('boardPicture')), findsOneWidget);
    await tapKey(tester, 'downloadBoard');
    expect(find.byKey(const Key('download-pdf')), findsNothing);
    await tapKey(tester, 'unlockBoards');
    expect(find.text('Vision Board Maker'), findsWidgets); // the course page, with cart and Razorpay
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(320, 568), Size(412, 915), Size(800, 1280)]) {
    testWidgets('maker and board fit ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      await pump(tester, InMemoryVisionBoardRepository(boards: [board()]), size: size);
      await tapKey(tester, 'visionBoardCard');
      await tapKey(tester, 'board-b1');
      expect(tester.takeException(), isNull);
      await tapKey(tester, 'editBoard');
      await tapKey(tester, 'makerNext');
      await tapKey(tester, 'area-certainty');
      expect(tester.takeException(), isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tapKey(tester, 'makerNext');
      await tapKey(tester, 'makerNext');
      expect(tester.takeException(), isNull);
    });
  }
}
