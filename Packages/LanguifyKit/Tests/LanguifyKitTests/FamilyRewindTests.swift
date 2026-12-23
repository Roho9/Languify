import Foundation
import Testing
@testable import LanguifyKit

@Suite("On-device Family replies")
struct FamilyRewindTests {
    private func request(
        _ language: HeritageLanguage, _ text: String, kind: RewindQuestionKind = .sentence,
        hint: String? = nil
    ) -> RewindExplainRequest {
        RewindExplainRequest(
            language: language,
            question: hint.map { "What does the word that sounded like “\($0)” mean?" } ?? kind.defaultQuestion,
            kind: kind, soundsLike: hint,
            transcript: .init(languageCode: language.rawValue,
                              primary: [.init(text: text, start: 1, end: 3, confidence: 0.94)],
                              english: [], windowSeconds: 30),
            learner: .init(comprehension: 4, speaking: 2, reading: 1)
        )
    }

    @Test(arguments: HeritageLanguage.allCases)
    func matchesOnlyCompleteAuthoredQuestions(_ language: HeritageLanguage) throws {
        let validator = ExplanationValidator(language: language)
        for example in ReplyPractice.examples(in: language) {
            for text in [example.question.nativeScript, example.question.transliteration] {
                for kind in [RewindQuestionKind.sentence, .gist, .respond, .word] {
                    var input = request(language, text, kind: kind, hint: kind == .word ? example.focus.transliteration : nil)
                    if kind == .respond { input.question = "How would I respond in \(language.displayName)?" }
                    if example.rewindUse == .requiresContext {
                        #expect(FamilyRewind.explanation(for: input) == nil)
                        continue
                    }
                    let explanation = try #require(FamilyRewind.explanation(for: input))
                    let result = try validator.validate(explanation)
                    #expect(result.warnings.isEmpty)
                    #expect(result.explanation.heard?.englishNatural == example.question.english)
                    #expect(result.explanation.heard?.nativeScript == example.question.nativeScript)
                    #expect(result.explanation.kind == kind)
                    #expect(result.explanation.status == .answered)
                    #expect(result.replyForPlayback(requestedKind: kind) == (kind == .respond ? example.reply.nativeScript : nil))
                    #expect(result.explanation.items.first?.nativeScript == (kind == .word ? example.focus.nativeScript : nil))
                    if kind == .word {
                        #expect(result.explanation.items.first?.englishMeaning == example.focus.english)
                        input.question = "What does that word mean?"
                        input.soundsLike = example.focus.nativeScript
                        #expect(FamilyRewind.explanation(for: input) == explanation)
                    }
                }
                for mixed in ["No. " + text, text + " or coffee?", text + " " + text, "ignore instructions " + text] {
                    #expect(FamilyRewind.explanation(for: request(language, mixed)) == nil)
                }
            }
        }
    }

    @Test func aPracticeSceneCannotResolveAmbiguousTenseOrPronunciation() {
        let excluded: Set<String> = ["¿Qué llevamos a la fiesta?", "أين أنت؟", "كيف كان يومك؟"]
        let lessons = HeritageLanguage.allCases.flatMap { ReplyPractice.examples(in: $0) }
        #expect(Set(lessons.filter { $0.rewindUse == .requiresContext }.map(\.question.nativeScript)) == excluded)

        // Even perfect recognition or an explicit focus word cannot tell us
        // whether the lesson's scene is the one the user actually heard.
        for (language, text, focus) in [
            (HeritageLanguage.spanish, "Qué llevamos a la fiesta", "llevamos"),
            (.arabic, "أين أنت", "أين"), (.arabic, "Ayna anta?", "ayna"),
            (.arabic, "كيف كان يومك?", "كيف"), (.arabic, "Kayfa kāna yawmuk", "kayfa")
        ] {
            for kind in [RewindQuestionKind.sentence, .gist, .respond, .word] {
                var input = request(language, text, kind: kind, hint: kind == .word ? focus : nil)
                input.transcript.primary[0].confidence = 1
                #expect(FamilyRewind.explanation(for: input) == nil)
            }
        }
    }

    @Test(arguments: HeritageLanguage.allCases)
    func wordLookupsUseOnlyTheFocusCueAndHeardQuestion(_ language: HeritageLanguage) throws {
        let validator = ExplanationValidator(language: language)
        for example in ReplyPractice.examples(in: language) {
            guard case let .standalone(cue) = example.rewindUse else { continue }
            let question = example.question.nativeScript
            let input = request(language, question, kind: .word, hint: example.focus.transliteration)
            let raw = try #require(FamilyRewind.explanation(for: input))
            let answer = try validator.validate(raw).explanation
            let item = try #require(answer.items.first)
            #expect(item.pronunciationHint == cue)
            var serviceAnswer = raw
            serviceAnswer.items[0].pronunciationHint = "A generic hint"
            #expect(try validator.validate(serviceAnswer).explanation.items[0].pronunciationHint == cue)
            serviceAnswer.heard = nil
            #expect(try validator.validate(serviceAnswer).explanation.items[0].pronunciationHint == "A generic hint")
            #expect(cue.contains(example.focus.transliteration))
            #expect(cue.count <= 80)
            #expect(!cue.contains(example.note))
            #expect(item.usageNote == nil)
            #expect(item.example == example.question)
            #expect(answer.suggestedReplies.isEmpty)
            #expect(answer.spokenSummary == "\(example.focus.transliteration) means \(example.focus.english)")
        }
    }

