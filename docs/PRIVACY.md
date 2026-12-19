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
