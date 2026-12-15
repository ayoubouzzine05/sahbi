# Status (2026-11-16)

DONE = implemented and verified by commands run here. PARTIAL = part done. NOT DONE = missing. NOT VERIFIED = written but could not be run here; the reason is given.

## Verification runs (real output observed)

| Command | Result |
|---|---|
| `flutter pub get`, `flutter gen-l10n` | OK |
| `dart format --set-exit-if-changed lib test integration_test` | clean |
| `flutter analyze` | **No issues found** |
| Follow-up 3 (local, this sandbox) | `flutter analyze` clean, format clean, unit **251/251** (before photo mode), `chat_controller_test` 30/30 (with photo mode), robot_face + search_sources 10/10, golden 13/13. `app_shell_test`: the Dart compiler crashed (out of RAM) locally; it **passed in GitHub Actions** (Android run 44418906637, "Unit, widget and golden tests" step). A later full unit run stalled here and was stopped at 20 min; CI is the reference |
| Backend follow-up 3 | `npm run lint`, `npm run typecheck`, `npm run build` OK, **87/87** tests |
| `flutter test` (unit + widget + golden), M0–M8 | **258 passed, 0 failed** (full run with `--concurrency=1`; default concurrency can stall this 2-CPU sandbox while loading, but each folder passes) |
| Note | One full `flutter test` run stalled while *loading* test files (stuck at `loading robot_face_test.dart`) and was stopped at 900 s. Each file then passed on its own, and the next full run passed in 19 s. Not reproduced; recorded for transparency |
| `cd backend && npm ci && npm run lint && npm test && npm run build` | OK. **73 tests passed**, eslint + tsc (src and tests) clean, `npm audit --omit=dev`: 0 vulnerabilities |
| CI smoke step from `backend.yml`, replayed locally | `grep '"llm":{"configured":false'` matches the real health JSON; unauthenticated `/v1/chat` → 401. OK |
| Backend runtime smoke (`node dist/index.js`, no keys) | `GET /v1/health` 200 with every service `configured:false` except weather; `POST /v1/auth/anonymous` returned a 94-char token; `POST /v1/chat` → **503 not_configured**; without a token → **401** |
| Live weather through the backend | `/v1/weather?city=Casa` → 502 `upstream_error`. Geocoding answered 200, but `api.open-meteo.com` timed out from the sandbox (curl also timed out). **NOT VERIFIED** live |
| `flutter build apk --debug` | Failed in this sandbox (RAM, see below). **Built successfully in GitHub Actions**, run 44157728254 (commit `d7353e7`) |
| `flutter build apk --release` | **Built in GitHub Actions** (same run): `sahbi-universal.apk` 62,132,059 bytes and `sahbi-arm64.apk` (`--split-per-abi`, arm64) 23,212,833 bytes. **DEBUG-SIGNED** (no keystore secrets). Published at `github.com/ayoubouzzine05/sahbi/releases/tag/latest`. arm64 sha256 `f75d8076…5b6862` |
| `flutter test integration_test` | **PASSED** on an Android API 34 x86_64 emulator in GitHub Actions (same run, `integration-test` job) |
| CI: format, analyze, all unit/widget/golden tests on GitHub (Ubuntu, Flutter stable) | **PASSED**. The Linux-generated goldens also match on the CI runner |
| `docker build backend` | No Docker in the sandbox; **built successfully in GitHub Actions** (Backend run 44159622121) |

### APK build attempts (2 GB RAM, no swap)

1. Gradle daemon crashed while auto-installing NDK 28.2 (`Gradle build daemon disappeared unexpectedly`). The sandbox froze.
2. The NDK was pre-installed with sdkmanager. Gradle got to configuration and printed a **real error: `permission_handler_android` requires compileSdk 37**. **Fixed** (`compileSdk = 37`). A memory watchdog then stopped it.
3. With smaller JVM settings it reached `:audio_service:compileDebugJavaWithJavac` and failed with `Metaspace`.
4. Rebalanced the heap; it compiled most plugin modules (126 s) and was stopped by the watchdog. An orphaned Dart `frontend_server` (**1.3 GB RSS**) was found afterwards.
5. Gradle plus `frontend_server` together exhausted RAM (MemAvailable about 38 MB for about 50 min). Stopped.

Conclusion: the build needs a machine with more memory. It was then built on the GitHub Actions runner. The first CI run built the debug APK, but the release build failed in `:url_launcher_android:lintVitalAnalyzeRelease`: AGP's lint crashed with `NoSuchMethodError: List.removeLast()`, a JDK 21 API, on JDK 17. Fixed by running CI on JDK 21 (bytecode target stays 17). The second run passed everything.

Still **not verified on a real phone**: microphone and voice, SAF file picking, output switcher, notification and foreground service, and the face on real hardware. The Kotlin platform channel now **compiles** (APK built), but its behaviour is untested.

## Requirements

| # | Requirement (spec §) | Status | Evidence |
|---|---|---|---|
| 1 | Environment inspected, docs/ENVIRONMENT.md (§1) | DONE | docs/ENVIRONMENT.md |
| 2 | No unverified claims; STATUS with NOT VERIFIED (§1) | DONE | this file |
| 3 | "Service not configured" states, labelled offline replies (§1.4) | DONE | chat_controller_test (5 offline reasons), app_shell_test, backend 503 smoke |
| 4 | Packages via `flutter pub add`; versions from docs (§1.6) | DONE | pubspec.lock, DEPENDENCIES.md |
| 5 | Flutter, Android only, minSdk 26, Riverpod, go_router, ARB ar/fr/en (§2) | DONE | `android/app/build.gradle.kts`, `lib/app.dart`, `lib/l10n` |
| 6 | Feature-first folders incl. search (§2) | DONE | `lib/features/{face,personality,voice,brain,search,music,chat,memory,settings,robot_link}` |
| 7 | Interfaces LlmProvider, SearchProvider, SttProvider, TtsProvider, MusicProvider, RobotTransport (§2) | DONE | FEATURES.md "Interfaces" (MusicProvider = `MusicEngine`) |
| 8 | docs/DEPENDENCIES.md with licences (§2) | DONE | docs/DEPENDENCIES.md |
| 9 | Visual design, zellige patterns, original assets (§3) | DONE | goldens, ASSETS_LICENSES.md |
| 10 | Face with blink, gaze, touch-follow, breathing; 10 emotions (§3) | DONE (host) / NOT VERIFIED on device | robot_face_test, goldens, personality_test |
| 11 | Mouth sync documented as approximate (§3) | DONE | FEATURES.md, ROBOT_PROTOCOL.md |
| 12 | Darija Arabic script and Arabizi, French code-switching (§4) | DONE (parser) / NOT VERIFIED (recognition quality) | command_parser_test (68) |
| 13 | On-device STT and TTS (§5) | NOT VERIFIED | code in `lib/features/voice`; compiles into the APK; needs a real phone |
| 14 | Cloud STT and TTS via backend, Azure ar-MA (§5) | NOT VERIFIED | backend routes tested with mocks; no Azure key |
| 15 | Fallback cloud → device → typed (§5) | DONE (logic) | voice_controller_test |
| 16 | Push-to-talk, tap face, "Sme3 lia", stop/interrupt (§5) | DONE (logic) / NOT VERIFIED on device | voice and chat tests; interrupt bug found and fixed |
| 17 | Optional wake phrase, flag off (§5) | NOT DONE (by design) | toggle disabled with a visible reason (`AppConfig.wakeWordAvailable = false`) |
| 18 | Mic rationale and denied handling (§5) | NOT VERIFIED | `lib/features/voice/mic_flow.dart`; TEST_PLAN items 1–3 |
| 19 | LLM reply schema, validate, retry once (§6) | DONE | backend schema.test, brain.test |
| 20 | Backend proxy: SSE, provider env, token, rate limit, size limits, CORS, health, no bodies in logs (§6) | DONE | server.test (10), providers.test; runtime smoke |
| 21 | Real LLM answers (§6) | **VERIFIED (live, 2026-11-18)** | Deployed on Vercel Hobby at `https://sahbi-sigma.vercel.app` with the user's Gemini auth key (`AQ.`), native API, model chain `gemini-4-hydrogen` → `gemini-3.5-flash-lite` → `gemini-3.8-flash` (3.8-flash returned 503 repeatedly). From the sandbox: `/v1/health` → llm configured (gemini); `/v1/chat` "salam sahbi, kidayr? chno smitek?" streamed Darija deltas + a valid final JSON (emotion happy) in 4.1 s; "kifach l jaw lyoum f Casablanca?" ran the weather tool (Open-Meteo) and answered in Darija in 8.7 s. The APK with this URL built in CI; **not verified on the user's phone yet** |
| 22 | Search with sources, citations, verification (§7) | DONE; free provider VERIFIED live | Brave with a key; otherwise free Wikipedia (ar/fr/en) + GDELT news headlines (see Follow-up 4). Tavily/SerpAPI NOT DONE |
| 23 | Weather via Open-Meteo (§7) | DONE (mocked) / NOT VERIFIED live | providers.test; live forecast host unreachable here |
| 24 | Translate (§7) | DONE | schema action plus translation card |
| 25 | Music: SAF local files, just_audio + audio_service, FGS + POST_NOTIFICATIONS (§8) | NOT VERIFIED | music_controller_test (logic); Kotlin not compiled |
| 26 | Active output plus system output switcher (§8) | NOT VERIFIED | MainActivity.kt; API 30–33 path is non-public, best-effort |
| 27 | Spotify / YT Music deep links (§8) | NOT VERIFIED | `streaming_links.dart` |
| 28 | Optional Spotify App Remote behind flag (§8) | NOT DONE | SDK not bundled; flag off |
| 29 | CC0 demo tracks plus ASSETS_LICENSES.md (§8) | DONE | asset test, ASSETS_LICENSES.md |
| 30 | Chat UI (§9) | DONE (host) | app_shell_test (send, offline label, routes) |
| 31 | Local command parser, ≥ 60 tested phrases (§9) | DONE | 68 phrase cases |
| 32 | Personality engine modules with tests (§10) | DONE | personality_test |
| 33 | Encrypted memory, consent, view/edit/delete/export (§11) | PARTIAL | AES-GCM blob instead of Drift+SQLCipher (documented deviation); memory_store_test |
| 34 | Privacy settings (§11) | DONE (host) | settings routes render (app_shell_test) |
| 35 | Offline mode with connectivity_plus + /v1/health (§12) | DONE (logic) / NOT VERIFIED on device | chat tests, banner widget test |
| 36 | Robot link: Local, Simulated, BLE/Wi-Fi skeletons, ROBOT_PROTOCOL.md (§13) | DONE | robot_protocol_test (25), docs/ROBOT_PROTOCOL.md |
| 37 | BLE permissions requested only in Robot settings (§13) | NOT DONE (deferred) | BLUETOOTH_SCAN not declared because nothing scans yet; documented |
| 38 | Settings screen, all §14 sections plus hidden debug screen (§14) | DONE (host) | all sections present; routes render in ar/fr/en |
| 39 | Unit tests (§15) | DONE | 258 Flutter tests, 73 backend tests |
| 40 | Widget tests: face, chat, settings, RTL (§15) | DONE | robot_face_test, app_shell_test, search_sources_test |
| 41 | Golden tests per emotion (§15) | DONE | all 10 emotions, reviewed visually; rendered on Linux |
| 42 | Backend tests with mocked providers (§15) | DONE | 53 passing |
| 43 | Integration test, main flow (§15) | DONE (emulator) | passed on API 34 emulator in GitHub Actions |
| 44 | Manual device checklist (§15) | DONE (written) / all items NOT RUN | docs/TEST_PLAN.md |
| 45 | CI android.yml plus backend workflow; keystore via secrets (§15) | DONE | android.yml and backend.yml (lint, 53 tests, build, smoke, docker) green on GitHub; keystore path not exercised (no secrets) |
| 46 | Debug APK (§15) | DONE (CI) | built in GitHub Actions; uploaded as artifact `sahbi-debug-apk` |
| 47 | Release APK (§15) | DONE (CI), **debug-signed** | universal and arm64 APKs in the `latest` release; store signing needs keystore secrets |
| 48 | Milestones committed (§16) | DONE | `git log` |
| 49 | README, backend/README, API_KEYS, FEATURES, STATUS, ENVIRONMENT, ASSETS_LICENSES (§17) | DONE | files present |
| 50 | Screenshots from a real run (§17) | NOT DONE | no device run; golden PNGs are test renders, not screenshots |

