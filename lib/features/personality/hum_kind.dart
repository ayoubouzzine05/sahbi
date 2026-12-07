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

/// What MIMO's voice says for each little sound (the user found the synth
/// "bips" too robotic: they want MIMO's real voice). Short Darija
/// vocalisations, synthesised once with MIMO's voice and kept on the phone;
/// the synth chirp is only the offline fallback.
const Map<HumKind, List<String>> humVoiceLines = {
  HumKind.content: ['مممم، مزيان', 'هممم، هاني'],
  HumKind.happy: ['هيهي! زوين!', 'ووهوو!'],
  HumKind.curious: ['همم؟ شنو هادا؟', 'أوه؟ شنو كاين؟'],
  HumKind.sleepy: ['آآه، جاني النعاس', 'هااااه، عييت شوية'],
  HumKind.sad: ['أووه، مسكين أنا', 'أوف…'],
  HumKind.surprised: ['أوه!', 'واو!'],
  HumKind.grumble: ['هممف!', 'أوف، خليني'],
};
