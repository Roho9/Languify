# Setup

Use Xcode 26 with an installed iOS 26 simulator runtime, XcodeGen and Node 22.17.1 or a reviewed later 22.x patch. The app targets iPhone. No signing, account, microphone or backend is required for the simulator’s offline journeys.

## Local app

```sh
xcodegen generate
open Languify.xcodeproj
```

Choose the Languify scheme. Select Tamil or Malayalam and try a reply on the language step. You can also finish setup with permissions off and use Learn → Family replies. Save a word, review it and check Profile → Your data. For the automated simulator suite run `scripts/test-ios.sh`. The script disables service access and uses isolated storage.

## Development server

```sh
cd backend
npm ci
cp -n .env.example .env
```

Replace the development token secret with at least 32 random bytes. Use a local generator such as `openssl rand -base64 48` and keep it out of Git and logs. Match the template’s 55,000 ms Ollama timeout and 3,000 ms maximum queue wait. The development store defaults to memory. Use a private writable SQLite path to test restarts. `APP_STORE_ENVIRONMENT=Xcode` belongs only in development.

Install and run Ollama with a local model, then run `npm run dev`. The default model is Gemma 3 27B. Check `http://127.0.0.1:8787/healthz` from the Mac. For a device, set HOST to the Mac’s trusted LAN interface instead of the loopback default. Keep the model server on loopback. Prefer a private HTTPS endpoint. HTTP development is for invented inputs only, subject to iOS network policy.

From the repository root copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` without replacing an existing configuration. Set the team, URL, processor and retention together. Use `https:/$()/` before the hostname so xcconfig preserves the slashes. An omitted URL or provider disables online features. For a personal team use the Basic entitlements override and disable the account and StoreKit flags. Regenerate with XcodeGen and rebuild. Keep API credentials only on the server.

## Hardware and distribution

Use an iOS 26 iPhone. Check Profile → Speech models for the selected language. Download the required model when offered. Start with invented speech, obtain agreement and choose Silent. Start Rewind in the foreground, confirm, grant the microphone permission and ask after speaking. First verify local transcription with AI off. Then check the disclosure and allow text sharing only if the participant agrees. Stop and check the mic indicator. Record the result in the [device matrix](DEVICE_VALIDATION.md).

A start shortcut opens the app. Test Siri with [the supported alternatives](SIRI_COMMANDS.md). Never promise locked capture, seamless microphone sharing or headphone routing based on a simulator.

The guest distribution configuration uses `App/Resources/Languify-Guest.entitlements`. CloudKit and push require a provisioned container and signed device validation. Local StoreKit prices are test data. Keep Apple account linking and purchases disabled in distribution. Distribution settings come from an ignored `Config/Distribution.xcconfig` based on the example. See [deployment](PRODUCTION_DEPLOYMENT.md) and [release gates](RELEASE_CHECKLIST.md) before attempting an archive.

Follow [the checks in AGENTS.md](../AGENTS.md) for each candidate.
