/// Built-in pictures. They are drawn by the app, so they work offline and
/// carry no photo licence.
enum BoardScene {
  sunrise('Sunrise'),
  lighthouse('Lighthouse'),
  balloons('Hot-air balloons'),
  summit('Mountain summit'),
  hearts('Hearts'),
  sprout('New growth'),
  lanterns('Sky lanterns'),
  meditation('Meditation'),
  skyline('City skyline'),
  wealth('Wealth'),
  home('Dream home'),
  car('Open road'),
  beach('Beach'),
  lotus('Lotus'),
  books('Books');

  const BoardScene(this.label);
  final String label;

  static BoardScene? tryParse(Object? v) => values.where((s) => s.name == v).firstOrNull;

  static const _keywords = <BoardScene, List<String>>{
    home: ['home', 'house', 'flat', 'apartment', 'villa', 'bungalow', 'bhk'],
    car: ['car', 'drive', 'bike', 'suv', 'vehicle', 'scooter', 'motorcycle'],
    beach: ['travel', 'trip', 'beach', 'goa', 'bali', 'maldives', 'holiday', 'vacation', 'visit', 'tour', 'fly', 'abroad'],
    meditation: ['meditate', 'meditation', 'yoga', 'weight', 'fit', 'fitness', 'gym', 'health', 'healthy', 'kg', 'run', 'marathon'],
    books: ['book', 'books', 'exam', 'degree', 'study', 'read', 'course', 'certification', 'college', 'university', 'phd'],
    wealth: ['money', 'income', 'earn', 'save', 'savings', 'lakh', 'lakhs', 'crore', 'crores', 'invest', 'debt', 'loan', 'fund', 'salary', 'wealth'],
    skyline: ['business', 'company', 'office', 'job', 'promotion', 'career', 'clients', 'startup'],
    hearts: ['family', 'marriage', 'marry', 'wedding', 'partner', 'husband', 'wife', 'love', 'children', 'parents', 'baby'],
    lanterns: ['donate', 'charity', 'ngo', 'volunteer', 'sponsor'],
    summit: ['stage', 'award', 'win', 'trek', 'climb', 'champion', 'speaker'],
    lotus: ['peace', 'spiritual', 'temple', 'pray', 'gratitude'],
  };

  /// The picture that best matches the goal's own words, else [fallback].
  static BoardScene forGoal(String title, BoardScene fallback) {
    final words = title.toLowerCase().split(RegExp(r'[^a-z]+')).toSet();
    var best = fallback;
    var bestHits = 0;
    for (final e in _keywords.entries) {
      final hits = e.value.where(words.contains).length;
      if (hits > bestHits || (hits == bestHits && hits > 0 && e.key == fallback)) {
        best = e.key;
        bestHits = hits;
      }
    }
    return best;
  }
}
