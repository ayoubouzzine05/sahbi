import 'dart:math' as math;

import 'prayer_times.dart';

/// A Hijri (Islamic) date.
class HijriDate {
  const HijriDate(this.year, this.month, this.day);
  final int year;
  final int month; // 1..12
  final int day; // 1..30

  @override
  bool operator ==(Object other) =>
      other is HijriDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;
  @override
  int get hashCode => Object.hash(year, month, day);
  @override
  String toString() => '$day/$month/$year';
}

/// Hijri dates on the phone (offline), the Moroccan way: a month starts the
/// day after the first evening when the new crescent can be seen somewhere
/// in Morocco (the Ministry of Habous uses real sightings across the
/// country, the south often sees it first).
///
/// "Can be seen" = Yallop's q (crescent width + height above the sun at the
/// best time, sunset + 4/9 of the lag) above [minQ] at one of [sites].
/// New moons: Meeus, "Astronomical Algorithms" ch. 49; moon and sun
/// positions: the Astronomical Almanac low-precision formulas.
/// Calibrated on 2026 Habous announcements: seen 18 Feb (q 0.81), 17 May
/// (0.69), 10 Nov (0.21); not seen 19 Jan (0.06), 19 Mar (−0.02),
/// 11 Oct (−0.30). A real sighting can still differ: Settings has an offset.
class Hijri {
  const Hijri._();

  static const minQ = 0.13;

  /// Rabat, Laâyoune, Dakhla.
  static const sites = [
    (34.0209, -6.8416),
    (27.1253, -13.1625),
    (23.6848, -15.9580),
  ];

  // Lunation of the new moon before 1 Ramadan 1447 (17 Feb 2026).
  static const _kRef = 323;
  static const _refMonthIndex = 1447 * 12 + 8; // 0-based (Ramadan = 8)

  static double _d2r(double d) => d * math.pi / 180;
  static double _r2d(double r) => r * 180 / math.pi;
  static double _jd(DateTime t) =>
      t.millisecondsSinceEpoch / 86400000 + 2440587.5;

  /// (right ascension, declination) of the sun and the moon, and the
  /// moon's horizontal parallax (degrees), at [t].
  static ({double sra, double sde, double mra, double mde, double pi}) _pos(
    DateTime t,
  ) {
    final jd = _jd(t);
    final tt = (jd - 2451545) / 36525;
    final d = tt * 36525;
    final g = _d2r(357.529 + 0.98560028 * d);
    final q = 280.459 + 0.98564736 * d;
    final ls = _d2r((q + 1.915 * math.sin(g) + 0.020 * math.sin(2 * g)) % 360);
    final e = _d2r(23.439 - 0.00000036 * d);
    double s(double a, double b) => math.sin(_d2r(a + b * tt));
    double c(double a, double b) => math.cos(_d2r(a + b * tt));
    final lm = _d2r(
      (218.32 +
              481267.881 * tt +
              6.29 * s(134.9, 477198.85) -
              1.27 * s(259.2, -413335.38) +
              0.66 * s(235.7, 890534.23) +
              0.21 * s(269.9, 954397.70) -
              0.19 * s(357.5, 35999.05) -
              0.11 * s(186.6, 966404.05)) %
          360,
    );
    final bm = _d2r(
      5.13 * s(93.3, 483202.03) +
          0.28 * s(228.2, 960400.87) -
          0.28 * s(318.3, 6003.18) -
          0.17 * s(217.6, -407332.20),
    );
    final pi =
        0.9508 +
        0.0518 * c(134.9, 477198.85) +
        0.0095 * c(259.2, -413335.38) +
        0.0078 * c(235.7, 890534.23) +
        0.0028 * c(269.9, 954397.70);
    (double, double) eq(double lam, double bet) => (
      math.atan2(
        math.sin(lam) * math.cos(e) - math.tan(bet) * math.sin(e),
        math.cos(lam),
      ),
      math.asin(
        math.sin(bet) * math.cos(e) +
            math.cos(bet) * math.sin(e) * math.sin(lam),
      ),
    );
    final (sra, sde) = eq(ls, 0);
    final (mra, mde) = eq(lm, bm);
    return (sra: sra, sde: sde, mra: mra, mde: mde, pi: pi);
  }

