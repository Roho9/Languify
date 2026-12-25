# Real-device validation checklist

Logic tests, simulated rewind responses and UI test definitions do not establish device behavior. Everything below needs real hardware and **has not been performed yet**. Record device, iOS version, AirPods model, result and notes for each row. Do not mark a row passed without running it.

Device: ______ iOS: ______ AirPods: ______ Build: ______ Date: ______

## A. Capture and buffer

| # | Step | Expected | Result |
|---|---|---|---|
| A1 | Prepare an installed language model, tap Start Listening and confirm agreement | After permission only, orange mic indicator and real input. Check Live Activity when enabled | |
| A2 | Speak for 3 minutes with a 60 s window, then ask "What was just said?" | Answer covers only the last minute | |
| A3 | Start, lock the phone for 2 minutes while someone talks, unlock, ask | Speech from the locked period is answered | |
| A4 | Stop, then ask from the app | "Not listening"; buffer gauge gone | |
| A5 | Change window 60 to 30 s during a session | Gauge caps at 30 s, capture continues | |
| A6 | Background the app, open another app for 5 minutes | Session continues (indicator stays) | |
| A7 | Revoke mic permission in Settings mid-session, return | Session fails cleanly with an explanation | |
| A8 | Memory in Xcode gauges over a 30 minute session | Record idle, capture, recognition peak and post-stop footprint. Only the largest ring sample storage is 3.84 MB | |
| A9 | Battery over a 60 minute session (Settings, Battery) | Record % used | |
| A10 | Cancel participant alert, then test Stop during permission prompt and grant late | No capture, late reply ignored | |
| A11 | Deny mic, retry after enabling in Settings, then change windows on Profile | Recoverable status and matching buffer duration | |
| A12 | Stop during ASR, connection setup, AI response and clarification | No new upload after stop, stale response, spoken answer or saved entry | |
| A13 | Disable AI during ASR, change language and delete while a request is running | No stale upload or journal repopulation. Recheck after relaunch | |
| A14 | Enable suggestions and try normal Stop, widget Stop and Stop and suggest words | Only explicit suggestion action sends final text. No audio payload. Stop ends capture immediately | |
| A15 | Leave speaking practice during prompt, capture or recognition. Also let the 20 second timer expire | No recording outside the practice screen, delayed result or automatic Live Rewind start | |
| A16 | Extend 30 to 120 seconds, enable automatic saving or enable suggestions while listening | End the session. Fresh participant agreement is required before restarting | |

## B. Siri

| # | Step | Expected | Result |
|---|---|---|---|
| B1 | Locked, app not running: "Siri, start Languify" | Unlock and open Rewind. No mic before in-app confirmation | |
| B2 | "Siri, stop Languify" | Live Activity ends, buffer cleared | |
| B3 | During a session someone says a sentence with an unusual word; "Siri, ask Languify what that word meant" | Local unlock required. In private modes check Rewind for result. Repeat in Spoken mode and check autosave preference | |
| B4 | Same for "what that sentence meant" and "how to respond" | Correct kind of answer | |
| B5 | Two unfamiliar words in a row, ask about "that word" | In Spoken mode check clarification and expiry. In private modes no options spoken | |
| B6 | After B3, keep talking for 30 s, then ask from the app | Capture resumed after Siri (record whether it did) | |
| B7 | Measure time from end of the Siri phrase to the start of the answer | Record seconds; note transcription and explanation ms from Console logs (`app.languify` rewind) | |
| B8 | Live Activities disabled for Languify, then "Siri, start Languify" | Opens Rewind, no recording. Check visible in-app status if started manually | |

## C. AirPods and routing

| # | Step | Expected | Result |
|---|---|---|---|
| C1 | Adaptive mode, AirPods in, ask before and after confirming output | Silent before confirmation. Verify only AirPods afterward | |
| C2 | Check Control Center route during a session with AirPods | Input stays iPhone microphone; output AirPods | |
| C3 | Remove both AirPods while an answer is being spoken | Speech stops; nothing plays from the speaker | |
| C4 | Adaptive mode, no headphones | Answer shown on screen only | |
| C5 | Spoken mode, no headphones | Answer through the speaker | |
| C6 | Bluetooth disconnect and reconnect mid-session | Confirmation expires. Check route and microphone before resuming | |
| C7 | Car, Bluetooth speaker, USB and mirrored routes | No automatic private answers without a confirmed single headphone output |

## D. Speech models and languages

Repeat D1–D10 for each row of the [language matrix](MULTILINGUAL.md). Use invented prompts and an empty test profile. Record locale, actual voice, route and app revision with each result.

