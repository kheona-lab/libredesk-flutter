import 'package:flutter/foundation.dart';

import 'json.dart';

/// Opening hours set in Libredesk (Admin → Business hours).
@immutable
class LibredeskBusinessHours {
  /// Creates opening hours.
  const LibredeskBusinessHours({
    required this.id,
    this.name = '',
    this.alwaysOpen = false,
    this.days = const {},
    this.holidays = const {},
  });

  /// Reads one entry of `business_hours`.
  factory LibredeskBusinessHours.fromJson(Map<String, Object?> json) {
    final hours = json.object('hours');
    return LibredeskBusinessHours(
      id: json.integer('id'),
      name: json.string('name'),
      alwaysOpen: json.boolean('is_always_open'),
      days: {
        for (final (index, name) in _weekdays.indexed)
          if (hours[name] case final Json day)
            if (_minutes(day.string('open')) case final open?)
              if (_minutes(day.string('close')) case final close?)
                index + 1: (open: open, close: close),
      },
      holidays: {
        for (final item
            in json['holidays'] is List<Object?>
                ? (json['holidays']! as List<Object?>).whereType<Json>()
                : const <Json>[])
          if (item.string('date').isNotEmpty) item.string('date'),
      },
    );
  }

  static const _weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  /// `HH:mm` as minutes since midnight, or null.
  static int? _minutes(String value) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value.trim());
    if (match == null) return null;
    final hours = int.parse(match[1]!);
    final minutes = int.parse(match[2]!);
    if (hours > 24 || minutes > 59) return null;
    return hours * 60 + minutes;
  }

  /// Its id.
  final int id;

  /// Its name.
  final String name;

  /// Open at every hour.
  final bool alwaysOpen;

  /// Opening and closing times, in minutes since midnight, by
  /// [DateTime.weekday]. A missing day is closed.
  final Map<int, ({int open, int close})> days;

  /// Closed days, as `yyyy-mm-dd`.
  final Set<String> holidays;

  /// Whether support is open at [now], for a business whose clock is
  /// [utcOffsetMinutes] ahead of UTC. Closing time counts as open.
  bool isOpen(DateTime now, {int utcOffsetMinutes = 0}) {
    if (alwaysOpen) return true;
    final local = _local(now, utcOffsetMinutes);
    if (holidays.contains(_date(local))) return false;
    final day = days[local.weekday];
    if (day == null || day.open == day.close) return false;
    final minute = local.hour * 60 + local.minute;
    return minute >= day.open && minute <= day.close;
  }

  /// When support opens next, as a UTC time, looking two weeks ahead; [now]
  /// when it is open, null when nothing opens in that time.
  DateTime? nextOpening(DateTime now, {int utcOffsetMinutes = 0}) {
    if (alwaysOpen) return now.toUtc();
    final local = _local(now, utcOffsetMinutes);
    final minute = local.hour * 60 + local.minute;
    for (var ahead = 0; ahead < 14; ahead++) {
      final date = DateTime.utc(local.year, local.month, local.day + ahead);
      if (holidays.contains(_date(date))) continue;
      final day = days[date.weekday];
      if (day == null || day.open == day.close) continue;
      if (ahead == 0) {
        if (minute >= day.open && minute < day.close) return now.toUtc();
        if (minute >= day.open) continue;
      }
      return date
          .add(Duration(minutes: day.open))
          .subtract(Duration(minutes: utcOffsetMinutes));
    }
    return null;
  }

  /// The business's own clock, as a UTC [DateTime] holding its wall time.
  static DateTime _local(DateTime now, int offset) =>
      now.toUtc().add(Duration(minutes: offset));

  static String _date(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}

/// Whether support is open, for the messenger's header.
@immutable
class LibredeskOfficeStatus {
  /// Creates a status.
  const LibredeskOfficeStatus({required this.isOpen, this.nextOpening});

  /// Open now.
  final bool isOpen;

  /// When closed, when it opens next (UTC); null when not within two weeks.
  final DateTime? nextOpening;
}
