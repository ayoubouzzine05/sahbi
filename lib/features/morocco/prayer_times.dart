import 'dart:math' as math;

/// The five prayers (+ sunrise, which is not a prayer).
enum Prayer { fajr, sunrise, dhuhr, asr, maghrib, isha }

/// One day's times (UTC instants; show them with `.toLocal()`).
class PrayerDay {
  const PrayerDay(this.times);
  final Map<Prayer, DateTime> times;
  DateTime operator [](Prayer p) => times[p]!;
}

/// Prayer times computed on the phone (works offline), Moroccan Ministry of
/// Habous method as used by aladhan.com "Morocco" (id 21): Fajr 19°,
/// Isha 17°, Asr shadow ×1, Dhuhr +5 min, Maghrib = sunset +5 min.
/// Astronomy from praytimes.org (Hamid Zarrabi-Zadeh, public algorithm).
/// The official Habous timetable can differ by a minute or two.
class PrayerTimes {
  const PrayerTimes._();

  static const fajrAngle = 19.0;
  static const ishaAngle = 17.0;
  static const dhuhrOffsetMin = 5;
  static const maghribOffsetMin = 5;

  static double _d2r(double d) => d * math.pi / 180;
  static double _r2d(double r) => r * 180 / math.pi;
  static double _fix(double a, double b) {
    final r = a - b * (a / b).floorToDouble();
    return r < 0 ? r + b : r;
  }

  static double _julian(int y, int m, int d) {
    if (m <= 2) {
      y -= 1;
      m += 12;
    }
    final a = (y / 100).floor();
    final b = 2 - a + (a / 4).floor();
    return (365.25 * (y + 4716)).floorToDouble() +
        (30.6001 * (m + 1)).floorToDouble() +
        d +
        b -
        1524.5;
  }

  /// (declination in degrees, equation of time in hours).
  static (double, double) _sun(double jd) {
    final d = jd - 2451545.0;
    final g = _fix(357.529 + 0.98560028 * d, 360);
    final q = _fix(280.459 + 0.98564736 * d, 360);
    final l = _fix(
      q + 1.915 * math.sin(_d2r(g)) + 0.020 * math.sin(_d2r(2 * g)),
      360,
    );
    final e = 23.439 - 0.00000036 * d;
    final ra =
        _r2d(
          math.atan2(math.cos(_d2r(e)) * math.sin(_d2r(l)), math.cos(_d2r(l))),
        ) /
        15;
    final eqt = q / 15 - _fix(ra, 24);
    final decl = _r2d(math.asin(math.sin(_d2r(e)) * math.sin(_d2r(l))));
    return (decl, eqt);
  }

  /// Times for the calendar day [date] (its year / month / day) at
  /// [lat] / [lng].
  static PrayerDay compute(DateTime date, double lat, double lng) {
    final jDate = _julian(date.year, date.month, date.day) - lng / (15 * 24);

    double midDay(double t) {
      final (_, eqt) = _sun(jDate + t);
      return _fix(12 - eqt, 24);
    }

    double angleTime(double angle, double t, {required bool before}) {
      final (decl, _) = _sun(jDate + t);
      final noon = midDay(t);
      final c =
          (-math.sin(_d2r(angle)) -
              math.sin(_d2r(decl)) * math.sin(_d2r(lat))) /
          (math.cos(_d2r(decl)) * math.cos(_d2r(lat)));
      final h = _r2d(math.acos(c.clamp(-1.0, 1.0))) / 15;
      return noon + (before ? -h : h);
    }

    double asrTime(double t) {
      final (decl, _) = _sun(jDate + t);
      final a = -_r2d(math.atan(1 / (1 + math.tan(_d2r((lat - decl).abs())))));
      return angleTime(a, t, before: false);
    }

    // Two passes: first guess, then refined at each time's own moment.
    var t = <Prayer, double>{
      Prayer.fajr: 5,
      Prayer.sunrise: 6,
      Prayer.dhuhr: 12,
      Prayer.asr: 13,
      Prayer.maghrib: 18,
      Prayer.isha: 18,
    };
    for (var pass = 0; pass < 2; pass++) {
      final p = {for (final e in t.entries) e.key: e.value / 24};
      t = {
        Prayer.fajr: angleTime(fajrAngle, p[Prayer.fajr]!, before: true),
        Prayer.sunrise: angleTime(0.833, p[Prayer.sunrise]!, before: true),
        Prayer.dhuhr: midDay(p[Prayer.dhuhr]!),
        Prayer.asr: asrTime(p[Prayer.asr]!),
        Prayer.maghrib: angleTime(0.833, p[Prayer.maghrib]!, before: false),
        Prayer.isha: angleTime(ishaAngle, p[Prayer.isha]!, before: false),
      };
    }
    final base = DateTime.utc(date.year, date.month, date.day);
    DateTime at(double hoursLocalSolar, int plusMin) {
      // Solar-mean hours at the meridian → UTC.
      final utcHours = hoursLocalSolar - lng / 15;
      final ms = ((utcHours * 60 + plusMin) * 60000).round();
      // Round to the minute, like the printed timetables.
      final m = (ms / 60000).round();
      return base.add(Duration(minutes: m));
    }

    return PrayerDay({
      Prayer.fajr: at(t[Prayer.fajr]!, 0),
      Prayer.sunrise: at(t[Prayer.sunrise]!, 0),
      Prayer.dhuhr: at(t[Prayer.dhuhr]!, dhuhrOffsetMin),
      Prayer.asr: at(t[Prayer.asr]!, 0),
      Prayer.maghrib: at(t[Prayer.maghrib]!, maghribOffsetMin),
      Prayer.isha: at(t[Prayer.isha]!, 0),
    });
  }
}