| # | Step | Expected | Result |
|---|---|---|---|
| D1 | Select the primary locale in setup or Profile. Try the optional English model separately | Record each installed, unavailable or unsupported locale. Missing primary model blocks capture | |
| D2 | Ask about a word in the dinner exchange | Record actual script, check word, reading, register and meaning | |
| D3 | Add a familiar English word to a family question | English kept, target expression explained. Repeat without English model | |
| D4 | Airplane mode, ask a question | Transcript shown, offline message, retry works when back online | |
| D5 | Pronunciation practice on 5 saved words | Compare recognized words with actual speech. Avoid treating recognition as a pronunciation grade | |
| D6 | Play a saved expression with and without a matching voice | Correct language, or a clear unavailable message and no English fallback | |
| D7 | Select How to reply. Disconnect headphones while hearing the English summary, at the transition and during the reply | Under Headphones only nothing moves to the speaker. Reconnect and confirm the route again. Stop cancels both stages | |
| D8 | Switch during capture, download and a pending explanation, then switch back | No stale recording, result, queued voice, journal entry or resumed capture. Active model remains protected | |
| D9 | Save a word, mark a reply, change reading order, switch and relaunch | Restore each profile. Review stays with the selected language. Export includes all. Clear history and confirm no reply checks or scores survive in any profile | |
| D10 | Review with VoiceOver and accessibility text sizes. Try native, reading and English first | Check Arabic direction and punctuation, Hindi and Indic vowel signs, Mandarin tones, Spanish and French accents. One spelling for Latin languages | |

## E. Interruptions

| # | Step | Expected | Result |
|---|---|---|---|
| E1 | Incoming phone call during a session | State "Mic in use by iOS"; questions about earlier speech still work | |
| E2 | Call ends | Resume if allowed or display Paused with Resume control | |
| E3 | Start a voice memo during a session | Interruption handled, no crash | |
| E4 | Use Settings developer Reset Media Services during listening and pause | Cleared session, microphone off, fresh consent needed |
| E5 | Pause while an answer is being generated | No capture until explicitly resumed. Check activity and answer privacy |

## F. Accounts, sync, purchases (paid team)

| # | Step | Expected | Result |
|---|---|---|---|
| F1 | Use as guest, then Sign in with Apple | Usage today carries over | |
| F2 | Enable iCloud sync on two devices, relaunch both | Words appear on both | |
| F3 | Sandbox purchase monthly | Premium immediately; backend `/v1/usage` shows premium | |
| F4 | Restore purchases on a second device | Premium restored | |
| F5 | Delete all data | Journal empty, signed out, server usage gone | |

## G. Accessibility

| # | Step | Expected | Result |
|---|---|---|---|
| G1 | VoiceOver through onboarding, Rewind, a flashcard session | Every control labelled, order sensible | |
| G2 | Largest Dynamic Type size | No clipped text in cards | |
| G3 | Reduce Motion | Waveform does not animate | |
| G4 | Start Quick Check, play a word if available and change language in Profile. Repeat during speaking practice | Prior audio stops. Learn reopens with the new language and no previous questions, prompts or partial score. | |

## H. Conversations · private Debug only, physical checks pending

Use the [operator runbook](../backend/pilot.md) for controlled, explicitly consenting endpoints, isolated test profiles and invented speech. No recordings, private identifiers or bypass of certificate checks. Use two iPhones in acoustically separate rooms. Perform H1–H9 per course, both roles and both tasks.

| ID | Exercise | Stop or pass criterion |
|---|---|---|
| H1 | Normal build and Debug without opt-in, then enable and inspect Home, Learn and Profile | No room traffic, new mic or call UI until enabled. Offline Family replies still works. Check large text, Reduce Motion, VoiceOver focus, Arabic line direction and active capture announcements. |
| H2 | Wrong invitation, invalid certificate, absent or blocked peer, mismatched goal, duplicate socket, decline, expiry, one acceptance or readiness only | No voice, no fallback to guest, visible recovery. After a delayed iOS grant, cancellation wins. |
| H3 | Start Rewind then try a call. Reverse, including Siri, practice mic and pronunciation | Single audio owner, no mixed capture or automatic private playback. Stop and recheck A, B and C cases after teardown. |
| H4 | Two independent, distinct test phrases. Test all four consent combinations, helper, missing model, speaker, wired and AirPods HFP | Only two opt-ins with a local headset can produce learner observations. No partner words enter review. Confirm echo, overlap, quiet starts, dropped negatives and uncertain alternatives cause abstention. No pronunciation grade. |
| H5 | Rapid mute cycles, background, lock, incoming phone call, Bluetooth loss, reroute, media reset | Stop outgoing frames and analysis on mute. Leave immediately on route loss or interruption. Fail any unintended speaker audio. No restart from a stale callback. |
| H6 | Disconnect, high loss, stall, Wi-Fi change and reconnect. Send old grants, frames and actions | No replay. No media until both rejoin, new epoch, coaching off. No queued stale audio or old review. Record setup, lag and recovery p50/p95 and sample sizes. |
| H7 | Finish vs discard, revoke during recognition, peer withdrawal during loading, cancel a repeat while the peer still reviews, stale model completion, language or account change | Immediate local media stop. Only two finishes permit review. No late card, speech, export, model write or progress after cancellation. Cancelling a repeat preserves the partner’s review. Withdrawal stops pending work for both. Measure finish to first useful feedback separately. |
| H8 | Hide hint, request help, finish, edit, retry, keep, remove, save, reopen, export, reset | Distinguish assisted turns and edits. Keep example only in selected Vocabulary with FSRS, no transcript. Verify a new Keychain identity cannot open old progress and expired evidence disappears on next access. |
| H9 | Abuse with coaching off, block/report during and after call, restart, retry entry, kill relay, delete disposable account | Stop immediately. Verify the permanent stop, restricted report data, operator contact, appeal, expiry and honest incomplete-deletion state. No grading or new pairing while blocked. |
