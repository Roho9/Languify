import Foundation
import LanguifyKit

/// Everyday words, repair phrases and the expressions from Family replies.
/// These work in quizzes and speaking practice even with an empty journal.
enum StarterWords {
    struct Word: Hashable {
        let nativeScript: String
        let transliteration: String
        let english: String
        var context: LocalizedPhrase? = nil
    }

    static func cards(for language: HeritageLanguage) -> [StudyCard] {
        words(for: language).map { word in
            StudyCard(
                nativeScript: word.nativeScript, transliteration: word.transliteration, englishMeaning: word.english,
                contextSentence: word.context?.transliteration, contextTranslation: word.context?.english
            )
        }
    }

    static func words(for language: HeritageLanguage) -> [Word] {
        // Reuse the prompt the learner saw so they can recover a missing word in context.
        everydayWords(for: language) + ReplyPractice.examples(in: language).map { example in
            let word = example.focus
            return Word(nativeScript: word.nativeScript, transliteration: word.transliteration,
                        english: word.english, context: example.question)
        }
    }

    private static func latin(_ spelling: String, _ english: String) -> Word {
        Word(nativeScript: spelling, transliteration: spelling, english: english)
    }

    private static func everydayWords(for language: HeritageLanguage) -> [Word] {
        switch language {
        case .tamil:
            [
                Word(nativeScript: "தண்ணீர்", transliteration: "thanneer", english: "water"),
                Word(nativeScript: "சாப்பாடு", transliteration: "saappaadu", english: "food, a meal"),
                Word(nativeScript: "வீடு", transliteration: "veedu", english: "house, home"),
                Word(nativeScript: "நாளைக்கு", transliteration: "naalaikku", english: "tomorrow"),
                Word(nativeScript: "இன்னைக்கு", transliteration: "innaikku", english: "today"),
                Word(nativeScript: "தூக்கம்", transliteration: "thookkam", english: "sleep"),
                Word(nativeScript: "பசி", transliteration: "pasi", english: "hunger"),
                Word(nativeScript: "சந்தோஷம்", transliteration: "santhosham", english: "happiness"),
                Word(nativeScript: "வேலை", transliteration: "velai", english: "work, job"),
                Word(nativeScript: "பள்ளிக்கூடம்", transliteration: "pallikkoodam", english: "school"),
                Word(nativeScript: "அம்மா", transliteration: "ammaa", english: "mom"),
                Word(nativeScript: "அப்பா", transliteration: "appaa", english: "dad"),
                Word(nativeScript: "பழம்", transliteration: "pazham", english: "fruit"),
                Word(nativeScript: "இன்னொரு தடவை", transliteration: "innoru thadavai", english: "one more time"),
                Word(nativeScript: "புரியல", transliteration: "puriyala", english: "I don’t understand"),
            ]
        case .malayalam:
            [
                Word(nativeScript: "വെള്ളം", transliteration: "vellam", english: "water"),
                Word(nativeScript: "ചോറ്", transliteration: "choru", english: "cooked rice, a meal"),
                Word(nativeScript: "വീട്", transliteration: "veedu", english: "house, home"),
                Word(nativeScript: "നാളെ", transliteration: "naale", english: "tomorrow"),
                Word(nativeScript: "ഇന്ന്", transliteration: "innu", english: "today"),
                Word(nativeScript: "ഉറക്കം", transliteration: "urakkam", english: "sleep"),
                Word(nativeScript: "വിശപ്പ്", transliteration: "vishappu", english: "hunger"),
                Word(nativeScript: "സന്തോഷം", transliteration: "santhosham", english: "happiness"),
                Word(nativeScript: "ജോലി", transliteration: "joli", english: "work, job"),
                Word(nativeScript: "പഠിത്തം", transliteration: "padiththam", english: "studies, learning"),
                Word(nativeScript: "അമ്മ", transliteration: "amma", english: "mom"),
                Word(nativeScript: "അച്ഛൻ", transliteration: "achchan", english: "dad"),
                Word(nativeScript: "പഴങ്ങൾ", transliteration: "pazhangal", english: "fruit"),
                Word(nativeScript: "ഒന്നുകൂടി", transliteration: "onnukoodi", english: "one more time"),
                Word(nativeScript: "മനസ്സിലായില്ല", transliteration: "manassilaayilla", english: "I didn’t understand"),
            ]
        case .mandarin:
            [
                Word(nativeScript: "水", transliteration: "shuǐ", english: "water"),
                Word(nativeScript: "米饭", transliteration: "mǐfàn", english: "cooked rice"),
                Word(nativeScript: "家", transliteration: "jiā", english: "home"),
                Word(nativeScript: "明天", transliteration: "míngtiān", english: "tomorrow"),
                Word(nativeScript: "今天", transliteration: "jīntiān", english: "today"),
                Word(nativeScript: "睡觉", transliteration: "shuìjiào", english: "to sleep"),
                Word(nativeScript: "饿", transliteration: "è", english: "hungry"),
                Word(nativeScript: "高兴", transliteration: "gāoxìng", english: "happy"),
                Word(nativeScript: "工作", transliteration: "gōngzuò", english: "work, job"),
                Word(nativeScript: "学校", transliteration: "xuéxiào", english: "school"),
                Word(nativeScript: "妈妈", transliteration: "māma", english: "mom"),
                Word(nativeScript: "爸爸", transliteration: "bàba", english: "dad"),
                Word(nativeScript: "水果", transliteration: "shuǐguǒ", english: "fruit"),
                Word(nativeScript: "再说一遍", transliteration: "zài shuō yí biàn", english: "say it one more time"),
                Word(nativeScript: "我没听懂", transliteration: "wǒ méi tīngdǒng", english: "I didn’t understand what I heard"),
            ]
        case .hindi:
            [
                Word(nativeScript: "पानी", transliteration: "paani", english: "water"),
                Word(nativeScript: "खाना", transliteration: "khaana", english: "food, a meal"),
                Word(nativeScript: "घर", transliteration: "ghar", english: "home"),
                Word(nativeScript: "कल शाम", transliteration: "kal shaam", english: "tomorrow evening or yesterday evening"),
                Word(nativeScript: "आज", transliteration: "aaj", english: "today"),
                Word(nativeScript: "नींद", transliteration: "neend", english: "sleep"),
                Word(nativeScript: "भूख", transliteration: "bhookh", english: "hunger"),
                Word(nativeScript: "खुशी", transliteration: "khushi", english: "happiness"),
                Word(nativeScript: "काम", transliteration: "kaam", english: "work"),
                Word(nativeScript: "स्कूल", transliteration: "skool", english: "school"),
                Word(nativeScript: "माँ", transliteration: "maan", english: "mom"),
                Word(nativeScript: "पापा", transliteration: "paapaa", english: "dad"),
                Word(nativeScript: "फल", transliteration: "phal", english: "fruit"),
                Word(nativeScript: "एक बार फिर", transliteration: "ek baar phir", english: "one more time"),
                Word(nativeScript: "समझ नहीं आया", transliteration: "samajh nahin aaya", english: "I didn’t understand"),
            ]
        case .spanish:
            [
                latin("agua", "water"),
                latin("comida", "food, a meal"),
                latin("casa", "house, home"),
                latin("mañana", "tomorrow or morning"),
                latin("hoy", "today"),
                latin("dormir", "to sleep"),
                latin("hambre", "hunger"),
                latin("alegría", "joy"),
                latin("trabajo", "work, job"),
                latin("escuela", "school"),
                latin("mamá", "mom"),
                latin("papá", "dad"),
                latin("fruta", "fruit"),
                latin("otra vez", "one more time"),
                latin("no entendí", "I didn’t understand"),
            ]
        case .arabic:
            [
                Word(nativeScript: "ماء", transliteration: "māʾ", english: "water"),
                Word(nativeScript: "طعام", transliteration: "ṭaʿām", english: "food"),
                Word(nativeScript: "بيت", transliteration: "bayt", english: "house, home"),
                Word(nativeScript: "غدًا", transliteration: "ghadan", english: "tomorrow"),
                Word(nativeScript: "اليوم", transliteration: "al-yawm", english: "today"),
                Word(nativeScript: "نوم", transliteration: "nawm", english: "sleep"),
                Word(nativeScript: "جوع", transliteration: "jūʿ", english: "hunger"),
                Word(nativeScript: "سعادة", transliteration: "saʿāda", english: "happiness"),
                Word(nativeScript: "عمل", transliteration: "ʿamal", english: "work, job"),
                Word(nativeScript: "مدرسة", transliteration: "madrasa", english: "school"),
                Word(nativeScript: "أمي", transliteration: "ummī", english: "my mother"),
                Word(nativeScript: "أبي", transliteration: "abī", english: "my father"),
                Word(nativeScript: "فاكهة", transliteration: "fākiha", english: "fruit"),
                Word(nativeScript: "مرة أخرى", transliteration: "marra ukhrā", english: "one more time"),
                Word(nativeScript: "لم أفهم", transliteration: "lam afham", english: "I didn’t understand"),
            ]
        case .french:
            [
                latin("eau", "water"),
                latin("repas", "meal"),
                latin("maison", "house, home"),
                latin("demain", "tomorrow"),
                latin("aujourd’hui", "today"),
                latin("sommeil", "sleep"),
                latin("faim", "hunger"),
                latin("joie", "joy"),
                latin("travail", "work, job"),
                latin("école", "school"),
                latin("maman", "mom"),
                latin("papa", "dad"),
                latin("fruits", "fruit"),
                latin("encore une fois", "one more time"),
                latin("je n’ai pas compris", "I didn’t understand"),
            ]
        }
    }
}

/// Anything the learner can practise saying.
struct PracticeTarget: Hashable {
    let nativeScript: String
    let transliteration: String
    let english: String
    let entryID: UUID?

    init(nativeScript: String, transliteration: String, english: String, entryID: UUID? = nil) {
        self.nativeScript = nativeScript
        self.transliteration = transliteration
        self.english = english
        self.entryID = entryID
    }

    init(entry: VocabularyEntry) {
        self.init(nativeScript: entry.nativeScript, transliteration: entry.transliteration, english: entry.englishMeaning, entryID: entry.id)
    }

    init(word: StarterWords.Word) {
        self.init(nativeScript: word.nativeScript, transliteration: word.transliteration, english: word.english)
    }

    var speakable: String { nativeScript.isEmpty ? transliteration : nativeScript }
}