## Follow-up 3 (2026-11-18): Darija, live camera, face dashboard, male voice, custom name, wake by name

| # | Item | Status | Evidence |
|---|---|---|---|
| F3.1 | Stronger Moroccan Darija: prompt v1.1.0 with explicit Darija vocabulary/grammar rules, banned Egyptian/Levantine/Gulf/fus7a markers, bad→good examples; `tts_text` stays Darija in Arabic script | DONE (prompt) / **NOT VERIFIED** on real replies | backend test checks the rules are in the prompt; quality depends on the model |
| F3.2 | Live camera ("7el camera", "chouf hadi", camera button): camera ≈1 JPEG/s + mic PCM 16 kHz → Gemini Live (`gemini-3.8-live`), voice answer 24 kHz PCM, captions, barge-in, goAway/session resumption, 10-min free-quota guard. **Fallback photo mode**: if Google refuses the live session, the same screen keeps the camera and a 📸 button sends one JPEG with the normal chat (`/v1/chat` `image`, Gemini `inlineData`); the answer is shown and spoken | DONE (code + unit tests) / **NOT VERIFIED** on a phone. Against Google: `/v1/live/token` returned **401 UNAUTHENTICATED** with the user's AI Studio `AQ.` key (seen 2026-11-18), so live video does **not** work with that key; photo mode is untested live because the key then stopped working for chat too (see below) | `/v1/live/token` (single-use ephemeral token, locked model/prompt/voice, `fieldMask` as in google-genai's SDK), LiveSession protocol tests with a fake socket, 3 backend tests |
| F3.3 | Dashboard = full-screen face (eyes, brows, mouth only), controls fade after 6 s and stay tappable, no tab bar on home, keep-screen-on setting | DONE (host) | 3 new goldens `face_full_*.png` (reviewed), app_shell_test |
| F3.4 | Male voice by default: cloud TTS via Gemini TTS (`Puck`, female `Aoede`) or Azure Jamal/Mouna; live voice male; device TTS picks a voice named "male" or lowers pitch ×0.8; Settings male/female picker | DONE (code) / **NOT VERIFIED** | The Interactions TTS endpoint answered 401 to the `AQ.` key, so TTS now uses `generateContent` with `responseModalities:["AUDIO"]` (PCM → WAV). That call also got 401, at a moment when **chat with the same key failed with 401 too**, so the key itself was rejected. Never heard a Gemini voice from here. pickGenderVoice test, 2 GeminiTtsProvider tests |
| F3.5 | Custom robot name: Settings field, persisted, sent as `robot_name` to chat and live prompts, used in UI and offline "who are you" | DONE | AppSettings tests, widget test (name shown + persisted), backend prompt test |
| F3.6 | Wake by name while the app is open: on-device recogniser in short sessions, Arabic/Latin phonetic matching ("Zizou" = "زيزو"), "name" → opens mic, "name + question" → sends it; pauses while talking, in background and in live camera | DONE (logic + tests) / **NOT VERIFIED** on a phone | 12 matcher/controller tests. Known limits: some phones beep each time listening restarts; uses battery; needs the mic permission |

### Google key status (2026-11-18, observed through the deployed backend)

| Call | Result |
|---|---|
| `POST /v1/live/token` (Google `auth_tokens`) | 502 ← Google **401 UNAUTHENTICATED "API key not valid"** |
| `POST /v1/tts` via Interactions API | 502 ← Google 401 |
| `POST /v1/tts` via `generateContent` (commit `8703e00`) | 502 ← Google 401 |
| `POST /v1/chat` (worked earlier the same day) | SSE `error` "LLM returned HTTP 401" |

So the `AQ.` key stopped being accepted for everything. Google's forum has many reports of `AQ.` keys returning 401 `ACCESS_TOKEN_TYPE_UNSUPPORTED` (one says it happens after renaming a key; a fresh key that is never renamed works). Fix for the user: create a new key in AI Studio, do not rename it, put it in Vercel → Settings → Environment Variables → `LLM_API_KEY`, then redeploy. Nothing in the app has to change.

### With a new key on a new Vercel project (https://sahbi-8jkp.vercel.app, 2026-11-19, deployed from `a1c7ccd`)

| Check | Result |
|---|---|
| `/v1/health` | prompt 1.2.0; llm, tts (gemini), live (gemini-live) configured |
| `/v1/chat` with `robot_name: "Zizo"` | 200; Darija reply "Ana Zizo, robot dyalk sghir…", Arabic-script `tts_text` |
| `/v1/tts` male / female | 200 `audio/wav` 24 kHz (4.1 s). Median pitch measured by autocorrelation: **male 111 Hz, female 186 Hz**, so the voices really are male and female (not listened to by ear) |
| `/v1/live/token` | 200, single-use `auth_tokens/…`, voice Puck |
| Gemini Live over WebSocket, same messages as `LiveSession` (Python probe: setup → setupComplete in 0.6 s → one JPEG of a drawn red apple with "POMME 2026" → text question) | turnComplete in 9.2 s, 6.2 s of 24 kHz audio, transcript: "كنشوف رسمة ديال تفاحة حمراء فيها tige صغيرة، ومكتوب لتحت POMME 2026". **Live video works with this key** |
| Photo mode: `/v1/chat` with the same JPEG | 200 in 22 s; correct Darija description |

