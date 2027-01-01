import '../core/dates.dart';
import 'task.dart';

/// What could be understood from a line like
/// "Gym tomorrow 6pm for 45 min every week @gym".
class QuickAdd {
  const QuickAdd({
    required this.title,
    this.date,
    this.startMinutes,
    this.durationMinutes,
    this.repeat = RepeatRule.none,
    this.placeName,
  });

  final String title;
  final DateTime? date;
  final int? startMinutes;
  final int? durationMinutes;
  final RepeatRule repeat;

  /// Text after "@", to be matched against saved places by the caller.
  final String? placeName;

  bool get hasDetails =>
      date != null ||
      startMinutes != null ||
      durationMinutes != null ||
      repeat != RepeatRule.none ||
      placeName != null;
}

const _weekdays = {
  'mon': 1,
  'monday': 1,
  'tue': 2,
  'tues': 2,
  'tuesday': 2,
  'wed': 3,
  'wednesday': 3,
  'thu': 4,
  'thur': 4,
  'thurs': 4,
  'thursday': 4,
  'fri': 5,
  'friday': 5,
  'sat': 6,
  'saturday': 6,
  'sun': 7,
  'sunday': 7,
};

const _months = {
  'jan': 1,
  'january': 1,
  'feb': 2,
  'february': 2,
  'mar': 3,
  'march': 3,
  'apr': 4,
  'april': 4,
  'may': 5,
  'jun': 6,
  'june': 6,
  'jul': 7,
  'july': 7,
  'aug': 8,
  'august': 8,
  'sep': 9,
  'sept': 9,
  'september': 9,
  'oct': 10,
  'october': 10,
  'nov': 11,
  'november': 11,
  'dec': 12,
  'december': 12,
};

final _weekdayPattern = _weekdays.keys.toList()
  ..sort((a, b) => b.length.compareTo(a.length));
final _monthPattern = _months.keys.toList()
  ..sort((a, b) => b.length.compareTo(a.length));

