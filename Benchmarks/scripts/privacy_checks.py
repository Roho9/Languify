#!/usr/bin/env python3
"""Check source invariants, a fresh simulator build, and privacy tests.

Run with python3 -I Benchmarks/scripts/privacy_checks.py. Full runs alone
write Results/Raw/privacy. Partial runs cannot replace prior runtime evidence.
These targeted checks do not establish privacy compliance or device behaviour.
"""
import argparse
import datetime
import json
import plistlib
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "App/Sources"
KIT = ROOT / "Packages/LanguifyKit/Sources/LanguifyKit"
results = []

parser = argparse.ArgumentParser(description=__doc__)
mode = parser.add_mutually_exclusive_group()
mode.add_argument("--source-only", action="store_true", help="Only inspect source. No binary, runtime tests or report.")
mode.add_argument("--skip-tests", action="store_true", help="Check source and existing simulator build. No tests or report.")
args = parser.parse_args()


def check(cid, requirement, passed, evidence, kind="source"):
    results.append(dict(id=cid, requirement=requirement, passed=bool(passed), evidence=evidence, kind=kind))
    print(f"{'PASS' if passed else 'FAIL'} {cid} [{kind}] {requirement}\n      {evidence}")


def grep(pattern, root=APP, glob="*.swift"):
    # Report locations only. Suspicious code may itself contain a secret.
    for f in root.rglob(glob):
        for n, line in enumerate(f.read_text().splitlines(), 1):
            if re.search(pattern, line):
                yield f"{f.relative_to(ROOT)}:{n}", line.strip()


def between(source, start, end):
    # A renamed or missing boundary must fail the check without hiding
    # results from the rest of the scan.
    _, found, tail = source.partition(start)
    body, closed, _ = tail.partition(end)
    return body if found and closed else ""


def ordered(source, *steps):
    for step in steps:
        _, found, source = source.partition(step)
        if not found:
            return False
    return True


def run(cmd, cwd):
    try:
        p = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True)
    except OSError:
        return 1, ""
    return p.returncode, re.sub(r"\x1b\[[0-9;]*m", "", p.stdout + p.stderr)


# Source checks run without Xcode, SwiftPM, a prebuilt app or a simulator.
writers = dict(grep(r"AVAudioFile\(forWriting|AVAudioRecorder|AVAssetWriter"))
check("P03", "No known audio writer in app sources", not writers, f"matches: {list(writers)}")
writes = dict(grep(r"\.write\(to:|createFile\(atPath|FileHandle\(forWriting"))
allowed = [loc for loc, line in writes.items() if "AppServices.swift" in loc and "export" in line.lower() and ".completeFileProtection" in line]
check("P04", "The explicit app file write is a protected JSON export", len(writes) == len(allowed) == 1, f"writes: {list(writes)}")
models = (APP / "Persistence/Models.swift").read_text()
data_fields = re.findall(r"var \w+: (?:Data|\[Float\]|\[Int16\])\??", models)
check("P05", "SwiftData models have no binary or sample-array fields", not data_fields, f"fields: {data_fields}")

session = (APP / "Audio/ListeningSessionManager.swift").read_text()
stop = between(session, "func stop(suggestWords: Bool = false)", "func pause()")
check("P06", "Default stop discards audio, ends activity and does not request suggestions",
      ordered(stop, "finish(offerSuggestions: suggestWords)", "private func finish(", "capture.stop()",
              "offerSuggestions && hadSession ? buffer : nil", "buffer.clear()", "liveActivity.end()"),
      "ListeningSessionManager.stop → finish")
failure = between(session, "private func beginCapture(", "func handle(")
check("P07", "Failed capture start stops recording and clears the window",
      ordered(failure, "} catch {", "capture.stop()", "onSessionWillEnd?(nil)", "liveActivity.end()", "buffer.clear()"),
      "ListeningSessionManager.beginCapture catch path")
recorder = (APP / "Learning/UtteranceRecorder.swift").read_text()
check("P08", "Practice stops the microphone and clears its rolling buffer before transcription",
      ordered(recorder, "func stopAndTranscribe", "stopMicrophone()", "buffer.snapshot(", "buffer.clear()",
              "transcriber.transcribe(", "func cancel()", "stopMicrophone()", "buffer.clear()"),
      "UtteranceRecorder.stopAndTranscribe and cancel")
starts = dict(grep(r"\.start\(into:\s*buffer"))
expected = {"App/Sources/Audio/ListeningSessionManager.swift", "App/Sources/Learning/UtteranceRecorder.swift"}
callers = dict(grep(r"\.startAfterParticipantConsent\("))
check("P09", "Only Rewind and practice start rolling buffers, with one in-app Rewind consent entry point",
      len(starts) == 2 and {loc.split(":")[0] for loc in starts} == expected
      and len(callers) == 1 and next(iter(callers)).startswith("App/Sources/Features/Rewind/"),
      f"capture starts: {list(starts)}, consent call: {list(callers)}")

