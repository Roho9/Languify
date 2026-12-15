# Siri and App Shortcuts

These phrases are examples from `LanguifyShortcuts`. iOS decides matching, authentication, timing, execution and output route. Registration and real microphone behavior need a signed iPhone test for each release.

| Example | Action | Expected behavior |
|---|---|---|
| “Start Languify” | Open Live Rewind | Requests local unlock and opens Rewind. Tap Start Listening and confirm participant agreement in the app. |
| “Stop Languify” | Stop Listening | Asks the app to stop and clear the window. The Lock Screen Stop button uses this same intent. |
| “Ask Languify what that word meant” | That Word | Asks about the most recent unfamiliar word. |
| “Ask Languify what that sentence meant” | That Sentence | Requests a natural English meaning. |
| “Ask Languify what was just said” | What Was Said | Requests a summary. |
| “Ask Languify how to respond” | How to Reply | Requests suggested replies. |
| “Tell Languify which word” | Answer Languify | Supplies a hint for a pending spoken clarification. |

The free-form Ask Languify action can also be selected in Shortcuts. In-app questions work without Siri.

## Privacy and recovery

- Questions require local unlock and an active session. Siri may interrupt capture. The preceding buffer remains available during an interruption. Resume manually if iOS does not restore the microphone.
- In Silent, Adaptive or Headphones only, Siri gets a generic status. Open Rewind to see the outcome. Only Spoken mode permits returning conversation content to Siri, including clarification options. Siri may use the speaker.
- Spoken clarification context expires after two minutes, on session end or when output preference changes. In-app follow-ups and retries require the same session.
- Stop sends no suggestion request. Live Activity content contains status, duration, language and start time. It excludes conversation content.
- If access, recognition or timing fails, open Rewind. Confirm the visible microphone state and use its in-app controls.

Apple documents [foreground modes](https://developer.apple.com/documentation/appintents/appintent/supportedmodes), [local authentication](https://developer.apple.com/documentation/appintents/intentauthenticationpolicy) and the [Live Activity requirement for AudioRecordingIntent](https://developer.apple.com/documentation/appintents/audiorecordingintent). The start shortcut uses a foreground navigation intent. It cannot start a recording in the background.