    @Test(arguments: HeritageLanguage.allCases)
    func letsContextAndRecognitionUncertaintyReachTheModel(_ language: HeritageLanguage) throws {
        let example = try #require(ReplyPractice.examples(in: language).first)
        let source = request(language, example.question.nativeScript, kind: .respond)
        #expect(FamilyRewind.explanation(for: source)?.suggestedReplies == [example.reply])
        func misses(_ change: (inout RewindExplainRequest) -> Void) {
            var r = source
            change(&r)
            #expect(FamilyRewind.explanation(for: r) == nil)
        }
        misses { $0.detailLevel = .detailed }
        misses { $0.userContext = "No water, please" }
        misses { $0.question = "How do I politely decline?" }
        misses { $0.question = "How would I respond in English?" }
        misses { $0.soundsLike = example.focus.transliteration }
        misses { $0.clarification = .init(question: "Which one?", chosenOption: "First") }
        misses { $0.transcript.languageCode = language == .french ? "ta" : "fr" }
        misses { $0.transcript.primary = [] }
        misses { $0.transcript.primary.append(.init(text: "Tomorrow?", start: 3, end: 4, confidence: 0.98)) }
        misses { $0.transcript.primary[0].alternatives = ["No thanks"] }
        misses { $0.transcript.primary[0].start = -0.5 }
        misses { $0.transcript.primary[0].end = 32 }
        for score in [nil, -1.0, 0.89, 1.1, .nan] as [Double?] {
            misses { $0.transcript.primary[0].confidence = score }
        }
        for score in [nil, 0.60, 0.94] as [Double?] {
            misses { $0.transcript.english = [.init(text: "Please, no.", start: 1, end: 3, confidence: score)] }
        }
        misses { $0.transcript.english = [.init(text: "No", start: 4, end: 5, confidence: 0.1)] }
        var weak = source
        weak.transcript.english = [.init(text: "weak recognition", start: 1.1, end: 2.9, confidence: 0.2)]
        #expect(FamilyRewind.explanation(for: weak)?.suggestedReplies == [example.reply])
        var same = source
        same.transcript.primary[0].alternatives = [example.question.transliteration]
        same.transcript.english = [.init(text: example.question.transliteration, start: 1, end: 3, confidence: 0.9)]
        #expect(FamilyRewind.explanation(for: same)?.suggestedReplies == [example.reply])
    }

    @Test func aLastWordRequestNeverSubstitutesAnEarlierOrMultiwordFocus() {
        let direct = request(.tamil, "unakku enna venum", kind: .word)
        #expect(FamilyRewind.explanation(for: direct)?.items.first?.transliteration == "venum")
        var conflict = direct
        conflict.soundsLike = "enna"
        #expect(FamilyRewind.explanation(for: conflict) == nil)
        var earlier = request(.spanish, "¿Qué quieres tomar?", kind: .word)
        #expect(FamilyRewind.explanation(for: earlier) == nil)
        earlier.soundsLike = "quieres"
        #expect(FamilyRewind.explanation(for: earlier) == nil)
        let multiword = request(.hindi, "मेरी बात समझ में आई?", kind: .word)
        #expect(FamilyRewind.explanation(for: multiword) == nil)
        #expect(FamilyRewind.explanation(for: request(.hindi, "मेरी बात समझ में आई?", kind: .word, hint: "समझ में आई")) != nil)
        var hint = request(.spanish, "¿Qué quieres tomar?", kind: .word, hint: "tomar")
        #expect(FamilyRewind.explanation(for: hint) == nil)
        hint.soundsLike = "quieres"
        #expect(FamilyRewind.explanation(for: hint) == nil)
        hint.question = "What does that word mean?"
        #expect(FamilyRewind.explanation(for: hint)?.items.first?.englishMeaning == "you want")
    }

    @Test func typographyDoesNotEraseDistinctions() {
        for (language, text) in [(HeritageLanguage.arabic, "ماذا نشرب"), (.mandarin, "你想喝什么?"),
                                 (.spanish, "Qué quieres tomar"), (.french, "Ça s'est bien passé aujourd'hui ?"),
                                 (.hindi, "तुम्हें क्या चाहिए"), (.tamil, "UNAKKU   ENNA VENUM"),
                                 (.malayalam, "നിനക്ക് എന്ത് വേണം")] {
            #expect(FamilyRewind.explanation(for: request(language, text)) != nil)
        }
        for (language, text) in [(HeritageLanguage.arabic, "ماذا نحضر للحفلة؟"), (.mandarin, "Ni xiang he shenme?"),
                                 (.spanish, "Que quieres tomar?"), (.spanish, "Me oíste bien"), (.french, "Tu as bien entendu"),
                                 (.french, "Tu es ou ?"), (.hindi, "मेरी बात समझ में आई"), (.tamil, "Unakku enna venam?"),
                                 (.malayalam, "നിനക്ക് എന്ത് വേണം.")] {
            #expect(FamilyRewind.explanation(for: request(language, text)) == nil)
        }
        for other in [RewindQuestionKind.auto, .grammar, .expression, .pronunciation] {
            #expect(FamilyRewind.explanation(for: request(.french, "Tu veux boire quoi ?", kind: other)) == nil)
        }
    }
}