sensitive = re.compile(r"\\\((?:[^)]*\b(text|transcript|question|summary|spokenSummary|explanation|segments|heard|word|transliteration|englishMeaning)\b)")
logs = [loc for loc, line in grep(r"Log\.\w+\.(info|debug|error|notice|fault|warning)\(") if sensitive.search(line.replace("latency.explanation.milliseconds", "elapsedMs"))]
check("P10", "No direct transcript, question or answer interpolations in app logs", not logs, f"suspicious lines: {logs}")
server_logs = dict(grep(r"log\.(info|warn|error|debug)\(", ROOT / "backend/src", "*.ts"))
leaky = [loc for loc, line in server_logs.items() if re.search(r"\bbody\b(?!\.language)|transcript|question|\bexplanation\b(?!\.status)", line)]
check("P11", "Server log statements omit request bodies and answers", not leaky, f"{len(server_logs)} log calls checked, suspicious: {leaky}")
keychain = (APP / "Account/KeychainStore.swift").read_text()
check("P12", "Device-only Keychain storage", "kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly" in keychain, "KeychainStore")
manifest = plistlib.loads((ROOT / "App/Resources/PrivacyInfo.xcprivacy").read_bytes())
reasons = {entry["NSPrivacyAccessedAPIType"]: entry["NSPrivacyAccessedAPITypeReasons"]
           for entry in manifest.get("NSPrivacyAccessedAPITypes", [])}
check("P15", "No tracking declared, with UserDefaults and elapsed-time reasons",
      manifest.get("NSPrivacyTracking") is False and not manifest.get("NSPrivacyTrackingDomains")
      and "35F9.1" in reasons.get("NSPrivacyAccessedAPICategorySystemBootTime", [])
      and "CA92.1" in reasons.get("NSPrivacyAccessedAPICategoryUserDefaults", []), "PrivacyInfo.xcprivacy")
rewind = (APP / "Rewind/LiveRewindService.swift").read_text()
check("P16", "Rewind rechecks consent around the explanation request",
      ordered(rewind, "preferences.preferences.cloudProcessingConsent", "api.explain(", "preferences.preferences.cloudProcessingConsent"),
      "LiveRewindService")
suggestions = (APP / "Rewind/SuggestionService.swift").read_text()
check("P17", "Suggestions require opt-in and consent and check for cancellation",
      ordered(suggestions, "proactiveSuggestions", "cloudProcessingConsent", "guard !Task.isCancelled, isEnabled",
              "api.suggestions(", "guard !Task.isCancelled, isEnabled"), "SuggestionService")
practice = (KIT / "Learning/PracticeRequests.swift").read_text()
tutor = (APP / "Features/Learn/ConversationPracticeView.swift").read_text()
lesson = (APP / "Features/Learn/LessonView.swift").read_text()
check("P18", "Tutor and lesson requests require consent and omit saved sentences",
      ordered(practice, "func tutor(", "guard preferences.cloudProcessingConsent", "func lesson(",
              "guard preferences.cloudProcessingConsent", "context: nil")
      and ordered(tutor, "PracticeRequests.tutor(", "privacyRevision", "api.tutorTurn(", "privacyRevision")
      and ordered(lesson, "PracticeRequests.lesson(", "privacyRevision", "api.lesson(", "privacyRevision"),
      "PracticeRequests, ConversationPracticeView, LessonView")


pilot = (APP / "Features/Conversations/PilotSession.swift").read_text()
voice = (APP / "Audio/ConversationAudio.swift").read_text()
link = (APP / "Features/Conversations/PilotLink.swift").read_text()
check("P19", "Private voice requires Debug, launch opt-in and a mutually ready room",
      all(file.startswith("#if DEBUG") for file in (pilot, voice, link))
      and 'arguments.contains("-conversations")' in voice and "!AppConfiguration.isRunningTests" in voice
      and ordered(pilot, "case .active:", "next.room == joinedRoom", "next.room == acceptedRoom", "start(next)")
      and 'url.scheme == "wss"' in link and "willPerformHTTPRedirection" in link,
      "ConversationAudio, PilotLink and PilotSession")
check("P20", "Call media separated from Rewind, outbound recognition consent and local stop",
      "RollingAudioBuffer" not in voice and "rewind." not in pilot and "link.send(sealed)" in pilot
      and "self.consent && !self.helper" in pilot and "audio.silence()" in pilot
      and "window.append(packet" in voice and "source?.setMuted(true)" in voice,
      "Separate call input, authenticated frames and local consent gate")


def check_info(info, suffix, kind):
    ats = info.get("NSAppTransportSecurity", {})
    check("P13" + suffix, "App Transport Security does not allow arbitrary loads",
          bool(info) and not ats.get("NSAllowsArbitraryLoads", False), f"ATS: {ats}" if info else "Info.plist missing", kind)
    purpose = info.get("NSMicrophoneUsageDescription", "")
    check("P14" + suffix, "Microphone purpose states buffering and no saving",
          "memory" in purpose and "never saved or uploaded" in purpose, purpose or "Missing purpose string", kind)


