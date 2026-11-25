import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n.dart';
import 'snapshot_providers.dart';

/// Where the Nairobi Securities Exchange is in its week, in Nairobi time.
///
/// One calendar for the whole app. Today reads it for the closed state, the
/// ticker and the weekend card; the stocks screens read it for the session
/// strip. Everything derives from three facts: NSE hours (9:00 to 15:00, Monday
/// to Friday), the 19:00 board our price scraper reads, and the confirmed rows
/// of `market.holidays` in remote config.
///
/// Expected (unconfirmed) holidays are deliberately ignored here. Idd dates
/// move with the moon sighting, so a day only closes once the admin marks it
/// gazetted.
enum MarketPhase {
  /// A business day before 9:00.
  preopen,

  /// A business day, 9:00 to 15:00.
  trading,

  /// A business day, 15:00 to 19:00: closed, today's board not yet read.
  settling,

  /// A business day after 19:00: closed, today's board read.
  evening,

  /// Saturday or Sunday.
  weekend,

  /// A confirmed public holiday on a weekday.
  holiday,
}

/// NSE hours as minutes after midnight, Nairobi time.
const _openMin = 9 * 60;
const _closeMin = 15 * 60;
const _boardMin = 19 * 60;

/// Kenya keeps East Africa Time all year, so a fixed offset is exact.
const _eat = Duration(hours: 3);

/// Nairobi wall-clock time. The returned value is flagged UTC on purpose: its
/// fields are the Nairobi date and time, and no device time zone can shift it.
DateTime nairobiNow() => DateTime.now().toUtc().add(_eat);

DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);

const _shortDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _shortMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "Fri".
String shortDay(DateTime d) => _shortDays[d.weekday - 1];

/// "Fri 16 Oct".
String dayMonth(DateTime d) =>
    '${shortDay(d)} ${d.day} ${_shortMonths[d.month - 1]}';

/// A snapshot of the market calendar at one moment.
class MarketSession {
  const MarketSession({
    required this.phase,
    required this.now,
    required this.nextOpen,
    required this.lastSessionDay,
    required this.afterClosure,
    required this.closedDays,
    this.holidayName,
  });

  final MarketPhase phase;

  /// Nairobi wall clock (see [nairobiNow]).
  final DateTime now;

  /// The next 9:00 open strictly after [now].
  final DateTime nextOpen;

  /// The most recent business day whose session has closed. Fund rates and
  /// the ticker's "close" tag refer to this day.
  final DateTime lastSessionDay;

  /// The previous calendar day was not a business day (a weekend or holiday
  /// just ended). Drives the Monday-morning countdown on Today.
  final bool afterClosure;

  /// Every day of the current closure, start to end, when today is closed.
  /// Saturday and Sunday give two; a Friday holiday before them gives three.
  final List<DateTime> closedDays;

  /// Today's confirmed holiday, including one that falls on a weekend.
  final String? holidayName;

  /// Today shows its closed state: a weekend or a weekday holiday.
  bool get todayClosed =>
      phase == MarketPhase.weekend || phase == MarketPhase.holiday;

  /// Today counts down to the open: before 9:00 straight after a closure.
  bool get countdown => phase == MarketPhase.preopen && afterClosure;

  bool get trading => phase == MarketPhase.trading;

  Duration get untilOpen => nextOpen.difference(now);

  /// Minute resolution of the countdown, so the session only changes once a
  /// minute while counting down and not at all otherwise.
  int get _countdownKey => countdown ? untilOpen.inMinutes : -1;

  @override
  bool operator ==(Object other) =>
      other is MarketSession &&
      other.phase == phase &&
      other.nextOpen == nextOpen &&
      other.lastSessionDay == lastSessionDay &&
      other.afterClosure == afterClosure &&
      other.closedDays.length == closedDays.length &&
      other.holidayName == holidayName &&
      other._countdownKey == _countdownKey;

  @override
  int get hashCode => Object.hash(
    phase,
    nextOpen,
    lastSessionDay,
    afterClosure,
    closedDays.length,
    holidayName,
    _countdownKey,
  );

