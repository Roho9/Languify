# Languify privacy notice · draft

This draft describes the guest build. Before publication the founder must supply the operator’s identity, support and privacy contacts, effective date, launch regions, approved provider and retention terms. Confirm the notice against real traffic, backups, iCloud behavior and any regional or age-specific obligations. Do not publish it as an approved policy.

## Before a conversation

Explain who will hear the conversation, what the app will process and whether you plan to share text, save words or sync them. Obtain everyone’s agreement before starting, including new participants. Stop if anyone objects. Microphone permission on your phone cannot grant permission for anyone else.

Live Rewind begins in the app. Check the app’s listening status and the iPhone microphone indicator. It may continue with the screen locked. Pause stops new capture and keeps recent speech available. Stop ends capture and clears the rolling window. A shortcut can open Rewind or ask about an active session. Siri has its own audio route. Use Silent in private settings. A pronunciation button plays through the current output.

## Audio and text

Languify holds a rolling window of 30, 60 or 120 seconds in memory. It processes speaking exercises separately for up to 20 seconds. Speech recognition runs locally when the device supports the selected language and its model is installed. Languify does not upload or write conversation audio to disk. A snapshot can remain in memory while an explicit request is processed. Stopping cancels ordinary pending Rewind work. A separate **Stop and suggest words** action intentionally processes the last window when enabled.

With AI off, a supported phone can show the local transcript. Enabling AI permits Languify to send text through its service to the processor named on the consent screen. This can include the recent transcript and speech alternatives, question, hint, language, skill ratings and up to 20 recently saved transliterations. Suggestions use a recent window and known words. Tutor turns share relevant practice text and history. Lessons share selected words and meanings. Saved context sentences are excluded from lesson requests.

AI permission starts off. Turn it off under Profile → Privacy & consent to stop listening and cancel pending work. Languify cannot recall data already transmitted. The operator must disclose the processor’s actual use, retention and exceptions before real conversations are enabled. Do not use personal conversations in development builds.

## Storage, control and deletion

- Words, saved example or context sentences, corrections and reviews are stored locally. Profile → Your data can enable sync with your private iCloud account. Changes to sync take effect on relaunch. Disabling sync leaves existing cloud copies. Check synced devices and cloud storage when deleting.
- Your self-ratings, practice goals, display choices, skill estimates, assessments and self-reported reply checks stay on the phone for each language. The account, usage limits and AI permission apply across languages. Changing languages ends the current listening session. Credentials are stored in the device Keychain. The service handles an installation identifier, pseudonymous account identifiers, session records and usage for authentication, limits and abuse prevention. The current backend does not persist prompts, transcripts or answers. Hosting, gateway and model retention require separate confirmation.
- The API sweeps expired sessions and reservations and previous UTC days’ usage at startup and hourly. Sessions normally expire after 30 days. User-requested deletion removes current service records. Server failure can leave credentials on the phone for retry. Check separately for identities at a previous service.
- Edit, favorite or remove individual words. Turn off automatic saving under Profile. The JSON export covers every language. Deleting learning history clears reviews, skill progress and reply checks across languages while keeping words, preferences, self-ratings and goals. Delete all data also clears the journal and settings. Shared copies are under the recipient’s control. Discard exports after use. Account deletion does not cancel an App Store subscription.
- There are no advertising or tracking SDKs in this source tree. Notifications are local and optional. Avoid including conversation details in support requests.

See the [review worksheet](APP_STORE_RELEASE.md) and [threat model](SECURITY_REVIEW.md) for outstanding verification.

## Separate Debug experiment · Conversations

The guest notice above does not authorize a call. Only a prearranged pair of consenting adult test operators using invented exchanges may enable this experiment. No external testers or discovery. Confirm everyone present agrees. Each device must accept the invitation and explicitly join each time. The partner hears live speech and can record externally. Leave immediately if anyone objects.

A separate encrypted voice path passes through a private TLS relay. Its operator can see addresses, account, language, goal, roles, consent state, signals, frame sizes and timing. Only endpoints with the separate pair key should be able to hear the voice. Exchange that secret directly, independently of the relay. No recording, server listener, remote transcription, third-party AI or reuse of Live Rewind samples, permissions or history. A visible active call, mute and immediate local stop are required. Preserve Rewind’s local-only boundary.

Coaching starts off. Both must opt in for the session. Each device may briefly hold and transcribe its own outgoing speech in bounded memory for private feedback. Withhold uncertain evidence. Leaving, revoking or losing session authority cancels pending analysis. A peer can only be notified once the relay sees the change. Already heard speech and delivered results cannot be recalled. Finish on both sides to release private review. Progress retention is separate and optional. Only a deliberate save can put a practice phrase into Vocabulary and its existing sync, export and deletion lifecycle.

### What remains after the private test

A connection needs a personal invitation. Only a digest is held in the operator’s protected, backup-excluded roster. The separate pair key and invitation are entered at runtime and are never intentionally persisted by the app. A permanent pairing stop prevents rematches across restarts. Reporting also stores the reporting slot and first UTC day for human triage for 30 days, purged on open, hourly while running and by the operator when offline. It contains no allegation text or recording. The [operator](../backend/pilot.md#safety-operations) must have a separate contact channel and cannot infer what was said from this record.

Only a deliberate history action stores a local reference, date, skill, goal and use of help. The device-only Keychain holds at most 30 observations per account and course, pruned after 30 days on next access. A separate signed-in history export omits the account, other participant, quotes, credentials and room. Learners can remove entries and the suggestion recalculates. Correcting a mishearing removes its evidence. Edited text cannot earn progress. History resets and app deletion controls clear local pilot observations across courses. Removing an app may leave Keychain entries. Use **Delete pilot account** in Conversations while connected to erase the separate verifier and local profile. Confirm completion before relinquishing the invitation. Safety retention and saved journal phrases are separate. No production retention practice changes.
