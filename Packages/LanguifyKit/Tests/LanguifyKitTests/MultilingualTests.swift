import Foundation
import Testing
@testable import LanguifyKit

@Suite("Multilingual practice and Rewind")
struct MultilingualTests {
    @Test func stableCodesAndLocales() {
        let locales = ["ta": "ta-IN", "ml": "ml-IN", "zh": "zh-CN", "hi": "hi-IN", "es": "es-MX", "ar": "ar-SA", "fr": "fr-FR"]
        #expect(Set(HeritageLanguage.allCases.map(\.rawValue)) == Set(locales.keys))
        for language in HeritageLanguage.allCases {
            let config = language.configuration
            #expect(config.code == language.rawValue)
            #expect(config.speechLocaleIdentifier == locales[config.code])
            #expect(config.synthesisLanguageCode == locales[config.code])
            #expect(config.englishLocaleIdentifier == (["ta", "ml", "hi"].contains(config.code) ? "en-IN" : "en-US"))
            #expect(config.isRightToLeft == (language == .arabic))
            #expect(config.isLatinScript == (language == .spanish || language == .french))
        }
    }

    @Test(arguments: HeritageLanguage.allCases)
    func roundTripsPreferencesAndRewind(language: HeritageLanguage) throws {
        let preferences = UserPreferences(language: language)
        #expect(try JSONDecoder().decode(UserPreferences.self, from: JSONEncoder().encode(preferences)) == preferences)
        let greeting = language.configuration.sampleGreetingNative
        let transcript = RewindTranscript(languageCode: language.rawValue,
            primary: [.init(text: greeting, start: 0, end: 2)], english: [], windowSeconds: 30)
        let request = RewindExplainRequest(language: language, question: "What did they say?", kind: .sentence,
            transcript: transcript, learner: .init(comprehension: 4, speaking: 2, reading: 2))
        let data = try LanguifyAPIClient.makeEncoder().encode(request)
        #expect(try LanguifyAPIClient.makeDecoder().decode(RewindExplainRequest.self, from: data) == request)
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["language"] as? String == language.rawValue)
        #expect((json["transcript"] as? [String: Any])?["language_code"] as? String == language.rawValue)
    }

    @Test(arguments: HeritageLanguage.allCases)
    func scriptValidationAndPractice(language: HeritageLanguage) throws {
        let config = language.configuration
        let greeting = config.sampleGreetingNative
        let reading = config.sampleGreetingTransliteration
        #expect(config.isValidNativeForm(greeting + " office"))
        #expect(config.nativeScriptRatio(greeting) == 1)
        #expect(!config.isValidNativeForm(greeting + " чужой"))
        #expect(!config.containsNativeScript("؟ ०६ ٣٣ ௧ ൩ ? 🤔"))
        let valid = LocalizedPhrase(nativeScript: greeting, transliteration: reading, english: "Hello")
        #expect(try valid.validated(for: language) == valid)
        let badReading = LocalizedPhrase(nativeScript: greeting, transliteration: "Привет", english: "Hello")
        #expect(throws: APIError.invalidResponse) { try badReading.validated(for: language) }
        let wrong = RewindExplanation(status: .answered, kind: .respond, spokenSummary: "Hello", suggestedReplies: [badReading])
        #expect(throws: ExplanationValidationError.answeredWithoutContent) { try ExplanationValidator(language: language).validate(wrong) }

        let scorer = PronunciationScorer()
        for heard in [reading, greeting] {
            let result = scorer.score(target: reading, heard: heard, language: language, nativeScript: greeting)
            #expect(result.verdict == .recognized)
            #expect(result.similarity == 1)
            #expect(!result.words.isEmpty)
            #expect(result.words.allSatisfy { $0.matched })
        }
        #expect(scorer.score(target: reading, heard: "…", language: language, nativeScript: greeting).verdict == .nothingHeard)
    }

    @Test(arguments: HeritageLanguage.allCases)
    func replyPlaybackRequiresAnExplicitUsableAnswer(language: HeritageLanguage) throws {
        let validator = ExplanationValidator(language: language)
        let reply = try #require(ReplyPractice.examples(in: language).first?.reply)
        var answer = RewindExplanation(status: .answered, kind: .respond, spokenSummary: reply.english, suggestedReplies: [reply])
        let result = try validator.validate(answer)
        #expect(result.replyForPlayback(requestedKind: .respond) == reply.nativeScript)
        #expect(result.replyForPlayback(requestedKind: .sentence) == nil)
        answer.status = .uncertain
        answer.uncertaintyNote = "The last word was unclear."
        #expect(try validator.validate(answer).replyForPlayback(requestedKind: .respond) == nil)
        answer.status = .answered
        #expect(try validator.validate(answer).replyForPlayback(requestedKind: .respond) == nil)
        answer.suggestedReplies = []
        answer.grammarNote = "A question."
        #expect(throws: ExplanationValidationError.answeredWithoutContent) {
            try validator.validate(answer)
        }
        let absent = RewindExplanation(status: .noRelevantSpeech, kind: .word, spokenSummary: "I didn't hear anything.",
                                       alternatives: [.init(transliteration: reply.transliteration, englishMeaning: reply.english)])
        #expect(throws: ExplanationValidationError.translationWithoutSpeech) { try validator.validate(absent) }
    }

    @Test func useOneReadingAndNeverSpeakGenderAlternativesTogether() throws {
        let ml = RewindExplanation(status: .answered, kind: .respond, spokenSummary: "Say veyyam.",
                                   suggestedReplies: [.init(nativeScript: "വേണം", transliteration: "veyyam", english: "Yes, please.")])
        let fixed = try ExplanationValidator(language: .malayalam).validate(ml)
        #expect(fixed.explanation.suggestedReplies.first?.transliteration == "venam")
        #expect(fixed.explanation.spokenSummary.contains("Yes, please."))
        #expect(!fixed.explanation.spokenSummary.contains("veyyam"))
        let hi = RewindExplanation(status: .answered, kind: .respond, spokenSummary: "Yes",
                                   suggestedReplies: [.init(nativeScript: "हाँ, मैं लूँगा/लूँगी।", transliteration: "haan, main lunga/lungi", english: "Yes")])
        let options = try ExplanationValidator(language: .hindi).validate(hi)
        #expect(options.replyForPlayback(requestedKind: .respond) == nil)
    }

    @Test func modifierLettersAndReadingForms() throws {
        #expect(LanguageConfiguration.isValidReading("ʿāʾila"))
        #expect(!LanguageConfiguration.isValidReading("ʿʾ"))
        #expect(!HeritageLanguage.arabic.configuration.containsNativeScript("ـــــ"))
        #expect(!HeritageLanguage.mandarin.configuration.containsNativeScript("々"))
        for language in HeritageLanguage.allCases {
            for item in ReplyPractice.examples(in: language) {
                for phrase in [item.question, item.reply, item.focus] {
                    #expect(try phrase.validated(for: language) == phrase)
                }
            }
        }
    }

    @Test func transcriptionVariations() {
        let scorer = PronunciationScorer()
        #expect(scorer.score(target: "māma", heard: "媽 媽。", language: .mandarin, nativeScript: "妈妈").similarity == 1)
        #expect(scorer.score(target: "salām", heard: "السلام", language: .arabic, nativeScript: "السَّلَامُ").similarity == 1)
        #expect(scorer.score(target: "pānī", heard: "पानी।", language: .hindi, nativeScript: "पानी").similarity == 1)
        #expect(scorer.score(target: "l’eau", heard: "L'eau !", language: .french, nativeScript: "l’eau").similarity == 1)
        #expect(scorer.score(target: "año", heard: "ano", language: .spanish, nativeScript: "año").similarity < 1)
        #expect(scorer.score(target: "papa", heard: "papá", language: .spanish, nativeScript: "papa").similarity < 1)
        #expect(scorer.score(target: "mā", heard: "mǎ", language: .mandarin, nativeScript: "妈").similarity < 1)
        #expect(HeritageLanguage.mandarin.configuration.containsNativeScript("𠀀"))
    }

    @Test func latinFieldsUseOriginalSpellingIncludingNestedExamples() throws {
        let reply = LocalizedPhrase(nativeScript: "Où ?", transliteration: "ou", english: "Where?")
        let item = VocabularyExplanation(nativeScript: "où", transliteration: "ou", englishMeaning: "where",
                                         contextualMeaning: "", pronunciationHint: "", example: reply)
        let raw = RewindExplanation(status: .answered, kind: .word, spokenSummary: "Meaning",
            heard: .init(nativeScript: "Où ?", transliteration: "ou", englishNatural: "Where?"),
            items: [item], suggestedReplies: [reply])
        let answer = try ExplanationValidator(language: .french).validate(raw).explanation
        #expect(answer.items.first?.transliteration == "où")
        #expect(answer.items.first?.example?.transliteration == "Où ?")
        #expect(answer.heard?.transliteration == "Où ?")
        #expect(answer.suggestedReplies.first?.transliteration == "Où ?")
        #expect(answer.spokenSummary == "où means where")
        #expect(try reply.validated(for: .french).transliteration == "Où ?")
    }

    @Test func distinguishWordsAcrossLanguagesAndSpelling() {
        func key(_ language: HeritageLanguage, _ reading: String, native: String = "") -> String {
            VocabularyKey.make(language: language, nativeScript: native, transliteration: reading)
        }
        #expect(key(.spanish, "AÑO") == key(.spanish, "año", native: "año"))
        #expect(key(.spanish, "año") != key(.spanish, "ano"))
        #expect(key(.spanish, "perro") != key(.spanish, "pero"))
        #expect(key(.french, "ou") != key(.french, "où"))
        #expect(key(.french, "café") == key(.french, "cafe\u{301}"))
        #expect(key(.french, "café") != key(.spanish, "café"))
        #expect(key(.mandarin, "mā") != key(.mandarin, "mǎ"))
        #expect(key(.hindi, "kal") != key(.hindi, "khal"))
    }

    @Test func contextQuizPreservesAccentsAndTones() {
        #expect(QuizGenerator.blank("ou", in: "Où est la gare ?") == nil)
        #expect(QuizGenerator.blank("sí", in: "Si quieres, sí.") == "Si quieres, _____.")
        #expect(QuizGenerator.blank("mā", in: "mǎ") == nil)
    }

    @Test func onlyInactiveSpeechModelsCanBeReleased() {
        let locales = ["en-GB", "es-ES", "zh-Hans-CN", "ar-SA", "fr-CA"].map(Locale.init(identifier:))
        let offered = HeritageLanguage.spanish.configuration.releasableSpeechLocales(locales, installing: ["zh-CN", "fr-FR"])
        #expect(offered == [Locale(identifier: "ar-SA")])
    }
}
