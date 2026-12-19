import LanguifyKit
import SwiftUI

extension HeritageLanguage {
    static var menuOrder: [Self] {
        allCases.sorted { $0.displayName < $1.displayName }
    }

    var varietyNote: String {
        switch self {
        case .mandarin: "Simplified characters with Pinyin. Tone marks help you say each syllable."
        case .arabic: "These examples use Modern Standard Arabic. The words you hear at home may differ by dialect."
        case .hindi: "Devanagari with a Latin reading. Notice how the form of a reply can change with the speaker."
        case .spanish: "Everyday Latin American Spanish. Speech uses Mexican Spanish where available."
        case .french: "Everyday French. Speech uses French from France where available."
        case .tamil: "Spoken Tamil with a Latin reading. Your family may use a different form."
        case .malayalam: "Everyday Malayalam with a Latin reading. Wording can vary from one family to another."
        }
    }

    var readingLabel: String {
        self == .mandarin ? "Pinyin" : "Transliteration"
    }
}

struct LanguageOptions: View {
    var body: some View {
        ForEach(HeritageLanguage.menuOrder) { language in
            Text("\(language.displayName) · \(language.configuration.nativeName)").tag(language)
        }
    }
}

struct WordDisplayOptions: View {
    let language: HeritageLanguage
    @Binding var display: ScriptDisplay
    @Binding var showNative: Bool

    var body: some View {
        Picker("Show first", selection: $display) {
            if language.configuration.isLatinScript {
                Text("\(language.displayName) first").tag(ScriptDisplay.transliterationFirst)
            } else {
                Text("\(language.readingLabel) first").tag(ScriptDisplay.transliterationFirst)
                Text("\(language.configuration.scriptName) first").tag(ScriptDisplay.nativeScriptFirst)
            }
            Text("English first").tag(ScriptDisplay.englishFirst)
        }
        .onChange(of: display) {
            if display == .nativeScriptFirst { showNative = true }
        }
        if !language.configuration.isLatinScript {
            Toggle("Show \(language.configuration.scriptName)", isOn: $showNative)
                .onChange(of: showNative) {
                    if !showNative && display == .nativeScriptFirst { display = .transliterationFirst }
                }
        }
    }
}
