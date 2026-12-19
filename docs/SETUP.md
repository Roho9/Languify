# Setup

For the simulator, use Xcode 26, an installed iOS 26 iPhone runtime and XcodeGen. The test script also uses Python 3. The optional backend needs Node 22.17.1 or a reviewed later 22.x patch. The app targets iPhone. No signing, account, microphone or backend is required for the simulator’s offline journeys.

## Local app

```sh
xcodegen generate
open Languify.xcodeproj
```

Choose the Languify scheme and an iPhone simulator, then press ⌘R. The English interface supports offline practice in French, Hindi, Malayalam, Mandarin Chinese, Modern Standard Arabic, Spanish and Tamil.

1. Choose a language during setup and try a reply. Reveal a word, save it and build an answer. Hide the example, choose **I needed a hint** and finish setup with AI off.
2. Open **Learn → Try again from memory** and check the same conversation. Review the word in **Learn → Flashcards**. Look for its original sentence in **Vocabulary**.
3. Use the globe on **Home** to choose another language. Confirm the new language has its own practice progress and starter quiz. Switch back and confirm the saved word, review and request for another try are still there. **Profile → Your data** includes progress across languages in the export.

Run `scripts/test-ios.sh` from the repository root for the simulator suite. The script disables API, account and store access. The UI journeys use isolated storage. Check the exported test attachments for each language and review the [writing system checks](DESIGN.md). Simulator results cannot establish speech model availability or routing on a phone.

## Development server

```sh
cd backend
npm ci
cp -n .env.example .env
```

Replace the development token secret with at least 32 random bytes. Use a local generator such as `openssl rand -base64 48` and keep it out of Git and logs. Match the template’s 55,000 ms Ollama timeout and 3,000 ms maximum queue wait. The development store defaults to memory. Use a private writable SQLite path to test restarts. `APP_STORE_ENVIRONMENT=Xcode` belongs only in development.

Install and run Ollama with a local model, then run `npm run dev`. The default model is Gemma 3 27B. Check `http://127.0.0.1:8787/healthz` from the Mac. To connect a phone, bind `HOST` to the Mac’s trusted LAN interface. Limit access to that phone. Keep the model server on loopback. Prefer a private HTTPS endpoint. HTTP development is for invented inputs only, subject to iOS network policy.

From the repository root copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` without replacing an existing configuration. Set the team, URL, processor and retention together. Use `https:/$()/` before the hostname so xcconfig preserves the slashes. An omitted URL or provider disables online features. For a personal team, set the following Debug overrides. For an offline phone test, also leave `LANGUIFY_API_BASE_URL` empty.

```xcconfig
LANGUIFY_ENTITLEMENTS = App/Resources/Languify-Basic.entitlements
LANGUIFY_ENABLE_ACCOUNT = NO
LANGUIFY_ENABLE_STORE = NO
```

Regenerate with XcodeGen and rebuild. Keep API credentials only on the server.

## Hardware and distribution

Select a connected iPhone running iOS 26 or later, configure the development team for both targets and run the Languify scheme. Use invented speech only for this check.

1. Pick a practice language. In **Profile → Speech models**, check the selected language and download its model if offered. English is optional for mixed speech. An installed playback voice and a recognition model are separate capabilities. If you run out of model slots, use **Other speech models** to release an unused reservation. A later switch may require another download.
2. Leave AI off, choose **Profile → Answers → Silent** and open **Rewind → Start Listening**. Get everyone’s agreement first, confirm in the app and grant microphone access. Say the first [example question](APP_STORE_RELEASE.md#questions-for-an-invented-speech-test) for this language. Tap **That sentence**, check the local transcript, then tap **Stop** and check the microphone indicator.
3. For an online test, check the service configuration, processor and retention notice. Enable text sharing only with everyone’s agreement. For AirPods, choose **Headphones only**, start a new session, verify the connected output and confirm it in Rewind. Repeat the invented sentence, tap **How to reply** and check that the answer stays on the intended route. Stop if there is unexpected playback.
4. Repeat for each language and device being evaluated. Check that switching languages during a session ends listening and clears the window. Record unsupported models, unavailable voices, transcription, explanation quality and Bluetooth behavior separately in the [device matrix](DEVICE_VALIDATION.md).

A start shortcut opens the app. Test Siri with [the supported alternatives](SIRI_COMMANDS.md). Never promise locked capture, seamless microphone sharing or headphone routing based on a simulator.

The guest distribution configuration uses `App/Resources/Languify-Guest.entitlements`. CloudKit and push require a provisioned container and signed device validation. Local StoreKit prices are test data. Keep Apple account linking and purchases disabled in distribution. Distribution settings come from an ignored `Config/Distribution.xcconfig` based on the example. See [deployment](PRODUCTION_DEPLOYMENT.md) and [release gates](RELEASE_CHECKLIST.md) before attempting an archive.

Follow [the checks in AGENTS.md](../AGENTS.md) for each candidate.
