#!/bin/bash
# Build a guest app without signing, uploading or contacting a model.
set -euo pipefail
cd "$(dirname "$0")/.."
xcodegen generate
derived=".build/ReleaseCheck"
xcodebuild build -project Languify.xcodeproj -scheme Languify -configuration Release \
    -destination 'generic/platform=iOS' -derivedDataPath "$derived" \
    CODE_SIGNING_ALLOWED=NO
python3 -I - "$derived/Build/Products/Release-iphoneos/Languify.app" <<'PY'
from pathlib import Path
import plistlib
import sys

def read(path):
    with path.open('rb') as stream:
        return plistlib.load(stream)

def require(value, message):
    if not value:
        sys.exit(message)

app = Path(sys.argv[1])
info = read(app / 'Info.plist')
extension = read(app / 'PlugIns/LanguifyWidgets.appex/Info.plist')
manifest = read(app / 'PrivacyInfo.xcprivacy')
require(info['CFBundleIdentifier'] == 'app.languify.Languify', 'Unexpected application ID')
require(extension['CFBundleIdentifier'] == 'app.languify.Languify.Widgets', 'Unexpected widget ID')
for key in ('CFBundleVersion', 'CFBundleShortVersionString'):
    require(info[key] and info[key] == extension[key], f'Inconsistent {key}')
for key in ('NSMicrophoneUsageDescription', 'NSSpeechRecognitionUsageDescription'):
    require(info.get(key), f'Missing {key}')
require('NSLocalNetworkUsageDescription' not in info, 'Development LAN disclosure in Release')
require('LANGUIFY_CALL_DISCLOSURE' not in info['NSMicrophoneUsageDescription']
        and 'private Conversations' not in info['NSMicrophoneUsageDescription'],
        'Debug voice disclosure in Release')
binary = (app / info['CFBundleExecutable']).read_bytes()
for marker in (b'pilot.open', b'-conversations', b'Connect to private room', b'PilotSession', b'ConversationAudio'):
    require(marker not in binary, f'Private voice pilot marker in Release: {marker!r}')
require(info['LanguifyStore'] == info['LanguifyAccount'] == 'NO', 'Expected guest configuration')
require(info.get('CFBundleIcons') and (app / 'Assets.car').is_file(), 'Missing icon or assets')
require(not any(app.rglob('*.storekit')), 'Test store configuration bundled')
require(not manifest['NSPrivacyTracking'], 'Tracking enabled')
data = {item['NSPrivacyCollectedDataType'] for item in manifest['NSPrivacyCollectedDataTypes']}
require(data == {'NSPrivacyCollectedDataType' + k for k in
                 ('UserID', 'DeviceID', 'OtherUserContent', 'ProductInteraction')},
        'Review guest data declarations against the release packet')
print('Verified unsigned guest bundle, widget, usage strings, assets and manifest')
PY