  static double _alt(double ra, double de, DateTime t, double lat, double lng) {
    final gmst = _d2r(
      (280.46061837 + 360.98564736629 * (_jd(t) - 2451545)) % 360,
    );
    final h = gmst + _d2r(lng) - ra;
    return math.asin(
      math.sin(_d2r(lat)) * math.sin(de) +
          math.cos(_d2r(lat)) * math.cos(de) * math.cos(h),
    );
  }

  /// Yallop's q for the evening of the UTC calendar day [day] at
  /// [lat] / [lng] (null when the moon sets before the sun).
  static double? yallopQ(DateTime day, double lat, double lng) {
    final sunset = PrayerTimes.compute(day, lat, lng).times[Prayer.maghrib]!
        .subtract(const Duration(minutes: PrayerTimes.maghribOffsetMin));
    // Moonset: first minute after sunset when the moon is below the horizon.
    var lag = -1;
    for (var m = 0; m <= 240; m += 2) {
      final t = sunset.add(Duration(minutes: m));
      final p = _pos(t);
      if (_alt(p.mra, p.mde, t, lat, lng) < _d2r(-0.833 + 0.27 - p.pi)) {
        lag = m;
        break;
      }
    }
    if (lag <= 0) return lag == 0 ? null : 99;
    final best = sunset.add(Duration(minutes: (lag * 4 / 9).round()));
    final p = _pos(best);
    final arcv = _r2d(
      _alt(p.mra, p.mde, best, lat, lng) - _alt(p.sra, p.sde, best, lat, lng),
    );
    final arcl = math.acos(
      (math.sin(p.sde) * math.sin(p.mde) +
              math.cos(p.sde) * math.cos(p.mde) * math.cos(p.sra - p.mra))
          .clamp(-1.0, 1.0),
    );
    final w = 0.27245 * p.pi * 60 * (1 - math.cos(arcl));
    return (arcv -
            (11.8371 - 6.3226 * w + 0.7319 * w * w - 0.1018 * w * w * w)) /
        10;
  }

  /// The crescent can be seen in Morocco on the evening of [day].
  static bool visible(DateTime day) {
    for (final (lat, lng) in sites) {
      final q = yallopQ(day, lat, lng);
      if (q != null && q >= minQ) return true;
    }
    return false;
  }

  /// Julian Ephemeris Day of new moon number [k] (k = 0 near 6 Jan 2000).
  static double newMoonJde(int k) {
    final t = k / 1236.85;
    final t2 = t * t, t3 = t2 * t, t4 = t3 * t;
    final jde =
        2451550.09766 +
        29.530588861 * k +
        0.00015437 * t2 -
        0.000000150 * t3 +
        0.00000000073 * t4;
    final e = 1 - 0.002516 * t - 0.0000074 * t2;
    final m = _d2r(2.5534 + 29.10535670 * k - 0.0000014 * t2 - 0.00000011 * t3);
    final mp = _d2r(
      201.5643 +
          385.81693528 * k +
          0.0107582 * t2 +
          0.00001238 * t3 -
          0.000000058 * t4,
    );
    final f = _d2r(
      160.7108 +
          390.67050284 * k -
          0.0016118 * t2 -
          0.00000227 * t3 +
          0.000000011 * t4,
    );
    final om = _d2r(
      124.7746 - 1.56375588 * k + 0.0020672 * t2 + 0.00000215 * t3,
    );
    double sn(double x) => math.sin(x);
    final c =
        -0.40720 * sn(mp) +
        0.17241 * e * sn(m) +
        0.01608 * sn(2 * mp) +
        0.01039 * sn(2 * f) +
        0.00739 * e * sn(mp - m) -
        0.00514 * e * sn(mp + m) +
        0.00208 * e * e * sn(2 * m) -
        0.00111 * sn(mp - 2 * f) -
        0.00057 * sn(mp + 2 * f) +
        0.00056 * e * sn(2 * mp + m) -
        0.00042 * sn(3 * mp) +
        0.00042 * e * sn(m + 2 * f) +
        0.00038 * e * sn(m - 2 * f) -
        0.00024 * e * sn(2 * mp - m) -
        0.00017 * sn(om) -
        0.00007 * sn(mp + 2 * m) +
        0.00004 * sn(2 * mp - 2 * f) +
        0.00004 * sn(3 * m) +
        0.00003 * sn(mp + m - 2 * f) +
        0.00003 * sn(2 * mp + 2 * f) -
        0.00003 * sn(mp + m + 2 * f) +
        0.00003 * sn(mp - m + 2 * f) -
        0.00002 * sn(mp - m - 2 * f) -
        0.00002 * sn(3 * mp + m) +
        0.00002 * sn(4 * mp);
    return jde + c;
  }