/// Parses natural-language input into a [QuickAdd]. Anything it does not
/// recognise stays in the title, so it never loses what the user typed.
QuickAdd parseQuickAdd(String input, {DateTime? now}) {
  final today = dateOnly(now ?? DateTime.now());
  var text = ' ${input.trim()} ';
  DateTime? date;
  int? start;
  int? duration;
  var repeat = RepeatRule.none;
  String? place;
  var tonight = false;

  RegExp rx(String pattern) => RegExp(pattern, caseSensitive: false);

  /// Runs [pattern]; on a match, removes it from the text and calls [onMatch].
  /// [onMatch] returns false to reject the match and leave the text alone.
  void take(String pattern, bool Function(RegExpMatch m) onMatch) {
    final m = rx(pattern).firstMatch(text);
    if (m == null) return;
    if (onMatch(m)) {
      text = '${text.substring(0, m.start)} ${text.substring(m.end)}';
    }
  }

  final wd = _weekdayPattern.join('|');
  final mo = _monthPattern.join('|');

  DateTime nextWeekday(int weekday, {bool strictlyNextWeek = false}) {
    var delta = (weekday - today.weekday) % 7;
    if (strictlyNextWeek && delta == 0) delta = 7;
    return addDays(today, delta);
  }

  take(r'(?<=\s)@([\w][\w\-]*)', (m) {
    place = m[1];
    return true;
  });

  take(
    r'\bfor\s+(\d+(?:\.\d+)?)\s*(minutes|minute|mins|min|m|hours|hour|hrs|hr|h)\b',
    (m) {
      final n = double.parse(m[1]!);
      final isHours = m[2]!.toLowerCase().startsWith('h');
      duration = (isHours ? n * 60 : n).round();
      return duration! > 0;
    },
  );

  take('\\bevery\\s+($wd)\\b', (m) {
    repeat = RepeatRule.weekly;
    date = nextWeekday(_weekdays[m[1]!.toLowerCase()]!);
    return true;
  });
  take(r'\b(every\s+weekday|weekdays)\b', (m) {
    repeat = RepeatRule.weekdays;
    return true;
  });
  take(r'\b(every\s*day|daily)\b', (m) {
    repeat = RepeatRule.daily;
    return true;
  });
  take(r'\b(every\s+week|weekly)\b', (m) {
    repeat = RepeatRule.weekly;
    return true;
  });
  take(r'\b(every\s+month|monthly)\b', (m) {
    repeat = RepeatRule.monthly;
    return true;
  });

  take(r'\b(today|tonight|tomorrow|tmrw|tmr)\b', (m) {
    final word = m[1]!.toLowerCase();
    tonight = word == 'tonight';
    date = word.startsWith('t') && word != 'today' && word != 'tonight'
        ? addDays(today, 1)
        : today;
    return true;
  });
  take(r'\bin\s+(\d+)\s+(days?|weeks?)\b', (m) {
    final n = int.parse(m[1]!);
    date = addDays(today, m[2]!.toLowerCase().startsWith('w') ? n * 7 : n);
    return true;
  });
  take('\\b(?:on\\s+)?(\\d{1,2})(?:st|nd|rd|th)?\\s+($mo)\\b', (m) {
    final d = _resolveDate(
      today,
      _months[m[2]!.toLowerCase()]!,
      int.parse(m[1]!),
    );
    if (d == null) return false;
    date = d;
    return true;
  });
  take('\\b(?:on\\s+)?($mo)\\s+(\\d{1,2})(?:st|nd|rd|th)?\\b', (m) {
    final d = _resolveDate(
      today,
      _months[m[1]!.toLowerCase()]!,
      int.parse(m[2]!),
    );
    if (d == null) return false;
    date = d;
    return true;
  });
  take('\\b(?:(on|next)\\s+)?($wd)\\b', (m) {
    if (date != null) return false;
    date = nextWeekday(
      _weekdays[m[2]!.toLowerCase()]!,
      strictlyNextWeek: m[1]?.toLowerCase() == 'next',
    );
    return true;
  });

  take(r'\b(?:at\s+)?(\d{1,2})(?:[:.](\d{2}))?\s*(am|pm)\b', (m) {
    var h = int.parse(m[1]!);
    final min = int.tryParse(m[2] ?? '') ?? 0;
    if (h < 1 || h > 12 || min > 59) return false;
    final pm = m[3]!.toLowerCase() == 'pm';
    if (h == 12) h = 0;
    start = (pm ? h + 12 : h) * 60 + min;
    return true;
  });
  take(r'\b(?:at\s+)?(\d{1,2}):(\d{2})\b', (m) {
    if (start != null) return false;
    final h = int.parse(m[1]!), min = int.parse(m[2]!);
    if (h > 23 || min > 59) return false;
    start = h * 60 + min;
    return true;
  });
  take(r'\bat\s+(\d{1,2})\b', (m) {
    if (start != null) return false;
    final h = int.parse(m[1]!);
    if (h > 23) return false;
    // A bare "at 5" almost always means the afternoon.
    start = (h >= 1 && h <= 7 ? h + 12 : h) * 60;
    return true;
  });
  take(r'\b(?:at\s+)?(noon|midnight)\b', (m) {
    if (start != null) return false;
    start = m[1]!.toLowerCase() == 'noon' ? 12 * 60 : 0;
    return true;
  });

  if (tonight && start == null) start = 20 * 60;
  if (date == null && (start != null || repeat != RepeatRule.none)) {
    date = today;
  }

  final title = text
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceAll(RegExp(r'\s+(at|on|by)$', caseSensitive: false), '')
      .trim();

  return QuickAdd(
    title: title,
    date: date,
    startMinutes: start,
    durationMinutes: duration,
    repeat: repeat,
    placeName: place,
  );
}

/// The next occurrence of day/month on or after [today]; null if invalid.
DateTime? _resolveDate(DateTime today, int month, int day) {
  if (day < 1 || day > 31) return null;
  for (final year in [today.year, today.year + 1]) {
    final d = DateTime(year, month, day);
    if (d.month != month) return null;
    if (!d.isBefore(today)) return d;
  }
  return null;
}