check_info(plistlib.loads((ROOT / "App/Resources/Info.plist").read_bytes()), "-src", "source")

# Execute iOS tests before scanning their build. Avoid succeeding if an
# incorrect filter returns a zero-test success or if a pipeline masks failure.
if not (args.source_only or args.skip_tests):
    names = ["clearDiscardsEverything", "repeatedSessionsDoNotLeakAudio", "snapshotExcludesAudioAfterRequestTime"]
    code, out = run(["swift", "test", "--filter", "|".join(names)], ROOT / "Packages/LanguifyKit")
    check("R01", "Audio-buffer lifecycle tests pass",
          code == 0 and all(f"{name}() passed" in out for name in names), f"swift test exit {code}, filter {names}", "runtime")
    for cid, title, flags, minimum in [
        ("R02", "Server logging privacy tests", ["test/privacy.test.ts"], 1),
        ("R03", "Quota, subscription and authentication tests",
         ["-t", "enforces the free daily quota|locks premium features|rejects missing and forged"], 3),
        ("R04", "Server account deletion tests", ["-t", "deletes all server-side data"], 1),
    ]:
        code, out = run(["./node_modules/.bin/vitest", "run", *flags], ROOT / "backend")
        match = re.search(r"Tests\s+(\d+) passed", out)
        count = int(match[1]) if match else 0
        check(cid, title, code == 0 and count >= minimum, f"vitest exit {code}, {count} passed", "runtime")
    code, out = run(["xcodebuild", "test", "-project", "Languify.xcodeproj", "-scheme", "Languify",
                     "-destination", "platform=iOS Simulator,name=iPhone 17 Pro", "-derivedDataPath", ".build/DerivedData",
                     "-only-testing:LanguifyTests", "LANGUIFY_API_BASE_URL="], ROOT)
    cases = ["withoutConsentOnlyTranscribes", "silenceNeverReachesTheCloud", "answersAndSavesVocabulary",
             "revokedConsentIsCheckedAfterTranscription", "stoppingDuringPermissionPromptInvalidatesLateGrant"]
    missing = [name for name in cases if name not in out]
    check("R05", "App privacy and consent tests ran and passed",
          code == 0 and "TEST SUCCEEDED" in out and not missing, f"xcodebuild exit {code}, missing tests {missing}", "runtime")

if not args.source_only:
    bundle = ROOT / ".build/DerivedData/Build/Products/Debug-iphonesimulator/Languify.app"
    binary = bundle / "Languify"
    targets = [binary, bundle / "Languify.debug.dylib"]
    inputs = [ROOT / "project.yml", *APP.rglob("*.swift"), *KIT.rglob("*.swift"), *list((ROOT / "App/Resources").glob("*.plist"))]
    fresh = binary.is_file() and max(p.stat().st_mtime for p in targets if p.is_file()) >= max(p.stat().st_mtime for p in inputs)
    if fresh:
        markers = [b"sk-ant-", b"ANTHROPIC_API_KEY", b"LANGUIFY_TOKEN_SECRET", b"x-api-key"]
        blobs = [p.read_bytes() for p in targets if p.is_file()]
        check("P01", "No known AI credential markers in the simulator executable or debug library",
              all(blobs) and not any(marker in blob for marker in markers for blob in blobs), f"{len(blobs)} binaries scanned", "binary")
        env_files = [p.name for p in bundle.rglob("*") if p.name == ".env" or p.name.startswith(".env.")]
        check("P02", "No environment files in app", not env_files, f"{len(env_files)} matches", "binary")
        info = bundle / "Info.plist"
        check_info(plistlib.loads(info.read_bytes()) if info.is_file() else {}, "", "binary")
    else:
        check("P01", "A current Debug simulator binary is required", False,
              "Missing or older than source. Build with scripts/test-ios.sh. No binary or bundle checks performed.", "binary")

passed = sum(r["passed"] for r in results)
scope = "source only" if args.source_only else "source and binary" if args.skip_tests else "full"
print(f"\n{passed}/{len(results)} privacy checks passed ({scope})")
if scope == "full":
    stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    commit = subprocess.run(["git", "rev-parse", "--short", "HEAD"], cwd=ROOT, capture_output=True, text=True, check=True).stdout.strip()
    dest = ROOT / f"Results/Raw/privacy/privacy-{stamp}.json"
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(json.dumps(dict(metadata=dict(benchmark="privacy", runID=f"privacy-{stamp}", gitCommit=commit), passed=passed, total=len(results), checks=results), indent=1))
    print(f"Wrote {dest.relative_to(ROOT)}")
sys.exit(0 if passed == len(results) else 1)
