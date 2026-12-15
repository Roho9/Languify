# Languify

Languify helps people who understand Tamil or Malayalam at home practise replying in the same language. The native iPhone app targets iOS 26.

Try **Family replies** during setup or in Learn. Explore a word from a dinner-table question, build a reply and save the word for review. This path works offline, without a microphone, account or model server.

**Live Rewind** is a device-validation candidate. Start in the app with everyone’s agreement. A rolling window keeps 30, 60 or 120 seconds in memory. On a supported iPhone, ask about recent speech to transcribe it locally. Online explanations require a configured service and permission to share text. Stop clears the window. The start shortcut opens the app for confirmation. Siri timing, screen lock, AirPods routing and both languages still require iPhone trials.

## Run locally

```sh
xcodegen generate
open Languify.xcodeproj
```

Use Xcode 26 and an iOS 26 simulator. For real capture, use a supported, signed iPhone. See [setup](docs/SETUP.md) before enabling AI. Local Ollama is a development option. The distribution build defaults to guest use, disables sales and has no embedded production endpoint.

## Evidence and next steps

- [Current status and test evidence](docs/STATUS.md) · [Backlog](docs/MASTER_PLAN.md) · [Product requirements](docs/PRODUCT_REQUIREMENTS.md)
- [Architecture](docs/ARCHITECTURE.md) · [Decisions](docs/ARCHITECTURE_DECISIONS.md) · [Design](docs/DESIGN.md) · [Ownership](docs/AGENT_COORDINATION.md)
- [Feasibility](docs/FEASIBILITY.md) · [Siri](docs/SIRI_COMMANDS.md) · [Device matrix](docs/DEVICE_VALIDATION.md)
- [Privacy](docs/PRIVACY.md) · [Security review](docs/SECURITY_REVIEW.md) · [AI evaluation](docs/AI_PROVIDERS.md)
- [Backend](docs/BACKEND.md) · [Deployment and cost](docs/PRODUCTION_DEPLOYMENT.md) · [Benchmarks](docs/benchmarks/Reproduction.md)
- [App Store materials](docs/APP_STORE_RELEASE.md) · [Release checklist](docs/RELEASE_CHECKLIST.md) · [Engineering instructions](AGENTS.md)

This branch has no signed release candidate, TestFlight upload or App Store submission.