Still NOT VERIFIED: the app itself on a phone (camera plugin, mic streaming, speaker playback, wake by name), and the emulator `integration-test` job, which failed in runs 44418906637 and 44423251541 (the logs need a token to read; the `test-and-build` job passed and published the APK).

## Follow-up 15 (2026-11-16): MIMO — autonomous EMO-style companion, always-on "MIMO" wake word, mic/camera toggles

Commits `2ff4ff2` (1+2), `e42aecf` (3), `b5da471` (4) and the rename/docs commit. Package stays `ma.sahbi.sahbi` (installs over SAHBI and keeps memory and settings).

| Request | How | Status |
|---|---|---|
| Autonomous behaviour engine | `MimoBehaviorEngine` (pure Dart, `lib/features/behavior/`): idle, curious (movement), playful (touch/game), bored (5 min ignored), sleepy (9 min / quiet hours), listening (name / conversation). Each state has an `EyeStyle` (blink rhythm, double blinks, droopy/wide lids, glance timing) that the face applies. Output = `BodyCommand`s (mood, look, skit, initiative) so a robot body can run the same engine; mood goes to the robot link as `behavior.state` | DONE (8 tests), NOT VERIFIED on a phone |
| Speaks / plays on its own, not annoying | `InitiativeScheduler`: ≥ 3 min apart, ≤ 12/hour, ≤ 60/day, a game at most every 20 min, never in quiet hours (default 23:00–08:00, Settings), never during a conversation, music, live camera or in the background; switch "Talks on its own" | DONE (tests), NOT VERIFIED on a phone |
| Mini-games | Offline: 10 original Darija riddles (7ajitek majitek), 10 three-choice questions, reaction game (eyes turn green → tap → ms). Started by MIMO, by the games button, or by voice ("nl3bo", "7ajitek", "quiz", "sor3a"). Answers checked locally in Arabizi, Arabic script and French | DONE (9 tests), NOT VERIFIED on a phone |
| Always-on wake word "MIMO" | Vosk (offline, Apache-2.0) with a tiny grammar (`mimo` + decoys) in a native microphone foreground service. Model (42 MB) downloaded once with a progress bar when the user enables it, SHA-256 checked. On the phone's normal recogniser the default names are `ميمو`, `mimo`, `mimou`; short names also need matching vowels so "mama"/"momo" do not wake it. Tested only with synthetic voices here (ميمو 1.00, Mimo! 0.97, "momo" → decoy, normal sentences → nothing) | DONE, accuracy with real Moroccan voices NOT VERIFIED |
| Wake reaction | Eyes snap to the user (wide "what?" look) + a short cached answer in MIMO's voice ("Na3am?", "Ana hna!", "Goul a sahbi", "Wach bghiti?"), then the mic opens | DONE (tests), NOT VERIFIED on a phone |
| Barge-in, back to idle | Saying "MIMO" (or tapping) while MIMO talks cuts it off and listens; its own voice saying "mimo" is ignored. Conversation ends with "safi sir" or after 20 s of silence (Settings 5–60 s) | DONE (tests), NOT VERIFIED on a phone |
| Independent mic and camera toggles | Two buttons on the face + Settings switches. Off = released at once (camera controller disposed, recorder/recogniser stopped, wake service stopped) | DONE (tests), NOT VERIFIED on a phone |
| Front camera presence, back camera on demand, never both | `VisionController` is the only camera owner (live > back-camera look > eyes); switching always closes the current camera first (test: never two open). "chouf chno kayn 9damek" takes 1–3 back-camera frames, then the front camera comes back. The front camera rests when the battery is ≥ 42 °C, in battery saver, or after 30 min with nobody seen | DONE (tests), heat behaviour NOT VERIFIED on a phone |
| Release everything on close / swipe-away | `HardwareGuard` + `WidgetsBindingObserver`: hidden/paused → camera closed (mic kept only if the mic toggle is on); detached → everything released. Native side: service `stopWithTask`, `onTaskRemoved` and `MainActivity.onDestroy` stop the wake engine and the service | DONE (tests), NOT VERIFIED on a phone |
| Background listening with notification | Mic toggle on + app minimised: foreground service (type microphone) with a persistent notification, "Stop MIMO" and "Open" actions; the camera stays off in the background. Android 14+ only lets the service start while the app is visible, so it starts when the mic is turned on / the app opens. Android does not let an app bring itself to the front, so after "MIMO" in the background the notification offers "Open" | DONE, NOT VERIFIED on a phone |
| Manifest | CAMERA, RECORD_AUDIO, FOREGROUND_SERVICE, FOREGROUND_SERVICE_MICROPHONE, FOREGROUND_SERVICE_CAMERA (declared; the camera is never used from the service), POST_NOTIFICATIONS | DONE |
| Name MIMO | App label, default robot name and wake word are MIMO. One-time migration: a robot still named "Sahbi"/"صاحبي" becomes MIMO; any other chosen name is kept. Backend prompt 1.9.0 uses MIMO as the default name | DONE (tests), NOT VERIFIED on a phone |

Local checks here: `flutter analyze` 0 issues; unit tests run one file at a time (vision_controller 7, hardware_guard 10, mimo_wake 9, conversation_silence 3, mimo_behavior 8, games 9, mimo_name 3, robot_eyes 8, followup3 21, followup6 24, chat_controller 41, temper 17, face_act 11, robot_face 5) all passed; backend 135/135. `app_shell_test` does not compile in this sandbox (memory), so CI runs it. The Kotlin/Gradle/Vosk code is only checked by the CI build.

Android run 45290722709 (`8266cf4`): all Flutter tests (including `app_shell_test`), release APKs and the emulator integration test passed (so the Kotlin service, Vosk and JNA compile and the app starts); Release `latest` updated 2026-11-23 23:50 UTC (arm64 35.6 MB, universal 97.1 MB). The wake word, the background service and the notification need a real phone: NOT VERIFIED.

## Fix (2026-11-23): "Application non installée"

Cause found: the arm64 APK had versionCode 2000 + run number and the universal APK only the run number (e.g. 2028 vs 28), so the universal APK over an arm64 install was a downgrade and Android refused it. All APKs were checked to have the same signing certificate (not the cause). Now both get 3000 + run number (`force-version-code-ignoring-abi=true`), above every APK published before. Android run 45182359635 (`dcc1691`) passed; release APKs verified: both versionCode 3029, same certificate. NOT VERIFIED on the user's phone.

## Follow-up 14 (2026-11-16): robot eyes (sees and reacts like EMO) + small-robot voice

