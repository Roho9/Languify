# Languify distribution packet

**Draft for founder review · 15 December 2026.** The proposed first release is a guest experience on iPhone running iOS 26 or later, with optional iCloud sync. The interface is in English. Tamil and Malayalam are learning languages. The Release configuration disables purchases and account linking. The hosted service also disables these routes when the App Store environment is Production.

Use the [release checklist](RELEASE_CHECKLIST.md) to decide whether a build can advance. This packet does not establish device validation, a signed archive, upload, review or approval.

## Store listing · English (US)

| Field | Draft |
|---|---|
| Name | Languify |
| Subtitle | Speak Tamil and Malayalam |
| Primary category | Education |
| Keywords | family,heritage,bilingual,conversation,pronunciation,vocabulary,flashcards,phrases,practice |
| Promotional text | Know what your family is saying but answer in English? Try a dinner-table question, build your reply, and save a word to practise tomorrow. |

Name and subtitle use 8 and 25 characters. Keywords use 91 UTF-8 bytes. Promotional text uses 139 characters. Recheck [Apple’s product page guidance](https://developer.apple.com/app-store/product-page/) and [version fields](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/) before entry.

### Description

When someone at home asks what you’d like for dinner, you might know exactly what they mean and still reach for English. Languify helps you practise the words you want to say back in Tamil or Malayalam.

Start with a family question. See what a word means in that sentence, build a reply and try saying it out loud. Read in the original script or follow along in Latin letters.

Save useful words in your vocabulary journal. Add your own meanings, mark favourites and review them with flashcards and quizzes. Practise family replies offline, without a microphone or account.

### Live Rewind paragraph

Add this paragraph to the description only after both languages, participant notice, the production service and the published policy pass review. If any fail, hold the flagship launch for a scope decision.

> With everyone’s agreement, start Live Rewind before a conversation and ask about a recent word or sentence. Your iPhone keeps up to two minutes of audio in memory and transcribes it on the device. Online explanations require your permission to share text with the AI service. Speech models must be available on your iPhone and may need a download. Recognition and explanations can make mistakes. You can pause or stop at any time.

### Required founder inputs

- Confirm the seller, copyright holder and year, rights to the name and icon, territories, price selection, distribution method and primary language. No trademark search, licensing clearance or price approval is implied.
- Complete the [support page draft](SUPPORT.md) and publish it with real, monitored contact details, troubleshooting and an accessible deletion route. Complete the [draft privacy notice](PRIVACY.md) and publish a policy covering audio, permission withdrawal, all processors, retention periods, export, deletion, iCloud and support. Test both HTTPS pages on a signed-out device. Supply the same URLs to the app and App Store Connect. Neither URL is supplied by this packet.
- Confirm the [standard Apple EULA](https://www.apple.com/legal/internet-services/itunes/dev/stdeula/) or obtain approved custom terms. Enter the real review contact, phone and email directly in App Store Connect. Keep credentials, personal details and agreements out of Git.

## Screenshot plan

Use [Apple’s screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/) at upload. The current iPhone medium Dynamic Island group accepts 1206 × 2622 portrait, suitable for iPhone 17 Pro. Use one to ten opaque PNG or JPEG files per required size. Inspect each image full-size and at store thumbnail size. Keep text, status and content authentic. Never use a family transcript, an account identifier, a device name or private notifications.

Run `scripts/test-ios.sh` on a Mac with the runtime installed. Choose a specific simulator with `DESTINATION_ID`. Look for attachment names in the exported `screens/manifest.json` under the results directory, or the CI artifact `ios-screenshots`. These are QA images with synthetic content, offline configuration and an in-memory journal. Recapture matching screens on the distribution build after verifying language, availability and rights.

| Sequence | In-app story | Candidate evidence |
|---|---|---|
| 1 | Understand a Tamil dinner-table question | 31-tamil-explanation |
| 2 | Put a reply together | 32-tamil-build or 33-tamil-reply |
| 3 | See the Malayalam family exchange | 40-malayalam-explanation |
| 4 | Save a word with its context | Recapture Vocabulary detail from the saved example |
| 5 | Recall the word later | 24-flashcard-back or 41-starter-quiz |
| 6 | Ask about a recent word | Capture a real, consenting iPhone run using the scripted phrase below |

For the flagship listing, lead with the verified Rewind result. Omit missing or misleading screenshots. The consent alert and idle screen alone cannot demonstrate recognition. Obtain bilingual review of all visible content before publishing. Check accessibility support on the distributed build before making store accessibility claims.

## Review notes for the verified guest build

> No login, purchase or subscription is required. Select Tamil or Malayalam in setup. Leave microphone access and AI off for an offline walkthrough. Open Learn → Family replies, reveal the highlighted word, save it, build a reply and compare it with the example. Open Vocabulary to find the saved word and start a review.
>
> For Live Rewind, use a supported iPhone. Open Profile → Speech models and download the selected language model if needed. Choose Silent under Answers. In a quiet room alone, open Rewind → Start Listening, confirm that everyone present agrees and grant microphone access. Say “Unakku enna venum?” in Tamil or “Ninakku enthu venam?” in Malayalam. Tap That word. With AI off, inspect the on-device transcript. To test an explanation with this invented phrase, review the sharing notice and explicitly allow text processing. The explanation requires internet access.
>
> The microphone supports a session the user starts and short speaking exercises. Background audio supports an active listening session when the user switches apps or locks the phone. Check the listening indicator, pause, resume and tap Stop. Stop clears the rolling window. Saved vocabulary remains until deleted. Profile → Privacy & consent controls text sharing. Profile → Your data offers export and deletion. The start shortcut opens the app for confirmation. All core controls are available in the app.

Before submission, verify this path on the uploaded build, including whether either locale needs special instructions. Add a short demonstration recorded with an invented phrase if hardware behavior needs explanation. Keep the approved backend healthy throughout review. If account requirements change, update notes and provide functioning review access via the [App Review fields](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/). Confirm recording, background use, disclosure and explicit third-party AI permission against [App Review Guidelines 2.5.4, 2.5.14, 5.1.1 and 5.1.2](https://developer.apple.com/app-store/review/guidelines/).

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

> Try a family reply in each language you know. Save a word and review it after reopening the app. Try Live Rewind alone with a made-up sentence, then test pause, stop, an interruption and a headphone disconnect. Check whether the recording indicator and private answers match your choices. Test with AI off first. Stop immediately if audio is heard on an unexpected output. Please report the app build, iPhone model, iOS version, language, output route, steps and expected versus actual result. Do not send real conversations, audio, exports or screenshots containing personal information.

Route feedback to a monitored founder-approved address. Triage unintended recording, text transmission, playback and data loss first. Preserve a sanitized reproduction with build and device identifiers, fix, and repeat the affected checks on the next candidate. If necessary, [stop testing a build](https://developer.apple.com/help/app-store-connect/test-a-beta-version/stop-testing-a-build/) after authorization. For production incidents, isolate unsafe service routes, protect users and data, restore a compatible known-good backend, and prepare an incremented corrective iOS build. Existing installs require a compatible service during recovery. Obtain founder approval for changes to availability and release timing.
