import 'board_scene.dart';

/// What a goal is about: one of the six core human needs, or a special goal.
/// Holds the guided question the maker asks for that area.
enum GoalArea {
  // ── The six human needs ──
  certainty(
    label: 'Certainty',
    meaning: 'Safety, stability and comfort',
    question: 'What would make you feel safe, stable and secure?',
    example: 'Build a 6-month emergency fund',
    steps: ['Write down where I stand today', 'Set one fixed weekly habit', 'Review my progress every Sunday'],
    scene: BoardScene.lighthouse,
    isNeed: true,
  ),
  variety(
    label: 'Variety',
    meaning: 'Adventure, fun and new experiences',
    question: 'What new experience or adventure do you want to live?',
    example: 'Visit three new places this year',
    steps: ['List 10 experiences that excite me', 'Choose one and fix a date', 'Try one new thing every month'],
    scene: BoardScene.balloons,
    isNeed: true,
  ),
  significance(
    label: 'Significance',
    meaning: 'Feeling valued, unique and proud',
    question: 'What achievement would make you truly proud of yourself?',
    example: 'Speak on stage to 500 people',
    steps: ['Describe what success looks like', 'Practise my skill for 30 minutes a day', 'Share my work with the world'],
    scene: BoardScene.summit,
    isNeed: true,
  ),
  connection(
    label: 'Love & Connection',
    meaning: 'Closeness with people who matter',
    question: 'Which relationships do you want to deepen, and how?',
    example: 'Spend every Sunday with my family',
    steps: ['Plan one meaningful moment every week', 'Listen fully, without my phone', 'Say thank you every day'],
    scene: BoardScene.hearts,
    isNeed: true,
  ),
  growth(
    label: 'Growth',
    meaning: 'Learning and becoming more',
    question: 'What do you want to learn or become better at?',
    example: 'Complete my coaching certification',
    steps: ['Choose one course, book or mentor', 'Block learning time in my calendar', 'Apply one new idea every week'],
    scene: BoardScene.sprout,
    isNeed: true,
  ),
  contribution(
    label: 'Contribution',
    meaning: 'Giving back and serving others',
    question: 'How do you want to give back or make a difference?',
    example: 'Sponsor the education of two children',
    steps: ['Choose a cause close to my heart', 'Give time or money every month', 'Invite one friend to join me'],
    scene: BoardScene.lanterns,
    isNeed: true,
  ),

  // ── Special goals ──
  health(
    label: 'Health & Fitness',
    meaning: 'Energy, strength and wellbeing',
    question: 'How do you want your body and energy to feel?',
    example: 'Run a 10 km race',
    steps: ['Fix my sleep and wake-up time', 'Move my body five days a week', 'Plan my meals every Sunday'],
    scene: BoardScene.meditation,
  ),
  career(
    label: 'Career & Business',
    meaning: 'Work that fulfils you',
    question: 'What do you want to achieve in your work or business?',
    example: 'Grow my business to 100 clients',
    steps: ['Set my target for each month', 'Do the most important task first every day', 'Review my numbers every week'],
    scene: BoardScene.skyline,
  ),
  wealth(
    label: 'Money & Wealth',
    meaning: 'Income, savings and freedom',
    question: 'What is your money goal? Add the amount if you know it.',
    example: 'Earn ₹1 lakh every month',
    steps: ['Track every rupee for 30 days', 'Automate my savings', 'Add one new source of income'],
    scene: BoardScene.wealth,
  ),
  home(
    label: 'Dream Home',
    meaning: 'The space you want to live in',
    question: 'What does your dream home look like?',
    example: 'Buy a sunny 3-bedroom home',
    steps: ['Decide my budget and location', 'Save for the down payment', 'Visit three homes every month'],
    scene: BoardScene.home,
  ),
  car(
    label: 'Dream Vehicle',
    meaning: 'The ride you are working for',
    question: 'Which vehicle do you want to own?',
    example: 'Drive my own electric car',
    steps: ['Take a test drive', 'Open a separate savings account', 'Compare models and offers'],
    scene: BoardScene.car,
  ),
  travel(
    label: 'Travel',
    meaning: 'Places you want to see',
    question: 'Where in the world do you want to go?',
    example: 'Travel to Bali with my family',
    steps: ['Fix the travel month', 'Make a budget and start a travel fund', 'Book the tickets'],
    scene: BoardScene.beach,
  ),
  relationship(
    label: 'Marriage & Family',
    meaning: 'Your partner and your family',
    question: 'What do you wish for your marriage or family?',
    example: 'Create a loving, peaceful home',
    steps: ['Share this vision with my partner', 'Plan a weekly date or family evening', 'Solve one issue with kindness'],
    scene: BoardScene.hearts,
  ),
  spiritual(
    label: 'Spiritual & Inner Peace',
    meaning: 'Calm, faith and purpose',
    question: 'What would bring you inner peace?',
    example: 'Meditate for 20 minutes every morning',
    steps: ['Create a quiet corner at home', 'Begin with 5 minutes every morning', 'Write three gratitudes every night'],
    scene: BoardScene.lotus,
  ),
  education(
    label: 'Education',
    meaning: 'Degrees, exams and skills',
    question: 'What do you want to study or qualify in?',
    example: 'Pass my final exam with distinction',
    steps: ['Make a study timetable', 'Finish one chapter every week', 'Take a mock test every month'],
    scene: BoardScene.books,
  ),
  other(
    label: 'My Special Goal',
    meaning: 'Anything else your heart wants',
    question: 'What else do you truly want?',
    example: 'Publish my first book',
    steps: ['Write down the first small step', 'Give it one hour every week', 'Celebrate every milestone'],
    scene: BoardScene.sunrise,
  );

  const GoalArea({
    required this.label,
    required this.meaning,
    required this.question,
    required this.example,
    required this.steps,
    required this.scene,
    this.isNeed = false,
  });

  final String label;
  final String meaning;
  final String question;
  final String example;

  /// Ready-made action steps the student can tap to add.
  final List<String> steps;
  final BoardScene scene;
  final bool isNeed;

  static final needs = [for (final a in values) if (a.isNeed) a];
  static final special = [for (final a in values) if (!a.isNeed) a];

  static GoalArea parse(Object? v) => values.firstWhere((a) => a.name == v, orElse: () => other);
}
