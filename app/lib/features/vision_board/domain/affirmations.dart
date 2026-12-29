import 'package:intl/intl.dart';

import 'goal_area.dart';
import 'vision_board.dart';

/// Writes affirmations from the student's own goals, in the present tense.
/// Runs on the phone: no internet or AI service needed.
abstract final class Affirmations {
  static final _dateFmt = DateFormat('d MMMM yyyy');

  /// The affirmation shown for [goal]: the student's own words if they wrote any.
  static String forGoal(VisionGoal goal) {
    final own = goal.affirmation?.trim() ?? '';
    if (own.isNotEmpty) return own;
    final identity = _identity[goal.area]!;
    return '${identity[goal.variant % identity.length]} ${goalSentence(goal)}';
  }

  /// One affirmation for the entire board.
  static String forBoard(VisionBoard b) {
    final own = b.declaration?.trim() ?? '';
    if (own.isNotEmpty) return own;
    final needs = <String>[
      for (final a in GoalArea.needs)
        if (b.goals.any((g) => g.area == a)) _needNoun[a]!,
    ];
    final name = b.clientName.trim();
    return [
      'I${name.isEmpty ? '' : ', $name,'} am living my vision, “${b.themeName.trim()}”.',
      if (needs.isNotEmpty) 'I fill my life with ${_join(needs)}.',
      for (final g in b.goals) _claim(g.title),
      'From ${_dateFmt.format(b.startDate)} to ${_dateFmt.format(b.deadline)}, I take one step every day.',
      'I trust myself, I celebrate every win, and I am grateful for the life I am creating.',
    ].join(' ');
  }

  /// Affirmation of the day: walks through the whole board, one line a day.
  static String ofTheDay(VisionBoard b, DateTime now) {
    if (b.goals.isEmpty) return forBoard(b);
    final day = DateTime.utc(now.year, now.month, now.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
    return forGoal(b.goals[day % b.goals.length]);
  }

  /// "By 31 December 2027, I run a 10 km race. I am ready, and I begin today."
  static String goalSentence(VisionGoal goal) {
    final by = 'By ${_dateFmt.format(goal.deadline)}';
    final (kind, phrase) = _parse(goal.title);
    final ending = _endings[(goal.area.index + goal.variant) % _endings.length];
    return switch (kind) {
      _Kind.verb => '$by, I $phrase. $ending',
      _Kind.gerund => '$by, I am $phrase. $ending',
      _Kind.noun => '$by, I joyfully welcome $phrase into my life.',
      _Kind.quote => '$by, my goal “$phrase” is my reality, and I am grateful.',
    };
  }

  static const _endings = [
    'Every step brings me closer.',
    'I enjoy every moment of the journey.',
    'I am proud of how far I have come.',
    'I do it with joy and gratitude.',
    'I am ready, and I begin today.',
  ];

  static String _claim(String title) {
    final (kind, phrase) = _parse(title);
    return switch (kind) {
      _Kind.verb => 'I $phrase.',
      _Kind.gerund => 'I am $phrase.',
      _Kind.noun => 'I welcome $phrase.',
      _Kind.quote => 'My goal “$phrase” is becoming real.',
    };
  }

  static String _join(List<String> w) =>
      w.length == 1 ? w.first : '${w.sublist(0, w.length - 1).join(', ')} and ${w.last}';

  static final _lead = RegExp(
      r'^(i\s+(really\s+)?(want|wish|hope|plan|need|intend|would like|am going)\s+to|i\s+will|i\s+would\s+love\s+to|my\s+(goal|dream|target)\s+is\s+to|to)\s+',
      caseSensitive: false);
  static final _leadNoun =
      RegExp(r'^(i\s+(really\s+)?(want|wish\s+for|need)|my\s+(goal|dream|target)\s+is)\s+', caseSensitive: false);

  static (_Kind, String) _parse(String raw) {
    var t = raw.trim().replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r'[.!।,;:]+$'), '');
    final afterTo = t.replaceFirst(_lead, '');
    final saidTo = afterTo != t;
    t = saidTo ? afterTo : t.replaceFirst(_leadNoun, '');
    if (t.isEmpty) return (_Kind.quote, raw.trim());

