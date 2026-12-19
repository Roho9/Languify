# Languify design and learning notes

## Start with what the learner understands

A receptive bilingual may follow a conversation at home yet need time to form an answer. On the language step, offer one exchange before asking for any microphone, account or AI setup. Keep the instructions in English and give all seven languages the same path through the exercise. **Learn → Family replies** always opens it. Home also offers a first conversation when this language’s journal is empty.

The first exchange takes place at the dinner table. For example, the learner hears or reads *तुम्हें क्या चाहिए?* (*Tumhein kya chaahiye?*), explores *chaahiye* in the offer and changes perspective from *tumhein* to *mujhe* in *Mujhe paani chaahiye.* The exercise asks the learner to build the reply, compare it with one example and try again from memory. The five other situations cover planning a visit, a call from home, catching up after work, missing a detail and planning a celebration.

- **Listen or read.** When a matching voice is available, **Listen before reading** hides the written question until requested. The written path works offline without a voice or a speech recognition model.
- **Save in context.** A lesson entry includes the word or phrase, the original question, the meaning and an example reply. An existing match keeps its original context. Reuse the six expressions alongside 15 everyday words and phrases in the starter deck for each language.
- **Practise saying it.** Compare the tile order with one possible reply. Other orders may be valid. After hiding the answer, the learner can mark whether they needed a hint. Learn offers another try for an exchange marked with help. This self-check uses no microphone.
- **Return to it.** The globe on Home and **Profile → Practice language** change the active language. Reset the practice screen, stop playback and end active listening. Keep each language’s self-ratings, goals, display settings, practice record and reply checks separate. Vocabulary can show multiple languages, so render each entry using its own language.

## Writing systems

| Language | Reading and layout checks |
|---|---|
| French | Keep accents, apostrophes and French punctuation. Use one spelling for display and practice. |
| Hindi | Pair Devanagari with Latin readings. Check vowel signs, consonant clusters and the speaker forms in each reply. |
| Malayalam | Keep script and Latin readings legible at large sizes. Check family register and regional vocabulary. |
| Mandarin Chinese | Show Simplified Chinese and Pinyin with tone marks. Build replies from spaced Pinyin chunks so a whole Chinese sentence doesn’t become a single tile. |
| Modern Standard Arabic | Right-align the Arabic line. Keep the reading, English explanation and controls legible left to right. Review punctuation, hamza and ʿayn. Make the distinction from home dialects visible. |
| Spanish | Use Latin American examples and retain accents, ñ and opening question marks. Display the spelling once. |
| Tamil | Use familiar spoken examples with Tamil script and a Latin reading. Check spelling and pronunciation against the intended family context. |

Let learners choose their first line and hide the original script where there is a separate reading. Keep meanings accessible in English. The same interaction should work for a learner who recognizes a spoken question but cannot yet read the script. See the [language guide](MULTILINGUAL.md) for the scope of each variety.

## Review and feedback

FSRS schedules reviews after the learner grades recall. Due words come first, then new words. The initial queue allows up to 10 new words and 30 total before repeat attempts. Quiz uses the current journal when it can form unambiguous four-choice prompts. Otherwise it labels the starter set. A starter quiz never creates vocabulary entries. Listening items require a language voice and explicit playback.

**Learn → Skills** shows practice estimates. **Quick check** can record a listening result from multiple-choice questions. Treat spoken attempts and text matches separately. A mismatch can reflect recognition errors, dialect or spelling. Neither pronunciation accuracy nor a gain in fluency has been established.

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

Have speakers of each target variety review the authored material for relationship, register, region, naturalness, meaning, spelling and reading. Review generated explanations separately. Both reviews are pending.

Run LanguifyUITests with API access disabled. Inspect the actual test attachments for all seven languages, consent cancellation, starter quizzes, journal, flashcards and the large-text language screen. Test dark appearance, the largest accessibility size, Reduce Motion and VoiceOver on hardware. Check wrapping, focus order, touch targets, scrolling, script pronunciation and the written path when a voice is unavailable. Confirm that a learner can skip microphone setup, save an expression, switch languages and back, review it, then remove it without network permission. Test definitions and compilation alone provide no visual evidence.