  /// Builds the session for [now] (Nairobi wall clock) against the confirmed
  /// holidays, keyed by UTC midnight of each date.
  factory MarketSession.at(DateTime now, Map<DateTime, String> holidays) {
    final today = _day(now);
    bool business(DateTime d) =>
        d.weekday <= DateTime.friday && !holidays.containsKey(_day(d));

    final minutes = now.hour * 60 + now.minute;
    final MarketPhase phase;
    if (!business(today)) {
      phase = today.weekday > DateTime.friday
          ? MarketPhase.weekend
          : MarketPhase.holiday;
    } else if (minutes < _openMin) {
      phase = MarketPhase.preopen;
    } else if (minutes < _closeMin) {
      phase = MarketPhase.trading;
    } else if (minutes < _boardMin) {
      phase = MarketPhase.settling;
    } else {
      phase = MarketPhase.evening;
    }

    // Next open: the first business day whose 9:00 is still ahead. Three
    // weeks is far beyond any real closure and keeps a bad config finite.
    var nextOpen = today.add(const Duration(days: 21, hours: 9));
    for (var i = 0; i < 21; i++) {
      final d = today.add(Duration(days: i));
      final open = d.add(const Duration(minutes: _openMin));
      if (business(d) && open.isAfter(now)) {
        nextOpen = open;
        break;
      }
    }

    var last = today;
    if (!(business(today) && minutes >= _closeMin)) {
      last = today.subtract(const Duration(days: 1));
      for (var i = 0; i < 21 && !business(last); i++) {
        last = last.subtract(const Duration(days: 1));
      }
    }

    final closed = <DateTime>[];
    if (!business(today)) {
      var start = today;
      for (var i = 0; i < 21; i++) {
        final prev = start.subtract(const Duration(days: 1));
        if (business(prev)) break;
        start = prev;
      }
      for (var d = start; !business(d) && closed.length < 21;) {
        closed.add(d);
        d = d.add(const Duration(days: 1));
      }
    }

    return MarketSession(
      phase: phase,
      now: now,
      nextOpen: nextOpen,
      lastSessionDay: last,
      afterClosure: !business(today.subtract(const Duration(days: 1))),
      closedDays: closed,
      holidayName: holidays[today],
    );
  }

  /// "Opens Mon 9:00", "Opens 9:00 tomorrow", "Opens 9:00", or the
  /// countdown "Opens in 1h 20m" before a post-closure open.
  String opensLabel() {
    if (countdown) {
      final m = untilOpen.inMinutes + 1;
      final v = m >= 60 ? '${m ~/ 60}h ${m % 60}m' : '${m}m';
      return t('market.opensIn', {'v': v});
    }
    final days = _day(nextOpen).difference(_day(now)).inDays;
    if (days == 0) return t('market.opensToday');
    if (days == 1) return t('market.opensTomorrow');
    return t('market.opensOn', {'day': shortDay(nextOpen)});
  }
}

/// Nairobi wall clock, refreshed every 30 seconds so phases turn over (9:00,
/// 15:00, 19:00, midnight) while the app stays open.
class NairobiClock extends Notifier<DateTime> {
  @override
  DateTime build() {
    final timer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => state = nairobiNow(),
    );
    ref.onDispose(timer.cancel);
    return nairobiNow();
  }
}

final nairobiClockProvider = NotifierProvider<NairobiClock, DateTime>(
  NairobiClock.new,
);

/// Confirmed holidays from `market.holidays`, keyed by UTC midnight.
final marketHolidaysProvider = Provider<Map<DateTime, String>>((ref) {
  final out = <DateTime, String>{};
  for (final h in ref.watch(remoteConfigProvider).marketHolidays()) {
    if (h.confirmed) out[h.date] = h.name;
  }
  return out;
});

/// The market calendar now. Equal sessions do not notify, so watchers rebuild
/// on a phase change (or once a minute during a countdown), not every tick.
final marketSessionProvider = Provider<MarketSession>(
  (ref) => MarketSession.at(
    ref.watch(nairobiClockProvider),
    ref.watch(marketHolidaysProvider),
  ),
);

/// The session date the published stock prices belong to: the latest
/// `price_as_of` across priced counters. Null when no counter has a price.
final stockBoardDateProvider = Provider<DateTime?>((ref) {
  DateTime? best;
  for (final s in ref.watch(stocksProvider)) {
    final raw = s.priceAsOf;
    if (!s.hasPrice || raw == null) continue;
    final d = DateTime.tryParse(raw);
    if (d == null) continue;
    final day = DateTime.utc(d.year, d.month, d.day);
    if (best == null || day.isAfter(best)) best = day;
  }
  return best;
});