    final first = t.split(' ').first;
    final word = first.toLowerCase();
    final rest = t.substring(first.length);
    if (word == 'be' || word == 'become') return (_Kind.verb, '${word == 'be' ? 'am' : word}$rest');
    if (saidTo || _verbs.contains(word)) return (_Kind.verb, '$word$rest');
    if (word.length > 4 && word.endsWith('ing') && !_notGerund.contains(word)) return (_Kind.gerund, '$word$rest');
    if (_nounStart.contains(word)) return (_Kind.noun, '$word$rest');
    return (_Kind.quote, t);
  }

  static const _notGerund = {'wedding', 'morning', 'evening', 'wellbeing', 'spring', 'string', 'nothing', 'everything', 'something'};
  static const _nounStart = {
    'a', 'an', 'the', 'my', 'our', 'more', 'new', 'better', 'good', 'great', 'inner', 'financial', 'peace', 'love',
    'happiness', 'happy', 'healthy', 'one', 'two', 'three', 'four', 'five', 'six', 'ten', 'some', 'strong', 'loving',
  };
  static const _verbs = {
    'achieve', 'acquire', 'add', 'adopt', 'appear', 'ask', 'attend', 'attract', 'balance', 'begin', 'book', 'bring',
    'build', 'buy', 'care', 'celebrate', 'change', 'choose', 'clear', 'climb', 'close', 'coach', 'complete', 'connect',
    'construct', 'contribute', 'control', 'cook', 'create', 'cure', 'cycle', 'dance', 'deepen', 'deliver', 'design',
    'develop', 'do', 'donate', 'double', 'drink', 'drive', 'earn', 'eat', 'enjoy', 'enroll', 'establish', 'exercise',
    'expand', 'experience', 'explore', 'feed', 'feel', 'find', 'finish', 'fly', 'follow', 'forgive', 'gain', 'get',
    'gift', 'give', 'go', 'grow', 'have', 'heal', 'help', 'hike', 'hire', 'host', 'improve', 'increase', 'inspire',
    'invest', 'join', 'keep', 'launch', 'lead', 'learn', 'let', 'listen', 'live', 'lose', 'lower', 'maintain', 'make',
    'manage', 'marry', 'master', 'meditate', 'meet', 'mentor', 'move', 'open', 'organise', 'organize', 'overcome',
    'own', 'paint', 'pass', 'pay', 'perform', 'plan', 'plant', 'play', 'practice', 'practise', 'pray', 'publish',
    'purchase', 'quit', 'raise', 'reach', 'read', 'receive', 'record', 'reduce', 'release', 'renovate', 'repay',
    'run', 'save', 'scale', 'secure', 'see', 'sell', 'serve', 'set', 'share', 'sing', 'sleep', 'speak', 'spend',
    'sponsor', 'start', 'stay', 'stop', 'strengthen', 'study', 'succeed', 'support', 'swim', 'take', 'teach', 'train',
    'transform', 'travel', 'trek', 'try', 'uplift', 'visit', 'volunteer', 'wake', 'walk', 'win', 'work', 'write',
  };

  static const _needNoun = {
    GoalArea.certainty: 'certainty',
    GoalArea.variety: 'adventure',
    GoalArea.significance: 'significance',
    GoalArea.connection: 'love and connection',
    GoalArea.growth: 'growth',
    GoalArea.contribution: 'contribution',
  };

  static const _identity = <GoalArea, List<String>>{
    GoalArea.certainty: [
      'I am safe, steady and secure in who I am.',
      'I trust myself to handle whatever comes my way.',
      'My life stands on strong foundations, and I build them daily.',
    ],
    GoalArea.variety: [
      'I say yes to life and its beautiful surprises.',
      'I am open, curious and ready for adventure.',
      'New experiences energise me and make me feel alive.',
    ],
    GoalArea.significance: [
      'I am worthy, capable and proud of who I am.',
      'My gifts matter, and I share them with confidence.',
      'I honour my unique path and I shine without apology.',
    ],
    GoalArea.connection: [
      'I give love freely and I receive it with an open heart.',
      'I am surrounded by people who love and support me.',
      'My relationships grow deeper and kinder every day.',
    ],
    GoalArea.growth: [
      'I am growing into the best version of myself.',
      'Every day I learn, I improve and I expand.',
      'I welcome challenges because they help me grow.',
    ],
    GoalArea.contribution: [
      'My life is a gift, and I share it generously.',
      'I make a difference in every life I touch.',
      'The more I give, the richer my life becomes.',
    ],
    GoalArea.health: [
      'I love my body and I care for it every day.',
      'I am strong, energetic and full of life.',
      'My daily choices nourish my body and mind.',
    ],
    GoalArea.career: [
      'I do work that matters, and I do it with excellence.',
      'I am focused, confident and ready for success.',
      'Great opportunities find me, and I act on them.',
    ],
    GoalArea.wealth: [
      'I earn, save and spend money wisely and joyfully.',
      'I am worthy of abundance, and I create it with integrity.',
      'Money flows to me as I create real value.',
    ],
    GoalArea.home: [
      'I live in a home filled with light, peace and love.',
      'My dream home has a place for me, and I am ready for it.',
      'I am creating a home where my loved ones feel happy.',
    ],
    GoalArea.car: [
      'I move forward in life with confidence and ease.',
      'I enjoy the rewards of my honest effort.',
      'I am in the driver’s seat of my life.',
    ],
    GoalArea.travel: [
      'The world is open to me, and I explore it with joy.',
      'I collect memories that light up my soul.',
      'I give myself permission to rest, travel and wonder.',
    ],
    GoalArea.relationship: [
      'My home is full of love, laughter and respect.',
      'I am a loving partner and a caring family member.',
      'My family and I grow closer with every passing day.',
    ],
    GoalArea.spiritual: [
      'I am calm, centred and at peace within.',
      'I breathe in peace and I breathe out worry.',
      'I am guided, supported and deeply grateful.',
    ],
    GoalArea.education: [
      'My mind is sharp, focused and eager to learn.',
      'I study with discipline and I succeed with confidence.',
      'Knowledge comes to me easily, and I use it well.',
    ],
    GoalArea.other: [
      'I believe in my dream, and I act on it every day.',
      'What I truly want is possible for me.',
      'I am the creator of the life I desire.',
    ],
  };
}

enum _Kind { verb, gerund, noun, quote }
