import Foundation

/// Offline examples written for Languify. Regional wording and romanization
/// still need review by speakers of each language before distribution.
public struct ReplyPractice: Equatable, Sendable {
    public let scene: String
    public let question: LocalizedPhrase
    public let focus: LocalizedPhrase
    public let note: String
    public let reply: LocalizedPhrase

    public static func examples(in language: HeritageLanguage) -> [ReplyPractice] {
        switch language {
        case .tamil:
            [
                ReplyPractice(
                    scene: "At the dinner table",
                    question: .init(nativeScript: "உனக்கு என்ன வேணும்?", transliteration: "Unakku enna venum?", english: "What would you like?"),
                    focus: .init(nativeScript: "வேணும்", transliteration: "venum", english: "want or need"),
                    note: "Here, venum is part of an offer. Unakku means “to you” and fits a familiar conversation. Reply with enakku, “to me”.",
                    reply: .init(nativeScript: "எனக்கு தண்ணீர் வேணும்", transliteration: "enakku thanneer venum", english: "I’d like water.")
                ),
                ReplyPractice(
                    scene: "Planning a visit",
                    question: .init(nativeScript: "நீ எப்போ வருவே?", transliteration: "Nee eppo varuve?", english: "When will you come?"),
                    focus: .init(nativeScript: "எப்போ", transliteration: "eppo", english: "when"),
                    note: "A relative is asking about your plans. Naalaikku means “tomorrow”. It gives the day without committing to a time.",
                    reply: .init(nativeScript: "நான் நாளைக்கு வரேன்", transliteration: "naan naalaikku varen", english: "I’m coming tomorrow.")
                ),
                ReplyPractice(
                    scene: "A call from home",
                    question: .init(nativeScript: "நீ எங்கே இருக்கே?", transliteration: "Nee enge irukke?", english: "Where are you?"),
                    focus: .init(nativeScript: "எங்கே", transliteration: "enge", english: "where"),
                    note: "For a casual reply, veetla means “at home”. You might also see the written form veettil.",
                    reply: .init(nativeScript: "நான் வீட்டுல இருக்கேன்", transliteration: "naan veetla irukken", english: "I’m at home.")
                )
            ]
        case .malayalam:
            [
                ReplyPractice(
                    scene: "At the dinner table",
                    question: .init(nativeScript: "നിനക്ക് എന്ത് വേണം?", transliteration: "Ninakku enthu venam?", english: "What would you like?"),
                    focus: .init(nativeScript: "വേണം", transliteration: "venam", english: "want or need"),
                    note: "Here, venam is part of an offer. Ninakku means “to you” and fits a familiar conversation. Reply with enikku, “to me”.",
                    reply: .init(nativeScript: "എനിക്ക് വെള്ളം വേണം", transliteration: "enikku vellam venam", english: "I’d like water.")
                ),
                ReplyPractice(
                    scene: "Planning a visit",
                    question: .init(nativeScript: "നീ എപ്പോൾ വരും?", transliteration: "Nee eppol varum?", english: "When will you come?"),
                    focus: .init(nativeScript: "എപ്പോൾ", transliteration: "eppol", english: "when"),
                    note: "A relative is asking about your plans. Naale means “tomorrow”. You can use varaam to offer to come.",
                    reply: .init(nativeScript: "ഞാൻ നാളെ വരാം", transliteration: "njaan naale varaam", english: "I can come tomorrow.")
                ),
                ReplyPractice(
                    scene: "A call from home",
                    question: .init(nativeScript: "നീ എവിടെയാണ്?", transliteration: "Nee evideyaanu?", english: "Where are you?"),
                    focus: .init(nativeScript: "എവിടെയാണ്", transliteration: "evideyaanu", english: "where are"),
                    note: "Evide asks for a place. Veettil means “at home”. Ippol adds “right now”.",
                    reply: .init(nativeScript: "ഞാൻ ഇപ്പോൾ വീട്ടിലാണ്", transliteration: "njaan ippol veettilaanu", english: "I’m at home right now.")
                )
            ]
        }
    }
}

/// Reconstruct one example order. Other valid orders may exist. Indexing
/// each tile separately allows a sentence to use the same word twice.
public struct SentenceTiles: Sendable {
    public let words: [String]
    public let choices: [Int]
    public private(set) var selection: [Int] = []

    public init<R: RandomNumberGenerator>(_ text: String, using rng: inout R) {
        let tokens = text.split(whereSeparator: \.isWhitespace).map(String.init)
        var order = tokens.indices.shuffled(using: &rng)
        if order.map({ tokens[$0] }) == tokens, let different = order.firstIndex(where: { tokens[$0] != tokens.first }) {
            order.swapAt(0, different)
        }
        words = tokens
        choices = order
    }

    public var answer: String { selection.map { words[$0] }.joined(separator: " ") }
    public var isComplete: Bool { !words.isEmpty && selection.count == words.count }
    public var matchesExample: Bool { isComplete && selection.map { words[$0] } == words }

    public mutating func select(_ index: Int) {
        if words.indices.contains(index), !selection.contains(index) { selection.append(index) }
    }
    public mutating func undo() { _ = selection.popLast() }
    public mutating func reset() { selection = [] }
}
