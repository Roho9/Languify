# Languify design and learning notes

## First experience

A learner can choose Tamil or Malayalam and try an offline family exchange on the language step. Home and Learn also open Family replies. A relative asks a question, the learner asks about one expression, saves it if useful and builds a spoken reply. Saving creates a regular journal entry with lesson provenance. A matching word already in the journal keeps its original context. The examples are written practice material. They have no microphone, AI, account or speech-model dependency.

The six dinner, visit and phone exchanges are drafts for Tamil and Malayalam speaker review. Before release, ask reviewers to check spoken register, relationship, region, naturalness, spelling and transliteration. The exercise compares one example order. Other word orders can be valid. A recognition mismatch can reflect the recognizer, language variety or spelling. Only multiple-choice listening checks produce measured results in Progress. No fluency gain or pronunciation accuracy has been established.

Review uses the existing FSRS scheduler. Due words come first, then new words, with the existing limits of 10 new and 30 total before repeat attempts. The learner grades recall after seeing an answer. The quiz uses journal material when it can form unambiguous four-choice prompts and falls back to a labeled starter set otherwise. A starter quiz never creates vocabulary entries. Listening items require explicit playback and a language voice.

## Visual system

The speech-bubble and waveform motif carries through from the existing catalog icon to native speech symbols. A separate [ribbon icon proposal](brand/README.md) retains the motif. It is outside the app bundle pending founder review. Keep illustrated onboarding examples visually distinct from live status. Only the real capture state should show input levels.

| Element | Choice |
| --- | --- |
| Accent | Asset catalog AccentColor, blue in light mode and light blue in dark mode. Semantic foregrounds for text. |
| Page | DesignTokens.pageInset 24 pt for onboarding and review surfaces, 16 pt inset on standard screens, 560 pt maximum onboarding reading width. |
| Surface | Card uses secondary background, 18 pt inset, 24 pt continuous radius and 12 pt internal spacing. |
| Text | Dynamic Type large title for landing and recall, title 3 for phrases, headline for prompts, body for explanations and footnote for supporting detail. |
| Actions | Native prominent glass for the next action and glass or bordered controls for secondary actions. Aim for 44 pt minimum targets. |
| Feedback | Labels and symbols carry meaning alongside color. A selection haptic accompanies a reviewed card. Respect Reduce Motion for waveform and reveal transitions. |

## Review before shipping

Run LanguifyUITests with API access disabled. Inspect the test attachments, including Tamil and Malayalam offline replies, the consent cancellation paths, starter quiz, journal, flashcards and large-text language screen. Repeat in dark appearance, at the largest accessibility size and with VoiceOver on hardware. Listen for correct script pronunciation, check bilingual wrapping, focus order, interactive targets and scroll reachability. Confirm a person can skip microphone setup, save a dinner-table expression, review it, then remove it without any network permission. Screenshot collection and assistive-technology testing require an actual running app. Test definitions and compilation alone provide no visual evidence.