  /// New moon [k] as a UTC instant.
  static DateTime newMoon(int k) {
    final jd = newMoonJde(k);
    // JD 2440587.5 = 1970-01-01 00:00 UTC (TT − UTC ≈ 70 s, ignored).
    final ms = ((jd - 2440587.5) * 86400000).round();
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  static DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  static final Map<int, DateTime> _starts = {};

  /// First day (UTC calendar day) of the month that follows new moon [k]:
  /// the day after the first evening (after the new moon) with a visible
  /// crescent; never more than 30 days after the previous month.
  static DateTime monthStart(int k) => _starts[k] ??= () {
    final nm = newMoon(k);
    var d = _day(nm);
    for (var i = 0; i < 3; i++, d = d.add(const Duration(days: 1))) {
      final sunset = PrayerTimes.compute(
        d,
        sites.first.$1,
        sites.first.$2,
      ).times[Prayer.maghrib]!;
      if (sunset.isBefore(nm)) continue;
      if (visible(d)) return d.add(const Duration(days: 1));
    }
    return d;
  }();

  /// The Hijri date of the calendar day [g] in Morocco (+[offset] days).
  static HijriDate of(DateTime g, {int offset = 0}) {
    final day = DateTime.utc(
      g.year,
      g.month,
      g.day,
    ).add(Duration(days: offset)); // +1 = the Hijri date one day later
    // Approximate lunation, then step to the month that contains [day].
    var k =
        ((day.millisecondsSinceEpoch / 86400000 + 2440587.5 - 2451550.1) /
                29.530588861)
            .floor();
    while (monthStart(k).isAfter(day)) {
      k--;
    }
    while (!monthStart(k + 1).isAfter(day)) {
      k++;
    }
    final idx = _refMonthIndex + (k - _kRef);
    final d = day.difference(monthStart(k)).inDays + 1;
    return HijriDate(idx ~/ 12, idx % 12 + 1, d);
  }

  static const monthsAr = [
    '',
    'محرم',
    'صفر',
    'ربيع الأول',
    'ربيع الثاني',
    'جمادى الأولى',
    'جمادى الآخرة',
    'رجب',
    'شعبان',
    'رمضان',
    'شوال',
    'ذو القعدة',
    'ذو الحجة',
  ];
  static const monthsLatin = [
    '',
    'Mo7arram',
    'Safar',
    'Rabi3 l-awwal',
    'Rabi3 t-tani',
    'Jumada l-oula',
    'Jumada l-akhira',
    'Rajab',
    'Cha3ban',
    'Ramadan',
    'Chawwal',
    'Dou l-9a3da',
    'Dou l-7ijja',
  ];
  static const monthsEn = [
    '',
    'Muharram',
    'Safar',
    'Rabi al-Awwal',
    'Rabi al-Thani',
    'Jumada al-Ula',
    'Jumada al-Akhira',
    'Rajab',
    'Shaban',
    'Ramadan',
    'Shawwal',
    'Dhu al-Qadah',
    'Dhu al-Hijjah',
  ];
}
