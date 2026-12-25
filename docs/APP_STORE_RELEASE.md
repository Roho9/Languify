# Languify distribution packet

**Draft for founder review.** The original distribution packet dates to 15 December 2026. The proposed guest release targets iPhone running iOS 26 or later, with optional iCloud sync. The interface is in English. All seven practice languages have an offline curriculum. Speech model availability, voice playback and AI quality require separate checks for each language. The Release configuration disables purchases and account linking. The hosted service also disables these routes when the App Store environment is Production.

Use the [release checklist](RELEASE_CHECKLIST.md) to decide whether a build can advance. This packet does not establish device validation, a signed archive, upload, review or approval.

## Store listing · English (US)

| Field | Draft |
|---|---|
| Name | Languify |
| Subtitle | Practice family conversations |
| Primary category | Education |
| Keywords | french,hindi,malayalam,mandarin,arabic,spanish,tamil,bilingual,heritage,vocabulary,flashcards |
| Promotional text | Do you understand the question but answer in English? Try a family reply in one of seven languages, then say it again from memory. |

Recheck the final text and field lengths against [Apple’s product page guidance](https://developer.apple.com/app-store/product-page/) and [version fields](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/) before entry.

### Description

At dinner, someone asks “¿Qué quieres tomar?” You know what they mean. Now try saying “Quiero agua, gracias.”

Languify helps you practice answering in a language you already understand. Choose French, Hindi, Malayalam, Mandarin Chinese, Modern Standard Arabic, Spanish or Tamil. Instructions and meanings are in English.

Start with an everyday question. See how a word fits the conversation, put together a reply, then hide it and say it your way. Mark any conversations you want to try again. You can use Family replies offline without an account or microphone.

Follow along in the original script or use a reading in Latin letters where available. Mandarin examples include Simplified Chinese and Pinyin with tone marks. Arabic examples use Modern Standard Arabic, which may differ from the dialect you hear at home.

Save useful words with their context. Add your own meanings, mark favorites and review with flashcards and quizzes. Switch languages whenever you like. Each language keeps its own practice goals and progress.

### Live Rewind paragraph

Add this paragraph only after verifying the supported device and language combinations, participant notice, production service and published policy. State any verified limits in the listing. If a check fails, hold the flagship launch for a scope decision.

> With everyone’s agreement, start Live Rewind before a conversation and ask about a recent word, sentence or way to reply. Your iPhone keeps up to two minutes of audio in memory and transcribes it on the device. This requires an available speech model for your language and may require a download. Online explanations need your permission to share text with the AI service. Recognition and explanations can make mistakes. You can pause or stop at any time.

### Required founder inputs

- Confirm the seller, copyright holder and year, rights to the name and icon, territories, price selection, distribution method and primary language. No trademark search, licensing clearance or price approval is implied.
- Complete the [support page draft](SUPPORT.md) and publish it with real, monitored contact details, troubleshooting and an accessible deletion route. Complete the [draft privacy notice](PRIVACY.md) and publish a policy covering audio, permission withdrawal, all processors, retention periods, export, deletion, iCloud and support. Test both HTTPS pages on a signed-out device. Supply the same URLs to the app and App Store Connect. Neither URL is supplied by this packet.
- Confirm the [standard Apple EULA](https://www.apple.com/legal/internet-services/itunes/dev/stdeula/) or obtain approved custom terms. Enter the real review contact, phone and email directly in App Store Connect. Keep credentials, personal details and agreements out of Git.

## Screenshot plan

Check [Apple’s screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/) for the required sizes and file formats at upload. Inspect each image full-size and at store thumbnail size. Keep text, status and content authentic. Never use a family transcript, account identifier, device name or private notifications.

Run `scripts/test-ios.sh` on a Mac with the runtime installed. Choose a specific simulator with `DESTINATION_ID`. Look for attachment names in the exported `screens/manifest.json` under the results directory, or the CI artifact `ios-screenshots`. These are candidate filenames from test definitions. Confirm that the current run produced the images and inspect them. They use synthetic content, offline configuration and an in-memory journal. Recapture matching screens on the distribution build after verifying language, availability and rights.

| Sequence | In-app story | Candidate evidence |
|---|---|---|
| 1 | Choose a familiar language | 02-language or a fresh capture of the seven choices |
| 2 | Read a Mandarin question with Pinyin or an Arabic question with a Latin reading | 70-zh-question or 70-ar-question |
| 3 | Understand an expression in context | 31-tamil-explanation or 40-malayalam-explanation |
| 4 | Build a reply and compare it with an example | 32-tamil-build, 71-hi-reply, 71-es-reply or 71-fr-reply |
| 5 | See a saved word and review it later | 35-saved-tamil-context, 24-flashcard-back or 41-starter-quiz |
| 6 | Ask about a recent sentence | Capture a consenting iPhone run with an invented phrase below |

For the flagship listing, lead with the verified Rewind result. Omit missing or misleading screenshots. The consent alert and idle screen alone cannot demonstrate recognition. Obtain speaker review of all visible languages before publishing. Check accessibility support on the distributed build before making store accessibility claims.

## Review notes for the verified guest build

> No login, purchase or subscription is required. Choose a practice language during setup. Leave microphone access and AI off for an offline walkthrough. Open Learn → Family replies. Check a word’s meaning, save it, build an answer and compare it with the example. Hide the reply and mark “I needed a hint.” Return to Learn → Try again from memory. Open Vocabulary to find the word and Learn → Flashcards to review. Switch languages with the globe on Home to see separate progress.
>
> For Live Rewind, use a supported iPhone. Open Profile → Speech models and download the selected language model if needed. Choose Silent under Answers. In a quiet room alone, open Rewind → Start Listening, confirm that everyone present agrees and grant microphone access. Say an invented sentence in the selected language. For Spanish, try “¿Qué quieres tomar?” Tap That sentence. With AI off, inspect the on-device transcript. To test an explanation with this invented phrase, review the sharing notice and explicitly allow text processing. The explanation requires internet access.
>
> The microphone supports a session the user starts and optional short speaking exercises. Background audio supports an active listening session when the user switches apps or locks the phone. Check the listening indicator, pause, resume and tap Stop. Stop clears the rolling window. Saved vocabulary remains until deleted. Profile → Privacy & consent controls text sharing. Profile → Your data offers export and deletion. The start shortcut opens the app for confirmation. All core controls are available in the app.

### Questions for an invented speech test

Use the first Family replies question as a repeatable input. Speak the original question, then compare the local transcript with what you said. Record the device, language and model availability for each run. These examples don’t establish speech accuracy or support for any particular device.

| Practice language | Question | Reading where applicable |
|---|---|---|
| French | Tu veux boire quoi ? | — |
| Hindi | तुम्हें क्या चाहिए? | Tumhein kya chaahiye? |
| Malayalam | നിനക്ക് എന്ത് വേണം? | Ninakku enthu venam? |
| Mandarin Chinese | 你想喝什么？ | Nǐ xiǎng hē shénme? |
| Modern Standard Arabic | ماذا نشرب؟ | Mādhā nashrab? |
| Spanish | ¿Qué quieres tomar? | — |
| Tamil | உனக்கு என்ன வேணும்? | Unakku enna venum? |

Before submission, verify this path on the uploaded build, including any instructions specific to a device or language. Add a short demonstration recorded with an invented phrase if hardware behavior needs explanation. Keep the approved backend healthy throughout review. If account requirements change, update notes and provide functioning review access via the [App Review fields](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/). Confirm recording, background use, disclosure and explicit third-party AI permission against [App Review Guidelines 2.5.4, 2.5.14, 5.1.1 and 5.1.2](https://developer.apple.com/app-store/review/guidelines/).

## App privacy and compliance worksheet

| Flow | Draft decision and remaining check |
|---|---|
| Microphone and speech | On-device rolling audio and local recognition. Verify with device traffic and file inspection. No Audio Data collection claim until verified. |
| AI explanation | Treat transcript, hint, question, saved words and related context conservatively as linked Other User Content for app functionality. Verify each processor’s retention, training, logging and deletion terms. Review additional categories for conversation or learner data as applicable. |
| Guest identity and quotas | Server uses installation identity, bearer sessions and counts. Assess Device ID for the install identifier, User ID for subject linkage and Product Interaction for usage. Hashing alone does not eliminate linkage. Include gateway logs, IP handling, backups and diagnostics. |
| Journal, export and iCloud | Local journal and user-directed export. Confirm CloudKit private database scope, developer access and server processing. Document disabling sync, cloud copy deletion and exported files separately. |
| Optional products and account | The guest manifest includes Device ID for the per-install UUID, User ID for its server subject and Product Interaction for quota counts. Verify this conservative classification against the actual deployment and [Apple’s definitions](https://developer.apple.com/app-store/app-privacy-details/). Reassess Purchase History and account data before enabling purchases or linking. |
| Tracking and support | No ad tracking intended. Audit SDKs and support forms, including email and user-submitted screenshots. Check all third parties before selecting the tracking or linked-data answers. |

Apple distinguishes on-device work and strictly transient processing from retained data. Apply [App privacy details](https://developer.apple.com/app-store/app-privacy-details/) to the actual deployment. Check the archive’s privacy report, [required reasons](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype) for app defaults (CA92.1) and elapsed time (35F9.1), and [third-party SDK requirements](https://developer.apple.com/support/third-party-SDK-requirements/). The manifest and store questionnaire are separate obligations.

**Age questionnaire.** Prepare a general education listing outside the Kids category, subject to founder approval. Current design has no social feed, public user posting, user-to-user chat, unrestricted browser, advertising, gambling or loot boxes. Check every content-frequency answer against curriculum, model responses and representative misuse tests. Include objectionable language, mature material, health topics and any new AI-specific questions. A private journal and AI answers need different assessment from public sharing. Use Apple’s [definitions](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/) and [rating workflow](https://developer.apple.com/help/app-store-connect/manage-app-information/set-an-app-age-rating/). Record the resulting territorial ratings. No rating has been assigned here.

**Encryption.** The project currently sets `ITSAppUsesNonExemptEncryption` to false. The client uses Apple networking and Keychain services. Inventory the final app, extension and linked SDKs for additional cryptography, confirm destinations and eligibility, then complete [Apple’s export workflow](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance/). Correct the flag and supply documentation if needed. Treat legal classification as unresolved until reviewed.

## TestFlight handoff

Use [Xcode distribution](https://developer.apple.com/documentation/xcode/distributing-your-app-for-beta-testing-and-releases) and [TestFlight](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/) after the founder authorizes the specific upload. Begin with internal testers. Keep beta distribution separate from approval to submit publicly. External testing may require Beta App Review.

**What to test**

> Try a family reply in each language you know. Save a word, mark a reply for another try, switch languages and return. Check the word and your progress after reopening the app. Flag unfamiliar regional wording, reading errors and clipped text. Try Live Rewind alone with a made-up sentence, then test pause, stop, an interruption and a headphone disconnect. Check whether the recording indicator and private answers match your choices. Test with AI off first. Stop immediately if audio is heard on an unexpected output. Please report the app build, iPhone model, iOS version, language, output route, steps and expected versus actual result. Do not send real conversations, audio, exports or screenshots containing personal information.

Route feedback to a monitored founder-approved address. Triage unintended recording, text transmission, playback and data loss first. Preserve a sanitized reproduction with build and device identifiers, fix, and repeat the affected checks on the next candidate. If necessary, [stop testing a build](https://developer.apple.com/help/app-store-connect/test-a-beta-version/stop-testing-a-build/) after authorization. For production incidents, isolate unsafe service routes, protect users and data, restore a compatible known-good backend, and prepare an incremented corrective iOS build. Existing installs require a compatible service during recovery. Obtain founder approval for changes to availability and release timing.

### Excluded private pilot

The walkthrough and listings above remain guest-only. Confirm Release cannot open Conversations, even with the Debug launch argument. Before proposing voice exchange for distribution, repeat [the safety and privacy review](CONVERSATIONS.md), age rating, user-generated content controls, account deletion, audio and metadata labels, encryption classification, support staffing and review credentials. No approval or submission is implied.
