# Languify

You understand the question at the dinner table. When it’s your turn, the answer comes out in English. Languify helps **receptive bilinguals** practise replying in a language they already understand. It runs on iPhone with iOS 26 or later.

The English interface offers the same offline practice in **French, Hindi, Malayalam, Mandarin Chinese, Modern Standard Arabic, Spanish and Tamil**. Each language has six family conversations and 21 starter words and phrases. See the [language guide](docs/MULTILINGUAL.md) for the varieties, writing systems and limits of this coverage.

## Private Conversations pilot

The current development priority is a five-minute exchange with a real invited partner. Both people choose to join, get different information and work out a plan. Coaching is optional. [Try it in Debug](docs/CONVERSATIONS.md) or run `scripts/test-pilot.sh` on macOS after installing backend dependencies. The guest release stays unchanged.

## Try a reply

Pick a language during setup or open **Learn → Family replies**. For example, if you hear *¿Qué quieres tomar?*, explore *quieres* and try answering *Quiero agua, gracias.* Save the word with its context, put the reply together, then hide it and say it from memory. Mark where you needed help so Learn can bring you back to that conversation.

This exercise works without a microphone, account, internet connection or speech model. An installed voice adds the option to listen first. Use the globe on **Home** or **Profile → Practice language** to switch. Goals, display choices, review queues and reply progress follow each language.

## Live Rewind

Start in the app with everyone’s agreement. Ask about a recent word, sentence or possible reply. Languify keeps the last 30, 60 or 120 seconds of audio in memory. Transcription requires a supported on-device speech model. Online explanations also require a configured service and permission to share text. Stop or switch languages to clear the window. The start shortcut opens the app for confirmation.

**Device validation is pending.** Check speech availability, recognition, Siri, screen lock and AirPods routing on each target iPhone. Offline content coverage does not establish speech or AI quality. See [help](docs/SUPPORT.md) and the [device matrix](docs/DEVICE_VALIDATION.md).

## Run locally

```sh
xcodegen generate
open Languify.xcodeproj
```

Use Xcode 26 and an iOS 26 simulator. For real capture, run a signed build on a supported iPhone. See [setup](docs/SETUP.md) before enabling AI. Local Ollama is a development option. The distribution build defaults to guest use, disables sales and has no embedded production endpoint.

## Evidence and next steps

- [Current status and test evidence](docs/STATUS.md) · [Backlog](docs/MASTER_PLAN.md) · [Product requirements](docs/PRODUCT_REQUIREMENTS.md)
- [Architecture](docs/ARCHITECTURE.md) · [Decisions](docs/ARCHITECTURE_DECISIONS.md) · [Design](docs/DESIGN.md) · [Ownership](docs/AGENT_COORDINATION.md)
- [Feasibility](docs/FEASIBILITY.md) · [Siri](docs/SIRI_COMMANDS.md) · [Device matrix](docs/DEVICE_VALIDATION.md)
- [Privacy](docs/PRIVACY.md) · [Security review](docs/SECURITY_REVIEW.md) · [AI evaluation](docs/AI_PROVIDERS.md)
- [Backend](docs/BACKEND.md) · [Deployment and cost](docs/PRODUCTION_DEPLOYMENT.md) · [Benchmarks](docs/benchmarks/Reproduction.md)
- [App Store materials](docs/APP_STORE_RELEASE.md) · [Release checklist](docs/RELEASE_CHECKLIST.md) · [Engineering instructions](AGENTS.md)

This branch has no signed release candidate, TestFlight upload or App Store submission.