| Request | How | Status |
|---|---|---|
| Sees all the time, with a button to turn it off | Front camera, low resolution, about one still per second, only while the face screen is visible, the app is in the foreground, the robot is awake and the camera screen is not open. Eye button at the top of the face screen (green = sees) + Settings switch "Robot eyes". One-time explanation then the Android camera permission; refused = eyes off. No preview: the face stays the whole screen (Android shows its own camera dot) | DONE, NOT VERIFIED on a phone |
| Eyes follow you | Movement between two stills (16×12 grey, exposure change removed) → gaze; a light change or the phone moving is ignored; not while sulking/asleep | DONE (tests), NOT VERIFIED on a phone |
| Show it something → reaction (scared, happy, wow…) | When the view settles on something new (and nobody is talking, no music, robot free, ≥15 s since the last one, max 150/day) one small JPEG goes to new `POST /v1/vision/react` (in memory only, never logged). The AI answers `react:false` for boring frames, or a reaction + one short line: hello (waves), scared (new "scared" face: trembling, sweat drop), love (heart eyes), wow (stars), yummy (eats), drink, funny, curious, yuck (grumpy), surprised. Spoken with the robot voice. Tested live with real photos: spider → scared "aaaa! b3ed menni dak chi, khla3tini!", kitten → love "Mmmm, qeta sghira! 7noucha dyali!", empty wall → no reaction | DONE (backend live), NOT VERIFIED on a phone |
| Talk about what it sees | With its eyes open, "chno hada?", "chouf hadi", "wach katchouf…" send the current view with the question to the AI (no camera screen). "7el camera" still opens the camera screen | DONE (tests), NOT VERIFIED on a phone |
| Voice like a small robot, not a big man | User picked sample "C": the same voice, pitched ×1.55 with a light metallic ring, streaming on the device (Live voice, backup server voice; the phone's own TTS gets pitch 1.6) | DONE (tests), NOT VERIFIED on a phone |

Android run 45173998184 (`cdb4487`): all tests, APK and emulator integration test passed (the emulator test now answers the one-time eyes dialog); Release `latest` updated 2026-11-23 12:35 UTC. Prompt 1.8.0 adds `scared` to face.play. Privacy: the react prompt forbids identifying people or commenting on looks; frames are not stored. Quota: reactions use the same free Gemini key (Flash-Lite first); the 150/day cap keeps it inside the free tier.

## Follow-up 13 (2026-11-16): strong EMO-like character (user chose "b": sulks and does what it wants)

| Behaviour | How | Status |
|---|---|---|
| Annoyed by pokes | Rapid taps on the face (3+ in 3 s) count as pokes, not tap-to-talk: squish, then "wa baraka! rah wejhi machi boutona!", then it sulks | DONE, NOT VERIFIED on a phone |
| Sulking | Turns its eyes away with a grumpy face for 25–45 s; refuses skits ("goul sme7 li 3ad"); pokes only get a "hmph"; still answers real requests (pouty, the AI gets the mood in `app_state`) | DONE, NOT VERIFIED on a phone |
| Insults | Only insults aimed at it ("nta 7mar", "ya bhim", "you are dumb", "نتا حمار"); "chft lkelb" or "lfilm khayb" are not insults. Instant offline reply, sulks | DONE (tests), NOT VERIFIED on a phone |
| Making up | "sme7 li", "pardon", "sorry", "kanbghik", or two strokes on the face: forgives with heart eyes | DONE, NOT VERIFIED on a phone |
| Does what it wants | Skits asked by voice: sometimes "w fin 3afak?" (then "3afak" alone makes it do it), refuses when annoyed unless asked politely, "chb3t" / "ba9i ghir chrebt" if it just ate/drank (3 min) | DONE (tests), NOT VERIFIED on a phone |
| Shaking | Adds to the temper; shaking a lot makes it sulk after the dizzy spell | DONE, NOT VERIFIED on a phone |
| AI personality | Prompt 1.7.0 + live camera prompt: ego, teasing, may refuse playful requests or ask for 3afak, sulks when insulted; never refuses real help, drops the attitude when the user is sad or needs help | DONE (backend tests), NOT VERIFIED live |

Real help is never refused or delayed by the temper: it only changes skits, face and tone. Code: `lib/features/personality/temper.dart`, `temper_lines.dart`. Tests: `test/unit/temper_test.dart` (17) and 3 new chat tests (38 total).

## Follow-up 12 (2026-11-16): EMO-style face skits (eyes, eating, drinking, "haz ydik")

The 7 EMO videos were watched frame by frame (contact sheets). No EMO/LivingAI drawing or asset is used: every prop (hands, ka3b ghzal, mint-tea glass, hearts, stars, notes) is drawn by our own CustomPainter code in `lib/features/face/face_act.dart`.

| Behaviour seen in the videos | SAHBI version | Status |
|---|---|---|
| Little hands, "hands up" | `hands_up`: two cartoon hands come up and wave next to the eyes. Voice: "haz ydik", "هز يديك", "ارفع يديك", "lève les mains", "hands up" | DONE, NOT VERIFIED on a phone |
| Eating (food as eyes, chewing) | `eat`: ka3b ghzal comes in, bites disappear, cheeks chew, "mmm" squint. Voice: "kol", "wach ji3an", "mange" | DONE, NOT VERIFIED on a phone |
| Drinking with a hand | `drink`: a hand brings a mint-tea glass, the tea level goes down, happy eyes. Voice: "chrob atay", "wach 3tchan" | DONE, NOT VERIFIED on a phone |
| Hiding / peek | `peekaboo`: hands cover the eyes, then "bouh!". Voice: "ghmed 3inik", "bouh" | DONE, NOT VERIFIED on a phone |
| Petting → love | Stroke the face back and forth (3 direction changes in 1.5 s) or say "kanbghik": heart eyes + floating hearts | DONE, NOT VERIFIED on a phone |
| Poke squish | Tap the face: eyes squash and bounce back | DONE, NOT VERIFIED on a phone |
| Asymmetric surprise | `what`: one eye big, one small, on a real surprise (AI emotion surprised ≥ 0.5) | DONE, NOT VERIFIED on a phone |
| Woken up by a touch → angry | Tap while asleep: grumpy slanted eyes + angry colour (calling it by name still wakes it up surprised) | DONE, NOT VERIFIED on a phone |
| Dancing to music, yawning, sparkle, suspicious | `dance` (notes, bouncing eyes; "chte7"), `yawn` ("wach na3s"), `sparkle`, `suspicious` | DONE, NOT VERIFIED on a phone |
| Doing things alone when ignored | Every 45–105 s of calm it plays a random skit (eat, drink, sparkle, suspicious, dance; yawn only after 5 min idle). Not while busy, asleep, dizzy or with the companion switch off | DONE, NOT VERIFIED on a phone |
| The AI choosing a skit | New brain action `face.play {animation}` (backend schema + prompt 1.6.0). An unknown animation is dropped, not an error. Allowed in proactive lines too | DONE (backend tests), NOT VERIFIED live |

Voice-command skits are handled offline (no AI call, no quota) and answer with a short line in the reply language (`face_act_lines.dart`), spoken with the same voice.

Tests: `test/unit/face_act_test.dart` (11: parser triggers and non-triggers, wire names, envelope, lines, companion, animated face plays every skit). Re-run: command_parser 68, chat_controller 35, personality 52, robot_face 5, face_golden 13, shake 12, followup6 24 – all pass. Backend 129/129. `flutter analyze`: no issues. CI run 45094104961 caught a Follow-up 11 bug (Settings created the hidden backend-URL controller lazily in dispose() → "ref after unmount"); fixed by creating the controllers in initState, and the app_shell tests pass one by one locally. Preview video of the real painter: `sahbi_skits_preview.mp4` (workspace, not in the repo).

## Follow-up 11 (2026-11-16): hide the technical part of Settings

| Item | Status | Evidence |
|---|---|---|
| "الذكاء الاصطناعي" card (backend address, last check, prompt version, gemini/free/open-meteo service list) | DONE (code), NOT VERIFIED on a phone | Hidden from Settings by default. 7 taps on "Version" show it (and the Debug entry) until Settings is closed; it is hidden again next time. No feature depends on it: the backend address is built into the APK. `flutter analyze` clean |

## Follow-up 10 (2026-11-16): keep the voice; hide the "server"; no "Gemini" in the camera

| Item | Status | Evidence |
|---|---|---|
| Keep the voice as it is | DONE | No change to the Follow-up 9 voice |
| "Server" messages popping up now and then | DONE (code), NOT VERIFIED on a phone | Cause found in the code: ONE failed health check (every 60 s, 6 s timeout, e.g. a Vercel cold start or a mobile network hiccup) marked the backend unreachable and dropped its health. That showed "ما قدرتش نوصل للسيرفر" and could also switch the voice to the phone's. Now a backend that was working survives one failed check (its last health is kept, so voice and face do not flip), a quick re-check follows 5 s later, and only 2 failures in a row count as "unreachable". The face screen shows only "no internet" now. The chat screen banner and error texts no longer say "server"/"Gemini" ("ما قدرتش نتكونيكطا دابا، عاود من بعد شوية"). Honest meaning kept. Test: `connectivity_test` 4/4 (new: one failure tolerated, two not, recovery) |
| "Gemini Live" showing in the camera | DONE | No "Gemini"/"Google" text is left in the camera screen: the "not configured" message and the permission explanation were reworded (ar/fr/en). The live and chat prompts (1.5.1) tell the robot never to talk about servers, APIs, Gemini, Google or models when it talks about itself. The Privacy screen still names the providers (honest disclosure) |
| Tests | DONE | Flutter: connectivity, chat_controller, voice_controller, live_voice_tts, search_sources, robot_face pass; `flutter analyze` clean. Backend 128/128 |

Android run 45096472256 (`90f9806`, Follow-ups 11–13) passed: tests, APK, emulator integration test; Release `latest` updated 2026-11-23 01:59 UTC. Before that, Android run 45095534914 (`fbc9403`, Follow-ups 11–12): tests, APK and emulator integration test passed; Release `latest` updated. Earlier: Android run 44957437402 (`93cf4e2`): tests, APK and emulator integration test passed; Release `latest` re-uploaded 2026-11-21 22:47 UTC. Backend sahbi-8jkp reports prompt 1.5.1.

## Follow-up 9 (2026-11-16): one Casablanca male voice, EMO-like personality

| Item | Status | Evidence |
|---|---|---|
| Voice switching (man / woman / robot) | DONE (code), NOT VERIFIED on a phone | Cause: the free Gemini TTS (`/v1/tts`) allows about 100 requests a day per project and about 10 a minute. When it ran out, the app switched to the phone's voice. Now the robot speaks through a **Gemini Live session in "voice" mode** (`POST /v1/live/token {mode:"voice"}`), which reads each line word for word. `LiveVoiceTts` streams it, keeps the session open between sentences (the single-use token is not wasted) and closes it after 90 s of silence, when the live camera opens, or when the app goes to the background. The old `/v1/tts` is kept only as a fallback, and it now uses the **same** prebuilt voice (Algenib instead of Puck). The phone's voice is the last resort. The "male/female voice" setting was removed: it is always male. Whether the Live free tier holds up for a whole day of talking is NOT VERIFIED |
| Casablanca voice | DONE | Prebuilt voice Algenib with a light, young "Casablanca street" voice-actor prompt, played 7% faster (24000 → 25680 Hz), which makes it lighter and quicker. This is option "C", chosen by the user from samples generated here (median pitch about 179 Hz). It is a Casablanca *style* only: no real person's voice is cloned. The Piper Darija voice was rejected by the user. The live camera uses the same voice and speed |
| Latency (sandbox → Google) | MEASURED here | First audio arrived 0.5–1.0 s after the text was sent (once 2.0 s). On a phone: NOT VERIFIED |
| EMO-like personality | DONE (prompt) | Chat prompt 1.5.0 and live prompt: a tiny robot with a big personality (curious, playful, cheeky, expressive, a little ego, loves music, gets bored, reacts with a short feeling first), as a Casablanca "weld lblad". SAHBI stays its own original robot: no EMO / LivingAI assets, name or sounds |
| Tests | DONE | New `test/unit/live_voice_tts_test.dart` (5 tests: streaming at 25680 Hz, session reuse = 1 token, no audio → failure and a fresh session, stop = interrupted, fallback and cooldown). Voice, chat, live and settings test files pass. `flutter analyze` clean. Backend **128/128**, tsc and eslint clean |

Android run 44954126934 (`cf6aab3`): tests, APK and emulator integration test passed; Release `latest` sahbi-arm64.apk 24,855,992 bytes. Checked on sahbi-8jkp after deploy: prompt 1.5.0, voice-mode token OK, first audio in 0.7 s.

## Follow-up 8 (2026-11-21): shake the phone, the robot gets dizzy and then annoyed

| Item | Status | Evidence |
|---|---|---|
| Shake detection | DONE (code), NOT VERIFIED on a phone | `lib/features/personality/shake.dart`, `ShakeDetector`: raw accelerometer at 50 Hz, gravity removed with a low-pass filter, a shake = 3 strong jolts (> 13 m/s²) within 1.1 s, then a 1.5 s cooldown. Tests with synthetic signals: still and walking (±3.5 m/s², 2 Hz) → no shake; one hard bump → no shake; a 4 Hz shake at 20 m/s² → detected within 1 s. The real thresholds on real phones are NOT VERIFIED |
| Reaction | DONE (code), NOT VERIFIED on a phone | `ShakeMood`: 1st shake = dizzy and surprised, 2nd = annoyed, 3rd and later = angry; calm again after 30 s. Shaken while asleep = grumpy wake-up. 14 pre-written lines (Darija Arabic and Latin, MSA, fr, en), spoken at once with no AI request, never the same twice in a row |
| Dizzy face | DONE | Spiral eyes that spin in opposite directions and a head wobble (`FaceFrame.dizzy`, `FaceInputs.dizzy`). Rendered and checked as images here |
| When it listens | DONE (code) | Only while the app is in the foreground (AppLifecycleListener); ignored in the live camera; Settings switch "تحريك التيليفون" (on by default) |
| Tests | DONE | Flutter **347 passed** (per file; `app_shell_test` skipped here, it runs in CI). `flutter analyze` and `dart format` clean |

## Follow-up 7 (2026-11-21): green highlight on the pointed-at object, consistent voice, no "AI" label

| Item | Status | Evidence |
|---|---|---|
| Voice switched man/woman and sounded robotic | DONE (code), NOT VERIFIED on a phone | Cause found by probing `/v1/tts` on sahbi-8jkp: about 1 in 6 rapid calls hit Google's free TTS quota (429). The backend reported it as 502, and the app then switched **for the whole session** to the Android voice (often female, robotic). Now: the backend waits Google's `retryDelay` (≤ 6 s) and retries once, otherwise it returns `rate_limited` 429. The app retries the same cloud voice after 1.5 s and 3.5 s. The device voice is used only for that one sentence, or for 2 min after a real failure. Tests: `voice_controller_test` 20/20; backend `followup6.test.ts` (429 path) |
| Darija accent hint for Gemini TTS | TRIED, REVERTED | A "style:\ntext" prompt was tested live: 16.9 s of speech for a 2.5 s sentence, so the model **read the instruction aloud**. Only the exact words are sent again (commit `1020fdc`) |
| Green highlight: tap an object | DONE (code), NOT VERIFIED on a phone | `POST /v1/vision/locate` (Gemini `box_2d`). Live test with a real desk photo: taps on the mouse, keyboard and calculator returned tight boxes in 1.1–1.7 s. The app freezes that frame, draws a green box with the name, and tells the robot (live: `POINT:` cue; photo mode: a chat question about that object) |
| Green highlight: point with a finger | DONE (code), NOT VERIFIED on a phone | Checked when the view settles (instead of LOOK when a finger points at something) and when the user says "hada / هادي / ça / this". A photo of a hand touching an apple returned a box around the apple; a desk with no hand returned `found:false` |
| Talk to it during the live camera | Already present | The mic streams to Gemini Live with echo cancellation; the robot answers by voice. The pointing cue now steers it to the selected object |
| "AI · Gemini Live" / "AI · تصويرة" label | DONE | Removed from the live camera top bar; only the timer is left |
| Tests | DONE | Flutter **335 passed** (per file, `--concurrency=1`, `app_shell_test` skipped: compiler out of RAM here; CI runs it). Backend **128/128**, eslint and tsc clean. `flutter analyze`: no issues |

Labels from the vision model: the first live test gave wrong Darija names (keyboard → "كوبر", apple → "خوخة"). The prompt now asks for the English name first, then the common Darija word, and the live robot gets the English name. Re-test after the change: mouse → "سوري", keyboard → "كلافيي" (correct); the fruit photo → "خوخ" (it does look like a peach); one tap on the calculator came back "not found" (the app then says so and the user can tap again). NOT VERIFIED on real phone photos.

## Follow-up 6 (2026-11-21): conversation until "safi sir", camera explains by itself, YouTube stops after ~10 s, robot talks when you are quiet, photos

| Request | What was built | Tested here | State on a phone |
|---|---|---|---|
| After the name, keep talking without repeating it until "safi sir" | `ConversationSession`: after each answer the mic opens again by itself. Ends on a goodbye (safi sir, safi, sir t3ess, bslama, صافي سير, c'est bon, bye… the whole sentence must be a goodbye, so "safi, chno ljaw?" carries on), after 2 silent listens in a row, when music starts, or when the camera screen opens. The goodbye is not sent to the AI; the robot says "wakha, 3iyet 3liya b smiyti". There is an "End conversation" button on the face screen. Wake listening pauses during the conversation | unit tests (stop phrases in 3 languages and both scripts, silence count, music/camera end it, waits while answering) | **NOT VERIFIED** |
| Live camera: point at something and it explains without being asked | `SceneWatcher`: each frame is shrunk to 16×12 grey pixels; when the camera is held still for about 2 s on something clearly different from what it last explained (brightness changes ignored), the robot is quiet, the user has not just spoken and at least 7 s have passed, the app sends `LOOK` and the live prompt tells the model to say what the object is and explain it in 1–3 sentences. Toggle in the camera's top bar (on by default). The live prompt also asks for a continuous, friendly conversation and no longer says "living in the user's phone" | unit tests (still / moving / same view / new view / robot talking / user just spoke / brightness) and a backend prompt test | **NOT VERIFIED**: Gemini Live answering a `realtimeInput.text` cue is not verified on a device |
| YouTube stops after ~10 s by itself | Likely cause, from the code: wake-by-name restarted Android's speech recogniser about every 10 s while the song played, and every start takes the audio focus, so the WebView paused the video. Fixes: (1) the name is not listened for while music plays; (2) a pause the user did not cause (no touch on the player within 2.5 s and not our own pause) is resumed automatically once the mic is free (at most 12 times per song); (3) the song volume drops to 25% while the robot speaks instead of fighting for audio; (4) after leaving and coming back to the app the song resumes; (5) our own play/pause button | unit tests (auto-resume, waits for the mic, respects touches and our pause, gives up, duck, stop) | **NOT VERIFIED**. The cause is the most likely one, not a proven one. Trade-off: while music plays, say nothing to the robot by name; tap the face/mic or the player buttons |
| Audio only, without the video | **Not done, on purpose**: YouTube's embedded-player terms require the player to stay visible (at least 200×200 px) and forbid separating the audio from the video. The player is smaller now: 16:9, at most 356 px wide (= the 200 px minimum height). Songs added from the phone in the Music tab already play as audio only | n/a | n/a |
| Talk to me when I am quiet; sleep after 10 min ignored | `IdleBehavior`: the robot speaks first after 45 s, 2 min, 3.5 min, 5.5 min and 8 min without the user (each line comes from the AI in a new `mode: "proactive"`: a joke/nokta, riddle, fun fact or a question, no web search, no actions except photos). After a line the mic opens once so you can answer without the name. Yawn at 9 min, at 10 min it says "ghadi n3es chwiya, 3iyet 3liya b smiyti" and sleeps: dimmed face, still listening for the name (or tap). Its own talking does not count as you being active. Coming back to the app counts as activity. Setting "Talk to me when I'm quiet" (on by default) | unit tests (schedule, missed moments skipped, chatter off still sleeps, interaction restarts, proactive request body, silent on errors, no actions) and backend tests | **NOT VERIFIED**. Each proactive line is one free Gemini request (at most 5 per 10 quiet minutes) |
| "Wrini tswira dyal…": show photos | new brain action `image.show {query}` and `GET /v1/images?q=` (Bearer). Free, no key: the lead image of the best Wikipedia articles (en+fr, or ar+en for Arabic queries), then Wikimedia Commons files, free licences only, bitmaps only. The chat bubble shows a photo strip (tap = full screen, "Author & licence" opens the file page); the face screen shows a photo card until the next message or ✕. The app only accepts images from upload/thumb.wikimedia.org | backend tests (merging, de-duplication, filters, Arabic, errors, route auth/400/503) and app tests (attach, filter hosts, not found). Live check from the sandbox against the real API: "Hassan II Mosque", "Chefchaouen", "tajine", "صومعة حسان", "lion" each returned 4 relevant photos in 0.16–0.53 s; a thumbnail loads with the app's User-Agent (HTTP 200, while an empty User-Agent gets 403) | **NOT VERIFIED** on the phone; not verified from Vercel |

Backend moved (2026-11-21): `homy-vert.vercel.app` returned `DEPLOYMENT_NOT_FOUND` (the Vercel project "homy" no longer exists; `sahbi-sigma` still had a dead key, LLM 401). The user created **https://sahbi-8jkp.vercel.app** (auto-deploys from GitHub). The repo variable `SAHBI_BACKEND_URL` now points there. Checked on it: `/v1/health` all services configured, prompt 1.4.0; chat "salam" 1.7 s in Darija; "wrini tswira dyal chefchaouen" 1.5 s with `image.show {query: "Chefchaouen"}` (the display text came back in Arabizi); `/v1/images` 0.6–0.7 s, 4 photos each; proactive mode 2.3–2.7 s (after `43fa56a` the lines start directly with a joke, riddle or fact). Android run 44930326127 (`59fcbff`): tests, APK and emulator integration test passed; Release `latest` sahbi-arm64.apk 24,790,452 bytes, HTTP 200, and `libapp.so` contains `https://sahbi-8jkp.vercel.app`.

Found while testing: Wikimedia now serves thumbnails from `thumb.wikimedia.org` with `?utm_…` parameters, which the first filter rejected (0 photos); the results also included a fair-use poster and a photo of King Hassan II for "Hassan II Mosque". Fixed with free licences only and "best article first" ordering, then re-checked against the real API.

## Follow-up 5 (2026-11-21): slow replies, poor understanding, live-camera stutter/loop, wake by name

Measured on homy-vert before the fix (real output):

| Measurement | Result |
|---|---|
| `/v1/chat` "salam" | **21.7 s** (`thinking` at 0 s, whole answer at 21.7 s): the first model (gemini-4-hydrogen) ran into its 20 s timeout on every request, then the fallback answered in about 1 s |
| `/v1/tts` one sentence | 3.2 s |
| `/v1/health` stt | `configured: false`, so the phone used Android's built-in recogniser (poor at Darija) |

Measured after the fix (homy-vert, 2026-11-21):

| Measurement | Result |
|---|---|
| `GET /v1/diag/llm` (one-word prompt) | gemini-4-hydrogen and gemini-3.6-flash: timeout 30 s or 503; gemini-3.8-flash: 503 "high demand"; gemini-3.5-flash-lite: 0.7–9.7 s; gemini-3.1-flash-lite: 1.2–2.3 s. The chain is now 3.5-flash-lite → 3.1-flash-lite → bigger models, hedge 3.5 s |
| `/v1/chat` 4 Darija questions | 6.7 s (first, cold), 1.1 s, 1.5 s, 5.8 s (with a web search). Before: 21–25 s |
| `/v1/stt` (Gemini) on two Darija sentences spoken by Gemini TTS | 1.1 s each, word-for-word ("عافاك" came back as "عفاك"). A real human voice on a phone is NOT VERIFIED |
| Android CI run 44911390339 for `f4827b7` | unit/widget/golden tests, APK build and the emulator integration test passed; Release `latest` updated |
| Known trade-off | the lite models are smaller; Darija answers are good in these tests, but one answer came back in Arabizi instead of Arabic script |

Changes:

| Problem | Cause found | Fix | State |
|---|---|---|---|
| Slow replies | first model hangs until the 20 s timeout | hedged requests: the next model starts in parallel after 3.5 s (`LLM_HEDGE_MS`), the first good answer wins, the other request is aborted; `GET /v1/diag/llm` times each model | backend tests (hedging, failover, 400 not retried, probe); **live effect NOT VERIFIED until deployed** |
| Does not understand Darija well | no cloud STT configured | new `GeminiSttProvider` (audio understanding, same free key, Darija-aware instruction, Arabic script for Darija), default when a Gemini key exists; models `gemini-3.5-flash-lite` → `3.1-flash-lite` → `3.8-flash` | backend tests; **live quality NOT VERIFIED** |
| Recording does not stop in a noisy room | fixed −35 dB threshold: a TV/fan never counted as silence (20 s limit) | `EndOfSpeech`: the threshold follows the room's noise floor, ends 0.9 s after speech, gives up after 7 s with no speech (nothing uploaded), 15 s max | unit tests (quiet room, TV, pauses, click, immediate talk, limit) |
| Live camera: first word glitches, sentence loops | (1) playback uses the media stream, which the phone's echo canceller often does not remove, so the model hears itself, is "interrupted" and restarts; (2) audio chunks were fed concurrently (could arrive out of order); (3) a photo every second plus a log line for every audio chunk made the UI thread stutter | `LivePlayer`: strictly ordered feeding, 200 ms pre-buffer at the start of a reply, the mic sends silence while the robot talks plus 0.7 s; no camera frames while the robot talks; plugin logging off | unit tests; **on a phone NOT VERIFIED**. Side effect: you can no longer interrupt the robot by voice in live mode; it hears you again 0.7 s after it stops |
| Calling it by name does nothing | wake by name was **off by default** (setting in Settings); the name was matched only against the recogniser's first guess | on by default (new settings key, so old installs switch on once), the name is also matched against the recogniser's alternative guesses | unit tests; **on a phone NOT VERIFIED** |

## Follow-up 4 (2026-11-19): web search, emotion colours, YouTube inside the app, no "in your phone"

| Item | State | Evidence |
|---|---|---|
| Robot never calls itself "in your phone" | DONE | prompt v1.3.0, personality lines; `grep` over lib |
| Web search when it doesn't know | DONE, VERIFIED live on homy-vert | "chkoun huwa nass el ghiwane?" → `searching`, answer + Wikipedia sources. Default provider `free` = Wikipedia API (no key) + GDELT DOC API for recent news |
| Limits of free search (honest) | KNOWN | Wikipedia is not live news; GDELT gives headlines only and allows ~1 request / 5 s, so recent scores/news are often missing. Live test "chkon rbe7 f match dyal lmontakhab lkhar?" → the robot said it had no precise result (no invented score). A Brave key (`BRAVE_SEARCH_API_KEY`) gives real web results |
| Gemini Google Search grounding | NOT USED by default | this account: 2.5 models → 404 "no longer available to new users", 3.5-flash-lite → 429 quota. Still available as `SEARCH_PROVIDER=gemini` |
| YouTube search | DONE, VERIFIED live | `/v1/music/youtube?q=nass el ghiwane` and `saad lamjarred lm3allem` returned real official videos. Order: YouTube Data API (`YOUTUBE_API_KEY`, needs a classic AIza key; the AQ. Gemini key is refused with 401) → public Piped instance `api.piped.private.coffee` (community-run, can go down) → Gemini suggestions. Every result is checked with YouTube oEmbed (public + embeddable) and Gemini suggestions must match the real title (live: Gemini alone gave 0/8 real ids for Moroccan music, so it is only a last resort) |
| Play inside the app | DONE in code, NOT VERIFIED on a device | floating WebView card with YouTube's official IFrame player, pauses when the app goes to background |
| Face colour follows emotion | DONE, golden images updated (13/13) | happy yellow, sad blue, angry red, curious violet, surprised orange, sleepy indigo, listening green, music rainbow (NOT VERIFIED on a device) |
| Narrow-phone overflow | FIXED | the Android emulator test (CI) showed the home talk buttons overflowing by 20 px on a narrow screen; they now scale down. New widget test at 320×640 failed before the fix and passes after; app_shell 9/9 locally. The integration test also still tapped the old chat tab (the home face has had no tab bar since follow-up 3); it now uses the keyboard button |
| Tests | backend 99/99, lint, typecheck, build; app `flutter analyze` clean; command_parser 68/68, music_controller 10/10, chat_controller 30/30, personality 49/49, search_sources 5/5, golden 13/13 (the full suite runs in CI) |

## Bugs found and fixed by testing in this pass

- Follow-up 3: the new APK would not install over the old one ("conflicts with an existing package"). Cause: each GitHub runner signed with its own random debug key. Fix: a fixed, deliberately public sideload key `android/app/sahbi-sideload.keystore` (password `android`, never for stores) plus `versionCode = GITHUB_RUN_NUMBER` in `android/app/build.gradle.kts` so newer APKs always have a higher versionCode. One last uninstall is needed to switch to the fixed key. **NOT VERIFIED** until CI builds it and an update installs on a phone.

- Follow-up 3: the phonetic matcher collapsed "Zizou" to one consonant (repeats separated by a vowel were merged) and "look" became "lok" after normalisation, so the English camera phrase was missed; a refused Live connection reported "closed" twice. All three were caught by the new tests and fixed.
- Follow-up 3: in the big full-screen face the eye glow showed hard clip edges (seen in the golden). It is now blurred from the visible eye shape.
- Follow-up 3: an ephemeral token with a locked setup and **no** `fieldMask` makes Google ignore the app's whole setup message, which would have broken session resumption. A `fieldMask` is now sent.

- **Arabic (default) and French UI threw "No MaterialLocalizations found"** in the navigation bar. Cause: the generated `L10n.localizationsDelegates` serves the legacy material type. Fixed by using material_ui's delegates.
- TTS `interrupt()` left `speak()` pending forever. An interrupted cloud utterance then fell back to device TTS and started talking again. `interrupt` could also block on a busy engine.
- Face: sad brows were drawn angry (sign error); the eye glow was clipped into visible boxes; TalkBack saw 4 bogus scroll actions.
- Status pills overflowed with French labels; ZelligeCard hid ListTile ripples.
- **Chat could hang:** a new message sent while the AI request was still pending left the old `send()` waiting forever (a cancelled subscription never fires onDone), with a permanent "thinking" bubble. Awaiting the cancel of the `async*` stream could also block the *new* message. Fixed with explicit release plus a generation counter; 3 regression tests fail on the old code and pass now.
- **The stop button was dead while Sahbi was thinking.** It only interrupted speech, not the AI request. It now calls `ChatController.stop()`.
- The README example "tla3 sout" (raise volume, Arabizi) was not recognised, although the Arabic-script طلع was. Added to the parser with tests.
- `compileSdk` had to be 37 for `permission_handler_android`.

## Sleeping free-tier backend

The free Render plan sleeps after 15 min. Before this change, the 6 s health check marked the server unreachable and the AI was skipped. Now an unreachable server triggers `ConnectivityMonitor.wake()`, a 90 s health check with a "waking the server…" bubble, and only then an honest offline reply. Covered by 5 chat tests (wake → AI answer, still down → offline, woke but no key, stop while waking, no wake for other reasons) and 3 connectivity tests.

## Missing credentials

`LLM_PROVIDER`/`LLM_MODEL`/`LLM_API_KEY`, `BRAVE_SEARCH_API_KEY`, `AZURE_SPEECH_KEY`/`AZURE_SPEECH_REGION`, a production `AUTH_SECRET`, and the Android release keystore secrets. See API_KEYS.md.

## v3 step 1: RobotBody, Debug, Calm mode (NOT VERIFIED on a phone)

- **RobotBody** (`core/robot_body.dart`): one interface for every body, with senses and actuators.
  - `BodyHub` fans calls out to the phone (`PhoneBody`) and to any robot connected over BLE / Wi-Fi (`LinkBody`).
  - It also merges their senses (one IMU source), logs every action and guards motion.
  - Tests use `SimulatedBody`.
- **Robot protocol extended:**
  - Commands: `face.act`, `face.text`, `behavior.state`, `head.move`, `led.set`, `audio.sound`.
  - Telemetry: `sensor.distance`, `sensor.bump`, `sensor.cliff`.
  - See `docs/robot-protocol.md`. No hardware exists yet.
- **Motion:** motors move only when Settings → Robot → Robot motion is on (default off) and Calm mode is off. Turning either one off sends `motor.stop` at once. A dropped link detaches the robot body.
- **Calm mode** (top of Settings): no proactive talk, eyes (camera) closed, fewer idle scenes.
- **Debug screen:** always visible in the personal build (`MIMO_PERSONAL`, default true). It shows:
  - latency p50/p95 per stage, and face FPS;
  - bodies and their capabilities;
  - the live eyes frame, with perception events;
  - a face lab (sliders, emotions, acts);
  - the music queue, the last 50 actions and errors;
  - a JSON export.
- **Build script:** `tool/build_apk.sh` builds `dist/sahbi-<version>-<sha>.apk` and prints its size. It needs a PC with the SDK; CI does the same build.
- **Tests:**
  - `robot_body_test` (21), `link_body_test` (16), `replay_test` (4), with the harness in `test/support/replay.dart`;
  - 13 act goldens.
- **Not yet on the Debug screen:** alarms (they arrive with §7).

## v3 step 2: speed + Darija (NOT VERIFIED on a phone)

| Item | State |
|---|---|
| Smart brain: `gemini-4-hydrogen` first (6 s head start), then the fast chain; prompt v1.10.0 | DONE, deployed (`12c002e`), health shows `smart_model` |
| Settings → "Fast brain" switch, sent as `settings.brain` (smart / fast) | DONE (unit test) |
| Fast path on the phone, no AI / no internet: time (Moroccan "qsam" style, "ربعة غير ربع"), date (Moroccan month names), kitchen timers (set / cancel / time left, Darija + fr + en + Arabic digits) | DONE (`fast_path_test` 21, chat test). Timers ring only while the app runs (real alarms: §7 later) |
| Server voice: first sentence synthesised and played while the next one is made; LRU audio cache (48 clips / 12 MB) | DONE (`speech_chunks_test`); playback NOT VERIFIED on a phone |
| Spoken filler ("تسنا شوية، كنفكر…", rotates) when an answer takes > 3 s; no bubble, mic stays closed | DONE (chat tests) |
| Honest spoken line when the server fails (no internet / timeout / too many / server) | DONE (chat test) |
| Debug: latency p50/p95 per stage (step 1) + which voice spoke (live / server / phone), why the live voice failed, phone-voice cooldown, server-TTS cache stats | DONE |
| Real token streaming from the backend | NOT DONE: the backend still sends the finished reply in fake chunks; the smart model's 3–5 s is the main wait |

## v3 step 3: MIMO alive (NOT VERIFIED on a phone)

| Item | State |
|---|---|
| Bug fix: the UI layer replaced the chat hooks and dropped games-by-voice, the eyes ("chno hada?"), waking the server, the latency tracer and the action log. Now `ChatHooks.copyWith` keeps them | DONE |
| Life engine: energy / fun / social / affection, drift with time, change with talk, strokes, pokes, shakes, insults, games, music; saved on the phone | DONE (`step3_alive_test`) |
| Naps 12–25 min when tired and alone (wakes by itself with a stretch, or when called) | DONE |
| Asks to play when bored ("ملّيت شوية… نلعبو شي حاجيتك؟"); "wakha" starts a game, "la" declines | DONE (chat test) |
| "I missed you" when greeted after hours while lonely | DONE |
| Anti-repetition: skits, tricks, offline lines and sensor lines avoid the last half of their pool; the AI gets MIMO's last 8 spontaneous lines (`client.recent_remarks`) | DONE (app + backend test) |
| Weekly tricks: 4 at install, one new every 7 days (12 in total), shown off once, "wrini chi 7araka" | DONE |
| Sensor play: picked up, tilted (eyes slide to the low side), camera covered → peekaboo | DONE (detector tests); real sensor values NOT VERIFIED |
| Mute gesture: phone face down = no talking, no listening, no hums until face up; palm (3 fingers) on the face = "shh" | DONE (tests) |
| Hum mode: Calm mode / night / busy → hums made on the phone (7 kinds) instead of words; a purr when stroked | DONE (WAV test); sound NOT VERIFIED |
| Debug: life needs, nap, tricks, MUTED | DONE |

## v3 step 4: Moroccan pack + "only beeps" fix (NOT VERIFIED on a phone)

**Fix (user report after step 3: peekaboo and Calm mode only beeped).**
Hums are now short spoken Darija phrases in MIMO's own voice
(`humVoiceLines`, `HumPlayer(speak:)`), softer (volume 0.6) in Calm mode;
the synth chirp is only the offline fallback and never talks over the
user. Peekaboo / covered-dark speak directly even in Calm mode or quiet
hours (`canTalkDirect`).

**Moroccan pack (`lib/features/morocco/`), all on the phone, offline:**
- Prayer times for 20+ cities (`prayer_times.dart`, Habous method like
  aladhan id 21; matches aladhan within ±1 min in tests). Settings: city.
- Moroccan Hijri date (`hijri.dart`): crescent visibility (Yallop q) at
  several Moroccan sites, calibrated on the 2026 Habous announcements;
  Settings offset −2…+2 days for a real sighting that differs.
- Ramadan: ftour / s7our / days left, "10 minutes to ftour" and
  "sa77a ftourkoum" on time (Ramadan mode, on by default).
- Prayer reminders (off by default), holiday greetings (religious and
  national days), the old Darija word of the day (from 10:00) and the
  proverb of the day (from 16:00): `MoroccoWatch`, once a day each, only
  in a free moment, never in Calm mode / quiet hours (prayer/ftour still).
- Fast answers on the phone: «fo9ach l3asr», «chmen salat jaya»,
  «mwa9it salat», «fo9ach s7our», «chhal ba9i l ramadan», «lhijri»,
  «3tini chi mtel», «kelma dyal lyoum». Bare «l3cha» (dinner) is not Isha.
  Outside Ramadan «lftour» (breakfast) goes to the AI.
- The AI gets the Moroccan context in `client.app_state` (city, Hijri,
  next prayer, Ramadan, today's holiday, favourite team; max 600 chars).
- Football: backend `get_football` tool + `GET /v1/football`
  (TheSportsDB free API, cached 20 min): Lions and 14 Botola clubs,
  last results, next matches, Botola top 8. The app follows the favourite
  team (Settings, default Lions): reacts once to a new result (≤3 days
  old) and says on match day that there is a match. Prompt v1.11.0.
- 7 new riddles (7ajitek majitek) and no repeat within half the bank.
- Debug screen: a "morocco" line (city, Hijri, next prayer, football).

Tests: `test/unit/morocco_test.dart` (42), new chat tests; backend
`test/football.test.ts`. Unverified: HUSA / Kawkab / CODM TheSportsDB ids.

## v3 step 5: Memory (dreams, diary, family faces) (NOT VERIFIED on a phone)

- **Family faces** (`lib/features/family/`): ML Kit face detection + MobileFaceNet
  (`assets/models/mobilefacenet.tflite`, MIT, see `docs/FACE_MODEL.md`) on the phone.
  Faces are aligned on the eyes (ArcFace 112×112 template), turned into 192 numbers and
  compared by cosine (≥ 0.55 and 0.06 above the next person). Two matches within 12 s are
  needed before a greeting; each person is greeted at most once every 3 h.
  Only the numbers are kept, encrypted (AES-GCM, key in secure storage) in
  `mimo_family.enc`. No photo, nothing sent online. Max 12 people × 12 samples.
  - Enrol by voice in front of MIMO (eyes on): «3a9el 3lia, ana Ayoub», «hada khoya Amine»,
    «3a9el 3la mama»; ask «chkoun ana?» / «wach 3reftini?».
  - Or Settings → Memory → **Family faces** (front camera, 5 pictures, name, relation;
    add pictures / delete / delete all; on/off switch).
  - Recognition only runs when someone is enrolled, the switch is on and the eyes are on.
- **Diary "nhar lyoum"** (`lib/features/diary/diary_book.dart`): counts chats (never the
  words), games won/lost, songs, tricks, who came, football. Encrypted (`mimo_diary.enc`),
  30 days. Optional photos (off by default) when a family member arrives, max 4 a day.
  «chno drna lyoum?» answers on the phone; between 20:00 and 22:00 MIMO tells the day once
  on its own (if ≥ 3 things happened, not in Calm / quiet hours).
  Settings → Memory → **Diary**: switches, day cards, photos, delete day / all.
- **Dreams** (`lib/features/diary/dreams.dart`): made at night (asleep after 21:00, or
  before 05:00) from Moroccan places, people of the day, favourite team, songs; told once in
  the morning (05:00–13:00); «chno 7lamti?» answers for 2 days.
- The AI gets a short app-state note (who is here, today in numbers, last dream).
- Android: `noCompress "tflite"`, R8 rules for TensorFlow Lite.
- Tests: `test/unit/step5_memory_test.dart` (45), `chat_controller_test.dart` (+2).

## v3 step 6: Together (focus, MIMO friends, offline core) (NOT VERIFIED on a phone)

- **Focus / pomodoro** (`features/focus/`): "yallah nrkkzo", "pomodoro 50 d9i9a",
  "bghit n9ra", "ch7al b9a?", "w9ef tterkiz". Work/break lengths in
  Settings → Together (default 25/5, 4 rounds). While working MIMO keeps quiet
  (no remarks, Morocco alarms, hums, sensor talk, friend chats); round ends are
  announced with a sparkle / dance and written to the diary. The session
  survives an app restart. Countdown chip on the face (long-press = stop).
- **MIMO friends** (`features/friends/`): two phones on the same Wi-Fi (or one
  phone's hotspot) find each other by UDP broadcast on port 47820 (also the
  x.y.z.255 subnet broadcast, for hotspots), with a Wi-Fi multicast lock on
  Android. No Bluetooth scan permission needed. Only the robot name, a random
  8-hex id and script/step numbers are sent; no audio, no conversation text.
  Each phone speaks its own lines with its own voice (6 scripts: greet,
  riddle, joke, football, dance, tea). New friend → hello after 3 s; then a
  chat about every 10 min if MIMO may talk by itself and is not in Calm mode.
  "hder m3a sa7bek", "goul l sa7bek nokta", "chte7 m3a sa7bek", "fin sa7bek?".
  The user speaking ends the chat; wake-by-name is paused while two MIMOs talk.
- **Offline core**: an "offline mode" switch (Settings → Internet) makes
  everything see "no internet" (no request leaves the phone); "chno t9der dir
  bla internet?" lists what still works; sums on the phone ("ch7al 7 f 8");
  the device recogniser asks for Android's on-device model when offline (falls
  back if the language pack is missing).
- Fix: Moroccan answers (prayer, Hijri…) follow the MoroccoDay clock.
- Tests: `step6_focus_test`, `step6_friends_test` (two links over a fake
  network), `step6_udp_test` (real UDP on one machine), `step6_intents_test`,
  plus chat controller and connectivity cases.

### Step 6 follow-up (2026-12-15): MIMOs that see each other, timer countdown, Wi-Fi diagnostics
- User report: two phones did not find each other; a timer showed no numbers.
- **Robot meet** (`features/friends/robot_meet.dart`): when the eyes' AI
  reaction says `robot_friend` (another phone showing a MIMO face, new value
  in `/v1/vision/react`), MIMO opens the mic, listens 1.5–4 s (maybe the
  other one is already talking), then says an opener ("MIMO! … ana X, robot
  b7alek") and keeps a real conversation: each phone hears the other through
  its mic, its AI answers (app_state says "ROBOT FRIEND MODE"), up to 8 lines
  or 3 min, then goodbye; 10 min cooldown for the camera. A MIMO that hears
  "ana robot b7alek" answers as well. "hder m3a sa7bek" with nobody on the
  Wi-Fi starts the same in-person chat. Needs internet on both phones; no
  link between the phones. Words of the other robot skip local commands.
- Wi-Fi link: first hello even in Calm mode, retry every 30 s, settings show
  the phone's Wi-Fi address and packets sent/received (+ hint when nothing
  arrives: router isolation → hotspot or camera).
- Timers: countdown chips on the face (tap = cancel), "(⏱ 05:00)" in the reply.
