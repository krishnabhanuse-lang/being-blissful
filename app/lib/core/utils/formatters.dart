import 'package:intl/intl.dart';

abstract final class Fmt {
  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
  static String inr(num v) => _inr.format(v);

  static String dayMonth(DateTime d) => DateFormat('d MMM').format(d.toLocal());
  static String monthShort(DateTime d) => DateFormat('MMM').format(d.toLocal()).toUpperCase();
  static String day(DateTime d) => DateFormat('d').format(d.toLocal());
  static String time(DateTime d) => DateFormat('h:mm a').format(d.toLocal());
  static String weekdayTime(DateTime d) => DateFormat('EEE, d MMM · h:mm a').format(d.toLocal());

  /// "just now", "5m", "3h", "2d", or a date.
  static String ago(DateTime d, {DateTime? now}) {
    final diff = (now ?? DateTime.now()).difference(d);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return dayMonth(d);
  }

  static String greeting(DateTime now) {
    final h = now.hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }
}
