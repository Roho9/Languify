# Release gates

Use one checklist per build. Record the Git SHA, Xcode and SDK versions, tested device models, OS versions, backend revision, model version and dated evidence in the release record. The [distribution packet](APP_STORE_RELEASE.md) contains store copy, policy inventory, reviewer walkthrough, screenshot plan and beta instructions.

| Milestone | Acceptance evidence |
|---|---|
| Implementation complete | Required features work together and independent review has no unresolved launch defects. |
| Simulator verified | Green build and test results, reviewed screenshots, accessibility checks and known limitations recorded for the candidate. |
| Device verified | Signed iPhone run with real speech and route evidence in the [device checklist](TESTING_CHECKLIST.md). |
| TestFlight ready | Candidate archive signed, validated and approved for beta upload. Tester instructions and feedback contact ready. |
| Submission ready | Verified distribution build, operating service, approved terms, complete metadata and founder sign-off. |
| Submitted | App Store Connect submission identifier, version and timestamp. |
| Approved and available | Record Apple approval and actual storefront availability separately. |

## Engineering before signing

- [ ] Verify clean checkout and review changes against the last tested SHA. Record `xcodebuild -version`, `xcrun --sdk iphoneos --show-sdk-version`, `xcodegen version` and `node --version`.
- [ ] Run `swift test --package-path Packages/LanguifyKit`, `swift test --package-path Benchmarks`, and the backend lockfile install, both type checks, build and tests. Review new production dependencies and security advisories.
- [ ] Run `scripts/check-release.sh` to build and check the unsigned guest app and embedded widget. This does not validate signatures, provisioning or a distribution archive.
- [ ] Run `scripts/test-ios.sh` or inspect the corresponding green CI job and screenshots. Verify onboarding, offline practice, Rewind consent cancellation, journal, review, settings, light/dark modes, large text and VoiceOver.
- [ ] Document real iPhone evidence for capture, stop and clearing, permission denial, interruptions, screen lock, Bluetooth disconnect, Siri, offline operation, [all seven languages](MULTILINGUAL.md) and code-switching. Include battery, latency, memory and long-session observations. Verify any advertised claim on actual hardware.
- [ ] Have bilingual reviewers assess generated answers, 42 exchanges and 147 starter entries. Report results separately for each language and variety. Record errors and regressions using the [review rubric](benchmarks/TranslationReviewRubric.md). Restrict unsupported claims and re-evaluate launch scope with the founder.
- [ ] Verify production TLS, protected ingress, abuse controls, bounded model traffic, persistent quota storage, restart, deletion, recovery, cost limits and redacted logging. Confirm any ingress secret is injected exclusively by the trusted gateway.
- [ ] Confirm end-to-end consent withdrawal and export cleanup. Test CloudKit sync, deletion and conflict handling after relaunch on two devices. Resolve any silent data loss, private audio leaks or unconsented transmission before beta.

## Founder-controlled setup

- [ ] Verify paid developer membership, authorized team and required agreements. Confirm registered app ID `app.languify.Languify`, widget ID `app.languify.Languify.Widgets` and private container `iCloud.app.languify.Languify`. Confirm CloudKit and push provisioning if shipping sync. Check schema and indexes in development before an authorized production promotion.
- [ ] Confirm app record, SKU, name rights, icon and lesson provenance, regional consent review, supported countries, languages and initial pricing. Keep sandbox product identifiers and test prices out of the listing. Follow [Apple’s app record guide](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-a-new-app).
- [ ] Approve provider, data-processing terms, retention, hosting and spend. Provide working HTTPS API, support and privacy pages. Verify support has real contact information. Approve feedback, review and incident contacts privately.
- [ ] Copy `Config/Distribution.xcconfig.example` to ignored `Config/Distribution.xcconfig`. Set actual team, HTTPS endpoints, AI provider and exact retention disclosure. Use public values only. Release does not load Debug overrides. Check URL expansion in the built Info.plist. The repository’s default version 0.1.0 and build 1 are development values. Set the approved marketing version and next unused build number for both targets.
- [ ] Keep Release account and store flags off and production guest mode on. Before any future monetization, obtain founder approval, resolve transaction ownership, subscription status and renewal handling, validate restoration and cancellation, confirm trial eligibility and review terms under [Guideline 3.1.2](https://developer.apple.com/app-store/review/guidelines/). Before Apple account launch, complete server deletion and [Apple token revocation](https://developer.apple.com/documentation/technotes/tn3194-handling-account-deletions-and-revoking-tokens-for-sign-in-with-apple).

## Signed candidate

With the selected team and profiles installed locally, use a fresh path for every attempt. The following commands prepare and inspect an archive without uploading it.

```bash
set -euo pipefail
xcodegen generate
archive="$PWD/.build/Languify-$(git rev-parse --short HEAD)-$(date +%Y%m%d-%H%M%S).xcarchive"
xcodebuild archive -project Languify.xcodeproj -scheme Languify \
  -configuration Release -destination 'generic/platform=iOS' -archivePath "$archive"
app="$archive/Products/Applications/Languify.app"
widget="$app/PlugIns/LanguifyWidgets.appex"
for bundle in "$app" "$widget"; do
  codesign --verify --strict --verbose=2 "$bundle"
  codesign -d --entitlements :- "$bundle"
  plutil -p "$bundle/Info.plist"
done
plutil -lint "$app/PrivacyInfo.xcprivacy"
find "$app" \( -name '*.storekit' -o -name '.env*' -o -name '*.entitlements' -o -name '*.xcconfig' \) -print
```

- [ ] Inspect both bundle IDs, version/build match, minimum OS, team, signature, capabilities, extension embedding, App Intents metadata, usage descriptions, launch screen, icon, endpoints, provider and consent wording. The final search should return no files. Confirm no ATS exceptions, developer LAN host, debug capabilities or secrets. Check distribution entitlements again after export or re-signing, including production APNs and CloudKit environment as applicable.
- [ ] Generate and inspect the privacy report in Organizer. Verify privacy labels, SDK declarations, age rating and export compliance against the actual binary and service. Keep signed archives, dSYMs, profiles and validation logs in protected storage outside Git. Validate the exact candidate through Organizer. Record warnings and resolutions. Local signature checks alone do not establish App Store validation.

## Release decisions

- [ ] **Beta approval.** Founder approves the archive and tester audience. Upload only the approved build, confirm processing, verify the installed TestFlight build, triage feedback and repeat failed checks.
- [ ] **Submission approval.** Verify production service health, support and policy URLs, approved copy, screenshots, review contact, review steps, distribution settings, release method and an independent review of the final candidate. Obtain explicit founder approval for public submission and record the resulting status.
- [ ] **Public release.** Confirm Apple approval. Follow the founder’s authorized release timing. Verify actual storefront listing, fresh install, privacy controls, model download, service traffic and recovery procedures. Monitor errors without collecting conversations.
