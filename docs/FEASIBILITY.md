# Feasibility: Live Rewind, Siri and AirPods

The table records prior feasibility work on 2026-10-21. Its platform and build details are historical. The current implementation differs, especially for Siri, recording consent and playback. No physical-device results were established by the 2026-12-15 code review.

For current scope, see the [seven-language guide](MULTILINGUAL.md). Recheck primary recognition, optional English, matching voices and AirPods output on the intended iPhone for each language.

## Evidence gathered

| Test | Result |
|---|---|
| `SFSpeechRecognizer.supportedLocales()` (legacy API) | No `ta-IN` or `ml-IN`. Only `en-IN`, `hi-IN`. The legacy API cannot serve Tamil or Malayalam. |
| `SpeechTranscriber.supportedLocales` (iOS 26 / macOS 26 `SpeechAnalyzer`) on this Mac | Includes `ta-IN`, `ml-IN`, `en-IN`. `DictationTranscriber` does not include ta/ml. |
| Transcribed synthetic Tamil speech ("நான் நாளைக்கு சென்னைக்கு போகிறேன். உனக்கு என்ன வேணும்?") with `ta-IN` | Output: `naan naalaikku chennaikku poagiraen unakku enna vaenum`. Correct words, **romanised (Latin) output, not Tamil script**. 0.58 s wall time. Per-token confidence 0.64 to 0.99 via the `transcriptionConfidence` attribute, plus alternatives. |
| Tamil-English code-switch ("நான் இன்னைக்கு office meeting முடிஞ்சதும் வீட்டுக்கு வரேன், சரியா?") | `naan innaikku office meeting mudindiyathum veettukku varaen sariyaa`. English words kept as English. 0.51 s. |
| Same audio through `en-IN` | `Nani office, meeting, Mudindyadum, Bituk, Barin, Sariya.` with confidence 0.04 to 0.51. Useful only to confirm English words. |
| `SpeechTranscriber` locales in the **iOS 26.5 Simulator** | Reports `ml-IN` and `en-IN` as unsupported (see Live Rewind screen). Transcription must be validated on a physical iPhone. |
| `AVSpeechSynthesisVoice` on this Mac | Tamil voice "Vani" (`ta-IN`) present. No Malayalam voice. iOS device availability unverified; the app detects and labels a missing voice. |
| `AudioRecordingIntent` (AppIntents, iOS 18+) | SDK doc comment: "you must start a Live Activity when you begin the audio recording and keep it active as long as you record audio. If you don't start a Live Activity, the audio recording stops." |
| App Shortcuts extraction | Build produced `Metadata.appintents` with 8 intents and 7 App Shortcuts (phrases listed in [SIRI_COMMANDS.md](SIRI_COMMANDS.md)). |
| Liquid Glass APIs | `glassEffect(_:in:)`, `GlassEffectContainer`, `glassEffectID`, `.glass` / `.glassProminent` button styles, `buttonSizing(.flexible)`, `tabBarMinimizeBehavior`, `tabViewBottomAccessory` (the `isEnabled:` variant needs iOS 26.1) all present and used. |

## Current implementation and verification limits

Checked the Xcode 26.6 iPhoneOS 26.5 Swift interfaces for AppIntents and Speech and the AVFAudio route headers. These establish API availability. They cannot establish hardware behavior. Run the [device matrix](TESTING_CHECKLIST.md) before making product claims.

| Capability | What the code does | Still required |
|---|---|---|
| Consent and microphone | Foreground button asks the learner to obtain agreement for this session. Permission and model checks are cancellable. A late grant cannot restart a stopped session. | A1, A7, A10, A11. Confirm actual mic indicator and no input after cancellation. |
| Rolling window | 16 kHz mono Int16 for 30, 60 or 120 seconds. The maximum sample array takes 3,840,000 bytes. Float snapshots, conversion, recognizers and synthesis have separate memory costs. Tap generation prevents writes after stop. | Test real capture, gaps, route changes and memory under load. |
| Speech | Check [hardware availability](https://developer.apple.com/documentation/speech/speechtranscriber/isavailable), [locale equivalence](https://developer.apple.com/documentation/speech/speechtranscriber/supportedlocale%28equivalentto%3A%29) and installation before capture. Indian English is optional. No raw-audio upload fallback. | Test natural Tamil and Malayalam, returned script, regional variants and mixed English. Without the primary model use offline family practice. |
| Start, ask and stop | [Start opens Rewind](SIRI_COMMANDS.md). Questions request local unlock. Live Activity exposes status and Stop. No conversation text is sent to the widget. | Check actual shortcut registration, timing, interruptions and locked-device behavior. |
| Background | Requests [playAndRecord](https://developer.apple.com/documentation/avfaudio/avaudiosession/category-swift.struct/playandrecord) and audio background mode for a user-started session. | Measure actual continuation and restoration. Keep the app open if interrupted. |
| Interruptions | Keep the window during Siri or calls. Without resume permission the session pauses. A [media-services reset](https://developer.apple.com/documentation/avfaudio/avaudiosession/mediaserviceswereresetnotification) discards the session and requires a new user start. | Test reset while listening, paused, requesting access and interrupted. |
| Headphones | Prefer built-in input and request A2DP. For automatic in-app answers, private modes accept one wired headphone output or an explicitly confirmed Bluetooth route. [Route changes](https://developer.apple.com/documentation/avfaudio/responding-to-audio-route-changes) invalidate Bluetooth confirmation on output loss or change and request immediate speech stop. Explicit pronunciation taps use current output. | Actual routing and any leakage during disconnect need hardware tests. Use Silent for sensitive conversations. |
| Text and AI | Consent is checked after transcription. Stop, deletion, language change and revocation invalidate pending rewind work. Sent requests cannot be recalled. Only the separate opt-in Stop and suggest words action takes a final snapshot for local transcription and shares text for suggestions. | Check provider identity and retention, payload minimization, latency, quota, poor connectivity and cancellation. |
| Practice | Speaking attempts are exclusive with Live Rewind. They stop after 20 seconds or on leaving the foreground. The recognizer provides practice feedback, without a validated pronunciation score. | Verify voice assets and scoring limitations with speakers of both languages. |

Custom wake words, access to Siri audio, continuous background operation, exact invocation matching and simultaneous microphone ownership are outside the product contract.
