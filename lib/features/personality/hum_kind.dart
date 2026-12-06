/// MIMO's nonverbal sounds (roadmap step 3, idea 11: in Calm mode it hums
/// and chirps instead of talking, like EMO / Eilik). Made on the phone: no
/// server, no voice quota, instant.
enum HumKind {
  /// "mm-hm": short, warm, two notes.
  content,

  /// Rising chirps.
  happy,

  /// "hm?" rising question.
  curious,

  /// Long falling sigh.
  sleepy,

  /// Falling minor "ohh".
  sad,

  /// Quick up-sweep "oh!".
  surprised,

  /// Low grumble "hmph".
  grumble,
}
