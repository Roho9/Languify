import Foundation

/// Offline examples written for Languify. Regional wording and romanization
/// still need review by speakers of each language before distribution.
public struct ReplyPractice: Equatable, Sendable {
    /// A lesson can assume a scene. A live lookup needs a standalone
    /// reading and a pronunciation cue that applies outside that scene.
    /// Synthetic checks cover these cues. Speaker review is still pending.
    enum RewindUse: Equatable, Sendable {
        case requiresContext
        case standalone(pronunciation: String)
    }

    public let scene: String
    let rewindUse: RewindUse
    public let question: LocalizedPhrase
    public let focus: LocalizedPhrase
    public let note: String
    public let reply: LocalizedPhrase

    /// Keep accents and punctuation identical in both display modes.
    private static func latin(_ spelling: String, _ english: String) -> LocalizedPhrase {
        LocalizedPhrase(nativeScript: spelling, transliteration: spelling, english: english)
    }

    public static func examples(in language: HeritageLanguage) -> [ReplyPractice] {
        switch language {
        case .tamil:
            [
                ReplyPractice(
                    scene: "At the dinner table",
                    rewindUse: .standalone(pronunciation: "Hold the first vowel in venum. Curl your tongue tip back for the n."),
                    question: .init(nativeScript: "உனக்கு என்ன வேணும்?", transliteration: "Unakku enna venum?", english: "What would you like?"),
                    focus: .init(nativeScript: "வேணும்", transliteration: "venum", english: "want or need"),
                    note: "Here, venum is part of an offer. Unakku means “to you” and fits a familiar conversation. Reply with enakku, “to me”.",
                    reply: .init(nativeScript: "எனக்கு தண்ணீர் வேணும்", transliteration: "enakku thanneer venum", english: "I’d like water.")
                ),
                ReplyPractice(
                    scene: "Planning a visit",
                    rewindUse: .standalone(pronunciation: "In eppo, hold your lips closed a little longer for “pp”."),
                    question: .init(nativeScript: "நீ எப்போ வருவே?", transliteration: "Nee eppo varuve?", english: "When will you come?"),
                    focus: .init(nativeScript: "எப்போ", transliteration: "eppo", english: "when"),
                    note: "A relative is asking about your plans. Naalaikku means “tomorrow”. It gives the day without committing to a time.",
                    reply: .init(nativeScript: "நான் நாளைக்கு வரேன்", transliteration: "naan naalaikku varen", english: "I’m coming tomorrow.")
                ),
                ReplyPractice(
                    scene: "A call from home",
                    rewindUse: .standalone(pronunciation: "In enge, hold the final e a little longer than the first."),
                    question: .init(nativeScript: "நீ எங்கே இருக்கே?", transliteration: "Nee enge irukke?", english: "Where are you?"),
                    focus: .init(nativeScript: "எங்கே", transliteration: "enge", english: "where"),
                    note: "For a casual reply, veetla means “at home”. You might also see the written form veettil.",
                    reply: .init(nativeScript: "நான் வீட்டுல இருக்கேன்", transliteration: "naan veetla irukken", english: "I’m at home.")
                ),
                ReplyPractice(
                    scene: "Catching up after work",
                    rewindUse: .standalone(pronunciation: "For the “pp” in eppadi, keep your lips together a little longer."),
                    question: .init(nativeScript: "இன்னைக்கு நாள் எப்படி போச்சு?", transliteration: "Innaikku naal eppadi pochu?", english: "How was your day?"),
                    focus: .init(nativeScript: "எப்படி", transliteration: "eppadi", english: "how"),
                    note: "Try answering with nallaa, “well”. Add romba before it to say it went really well.",
                    reply: .init(nativeScript: "ரொம்ப நல்லா போச்சு", transliteration: "romba nallaa pochu", english: "It went really well.")
                ),
                ReplyPractice(
                    scene: "When you miss a detail",
                    rewindUse: .standalone(pronunciation: "Hold the final “aa” in purinjuthaa a little longer."),
                    question: .init(nativeScript: "நான் சொன்னது புரிஞ்சுதா?", transliteration: "Naan sonnathu purinjuthaa?", english: "Did you understand what I said?"),
                    focus: .init(nativeScript: "புரிஞ்சுதா", transliteration: "purinjuthaa", english: "did you understand"),
                    note: "Innoru thadavai means “one more time”. Sollunga is a respectful way to ask an older relative to say it.",
                    reply: .init(nativeScript: "இன்னொரு தடவை சொல்லுங்க", transliteration: "innoru thadavai sollunga", english: "Please say it one more time.")
                ),
                ReplyPractice(
                    scene: "Planning a celebration",
                    rewindUse: .standalone(pronunciation: "For “kk” in virundhukku, hold the back of your tongue up a little longer."),
                    question: .init(nativeScript: "விருந்துக்கு என்ன கொண்டு வரலாம்?", transliteration: "Virundhukku enna kondu varalaam?", english: "What could we bring to the feast?"),
                    focus: .init(nativeScript: "விருந்துக்கு", transliteration: "virundhukku", english: "for the feast"),
                    note: "Kondu varen makes an offer to bring something. Swap out pazham, “fruit”, for the dish you want to bring.",
                    reply: .init(nativeScript: "நான் பழம் கொண்டு வரேன்", transliteration: "naan pazham kondu varen", english: "I’ll bring fruit.")
                )
            ]
        case .malayalam:
            [
                ReplyPractice(
                    scene: "At the dinner table",
                    rewindUse: .standalone(pronunciation: "In venam, hold the first vowel and curl your tongue tip back for the n."),
                    question: .init(nativeScript: "നിനക്ക് എന്ത് വേണം?", transliteration: "Ninakku enthu venam?", english: "What would you like?"),
                    focus: .init(nativeScript: "വേണം", transliteration: "venam", english: "want or need"),
                    note: "Here, venam is part of an offer. Ninakku means “to you” and fits a familiar conversation. Reply with enikku, “to me”.",
                    reply: .init(nativeScript: "എനിക്ക് വെള്ളം വേണം", transliteration: "enikku vellam venam", english: "I’d like water.")
                ),
                ReplyPractice(
                    scene: "Planning a visit",
                    rewindUse: .standalone(pronunciation: "Hold your lips together a little longer for the “pp” in eppol."),
                    question: .init(nativeScript: "നീ എപ്പോൾ വരും?", transliteration: "Nee eppol varum?", english: "When will you come?"),
                    focus: .init(nativeScript: "എപ്പോൾ", transliteration: "eppol", english: "when"),
                    note: "A relative is asking about your plans. Naale means “tomorrow”. You can use varaam to offer to come.",
                    reply: .init(nativeScript: "ഞാൻ നാളെ വരാം", transliteration: "njaan naale varaam", english: "I can come tomorrow.")
                ),
                ReplyPractice(
                    scene: "A call from home",
                    rewindUse: .standalone(pronunciation: "In evideyaanu, stretch the “aa” after the y."),
                    question: .init(nativeScript: "നീ എവിടെയാണ്?", transliteration: "Nee evideyaanu?", english: "Where are you?"),
                    focus: .init(nativeScript: "എവിടെയാണ്", transliteration: "evideyaanu", english: "where are"),
                    note: "Evide asks for a place. Veettil means “at home”. Ippol adds “right now”.",
                    reply: .init(nativeScript: "ഞാൻ ഇപ്പോൾ വീട്ടിലാണ്", transliteration: "njaan ippol veettilaanu", english: "I’m at home right now.")
                ),
                ReplyPractice(
                    scene: "Catching up after work",
                    rewindUse: .standalone(pronunciation: "Hold the “aa” in the middle of enganeyaayirunnu."),
                    question: .init(nativeScript: "ഇന്നത്തെ ദിവസം എങ്ങനെയായിരുന്നു?", transliteration: "Innathe divasam enganeyaayirunnu?", english: "How was your day?"),
                    focus: .init(nativeScript: "എങ്ങനെയായിരുന്നു", transliteration: "enganeyaayirunnu", english: "how was it"),
                    note: "Listen for engane, “how”. Start with nalla divasam, “a good day”, then add valare to make it a very good one.",
                    reply: .init(nativeScript: "വളരെ നല്ല ദിവസമായിരുന്നു", transliteration: "valare nalla divasamaayirunnu", english: "It was a very good day.")
                ),
                ReplyPractice(
                    scene: "When you miss a detail",
                    rewindUse: .standalone(pronunciation: "Keep the s sound going a little longer for “ss” in manassilaayo."),
                    question: .init(nativeScript: "പറഞ്ഞത് മനസ്സിലായോ?", transliteration: "Paranjathu manassilaayo?", english: "Did you understand what was said?"),
                    focus: .init(nativeScript: "മനസ്സിലായോ", transliteration: "manassilaayo", english: "did you understand"),
                    note: "Onnukoodi asks for another try. Add pathukke if it would help to hear the words more slowly.",
                    reply: .init(nativeScript: "ഒന്നുകൂടി പതുക്കെ പറയാമോ?", transliteration: "onnukoodi pathukke parayaamo?", english: "Could you say it again slowly?")
                ),
                ReplyPractice(
                    scene: "Planning a celebration",
                    rewindUse: .standalone(pronunciation: "In virunninu, hold the n sound a little longer for “nn”."),
                    question: .init(nativeScript: "വിരുന്നിന് എന്ത് കൊണ്ടുവരാം?", transliteration: "Virunninu enthu konduvaraam?", english: "What could we bring to the feast?"),
                    focus: .init(nativeScript: "വിരുന്നിന്", transliteration: "virunninu", english: "for the feast"),
                    note: "Use njaan to volunteer. Pazhangal means “fruits”. Try naming something else you could bring.",
                    reply: .init(nativeScript: "ഞാൻ പഴങ്ങൾ കൊണ്ടുവരാം", transliteration: "njaan pazhangal konduvaraam", english: "I can bring fruit.")
                )
            ]
        case .mandarin:
            [
                ReplyPractice(
                    scene: "At the dinner table",
                    rewindUse: .standalone(pronunciation: "Dip your pitch low on xiǎng for the third tone."),
                    question: .init(nativeScript: "你想喝什么？", transliteration: "Nǐ xiǎng hē shénme?", english: "What would you like to drink?"),
                    focus: .init(nativeScript: "想", transliteration: "xiǎng", english: "would like to"),
                    note: "Keep xiǎng hē, “would like to drink”. Change nǐ to wǒ and replace the question word with your drink.",
                    reply: .init(nativeScript: "我想喝水。", transliteration: "Wǒ xiǎng hē shuǐ.", english: "I’d like to drink water.")
                ),
                ReplyPractice(
                    scene: "Planning a visit",
                    rewindUse: .standalone(pronunciation: "In shénme shíhou, let your pitch rise on shén and shí."),
                    question: .init(nativeScript: "你什么时候来？", transliteration: "Nǐ shénme shíhou lái?", english: "When are you coming?"),
                    focus: .init(nativeScript: "什么时候", transliteration: "shénme shíhou", english: "when"),
                    note: "Put the day before lái, “come”. Swap míngtiān for jīntiān to say you’re coming today.",
                    reply: .init(nativeScript: "我明天来。", transliteration: "Wǒ míngtiān lái.", english: "I’m coming tomorrow.")
                ),
                ReplyPractice(
                    scene: "A call from home",
                    rewindUse: .standalone(pronunciation: "Say nǎr as one syllable with an r sound at the end."),
                    question: .init(nativeScript: "你在哪儿？", transliteration: "Nǐ zài nǎr?", english: "Where are you?"),
                    focus: .init(nativeScript: "哪儿", transliteration: "nǎr", english: "where"),
                    note: "You might hear nǎlǐ instead of nǎr at home. In your answer, keep zài and give your location.",
                    reply: .init(nativeScript: "我在家里。", transliteration: "Wǒ zài jiālǐ.", english: "I’m at home.")
                ),
                ReplyPractice(
                    scene: "Catching up after work",
                    rewindUse: .standalone(pronunciation: "In zěnmeyàng, let your pitch fall on yàng."),
                    question: .init(nativeScript: "今天过得怎么样？", transliteration: "Jīntiān guò de zěnmeyàng?", english: "How was your day?"),
                    focus: .init(nativeScript: "怎么样", transliteration: "zěnmeyàng", english: "how was it"),
                    note: "Tǐng hǎo de means “pretty good”. Try the short version first, then add jīntiān, “today”.",
                    reply: .init(nativeScript: "今天挺好的。", transliteration: "Jīntiān tǐng hǎo de.", english: "Today was pretty good.")
                ),
                ReplyPractice(
                    scene: "When you miss a detail",
                    rewindUse: .standalone(pronunciation: "In qīngchu, keep qīng high and level."),
                    question: .init(nativeScript: "你听清楚了吗？", transliteration: "Nǐ tīng qīngchu le ma?", english: "Did you hear that clearly?"),
                    focus: .init(nativeScript: "清楚", transliteration: "qīngchu", english: "clearly"),
                    note: "Use zài before shuō to ask someone to say something again. Yí biàn means “one time through”.",
                    reply: .init(nativeScript: "能再说一遍吗？", transliteration: "Néng zài shuō yí biàn ma?", english: "Could you say it again?")
                ),
                ReplyPractice(
                    scene: "Planning a celebration",
                    rewindUse: .standalone(pronunciation: "Start high and drop your pitch as you say dài."),
                    question: .init(nativeScript: "聚会带什么好？", transliteration: "Jùhuì dài shénme hǎo?", english: "What should we bring to the gathering?"),
                    focus: .init(nativeScript: "带", transliteration: "dài", english: "bring along"),
                    note: "Start with wǒ dài to volunteer. Diǎn before shuǐguǒ means “some” and leaves the amount open.",
                    reply: .init(nativeScript: "我带点水果。", transliteration: "Wǒ dài diǎn shuǐguǒ.", english: "I’ll bring some fruit.")
                )
            ]
        case .hindi:
            [
                ReplyPractice(
                    scene: "At the dinner table",
                    rewindUse: .standalone(pronunciation: "In chaahiye, hold the “aa” just after “ch”."),
                    question: .init(nativeScript: "तुम्हें क्या चाहिए?", transliteration: "Tumhein kya chaahiye?", english: "What would you like?"),
                    focus: .init(nativeScript: "चाहिए", transliteration: "chaahiye", english: "want or need"),
                    note: "Tumhein means “to you” in this offer. Start your answer with mujhe, “to me”, and name what you want.",
                    reply: .init(nativeScript: "मुझे पानी चाहिए।", transliteration: "Mujhe paani chaahiye.", english: "I’d like water.")
                ),
                ReplyPractice(
                    scene: "Planning a visit",
                    rewindUse: .standalone(pronunciation: "Say kab in one beat, ending on b."),
                    question: .init(nativeScript: "हम कब मिलें?", transliteration: "Ham kab milein?", english: "When shall we meet?"),
                    focus: .init(nativeScript: "कब", transliteration: "kab", english: "when"),
                    note: "Kal can mean yesterday or tomorrow. Here you’re making a plan, so kal shaam means tomorrow evening.",
                    reply: .init(nativeScript: "कल शाम को मिलते हैं।", transliteration: "Kal shaam ko milte hain.", english: "Let’s meet tomorrow evening.")
                ),
                ReplyPractice(
                    scene: "A call from home",
                    rewindUse: .standalone(pronunciation: "In kahaan, let some air through your nose on the long “aa”."),
                    question: .init(nativeScript: "तुम कहाँ हो?", transliteration: "Tum kahaan ho?", english: "Where are you?"),
                    focus: .init(nativeScript: "कहाँ", transliteration: "kahaan", english: "where"),
                    note: "Ghar par means “at home”. Listen for ho with tum, then switch to hoon when you speak about yourself.",
                    reply: .init(nativeScript: "मैं घर पर हूँ।", transliteration: "Main ghar par hoon.", english: "I’m at home.")
                ),
                ReplyPractice(
                    scene: "Catching up after work",
                    rewindUse: .standalone(pronunciation: "Say kaisa in two beats, “kai” then “sa”."),
                    question: .init(nativeScript: "आज का दिन कैसा रहा?", transliteration: "Aaj ka din kaisa raha?", english: "How was your day?"),
                    focus: .init(nativeScript: "कैसा", transliteration: "kaisa", english: "how was it"),
                    note: "Achchha describes din, “day”. You can use this reply whichever gender you are.",
                    reply: .init(nativeScript: "बहुत अच्छा रहा।", transliteration: "Bahut achchha raha.", english: "It went very well.")
                ),
                ReplyPractice(
                    scene: "When you miss a detail",
                    rewindUse: .standalone(pronunciation: "In samajh mein aayi, let some air through your nose on mein."),
                    question: .init(nativeScript: "मेरी बात समझ में आई?", transliteration: "Meri baat samajh mein aayi?", english: "Did you understand what I meant?"),
                    focus: .init(nativeScript: "समझ में आई", transliteration: "samajh mein aayi", english: "did you understand"),
                    note: "Ek baar phir asks for one more try. Bataaiye is a respectful request you can use with a grandparent.",
                    reply: .init(nativeScript: "एक बार फिर बताइए।", transliteration: "Ek baar phir bataaiye.", english: "Please tell me again.")
                ),
                ReplyPractice(
                    scene: "Planning a celebration",
                    rewindUse: .standalone(pronunciation: "In daavat, hold the first vowel longer than the second."),
                    question: .init(nativeScript: "दावत में क्या ले जाएँ?", transliteration: "Daavat mein kya le jaayen?", english: "What should we take to the party?"),
                    focus: .init(nativeScript: "दावत", transliteration: "daavat", english: "dinner party"),
                    note: "Start with chalo to make a suggestion to someone close. Phal means “fruit”.",
                    reply: .init(nativeScript: "चलो फल ले जाते हैं।", transliteration: "Chalo phal le jaate hain.", english: "Let’s take fruit.")
                )
            ]
        case .spanish:
            [
                ReplyPractice(
                    scene: "At the dinner table",
                    rewindUse: .standalone(pronunciation: "The u in quieres is silent. Stress the first syllable."),
                    question: latin("¿Qué quieres tomar?", "What would you like to drink?"),
                    focus: latin("quieres", "you want"),
                    note: "Switch from quieres to quiero when speaking for yourself. In this offer, tomar means “to drink”.",
                    reply: latin("Quiero agua, gracias.", "I’d like water, thanks.")
                ),
                ReplyPractice(
                    scene: "Planning a visit",
                    rewindUse: .standalone(pronunciation: "Stress cuán in cuándo. Keep “ua” in one syllable."),
                    question: latin("¿Cuándo vienes?", "When are you coming?"),
                    focus: latin("cuándo", "when"),
                    note: "A relative waiting for you asks ¿Cuándo vienes? From your side of the trip, answer with voy, “I’m going”.",
                    reply: latin("Voy mañana por la tarde.", "I’m coming tomorrow afternoon.")
                ),
                ReplyPractice(
                    scene: "A call from home",
                    rewindUse: .standalone(pronunciation: "In dónde, stress the first syllable, “dón”."),
                    question: latin("¿Dónde estás?", "Where are you?"),
                    focus: latin("dónde", "where"),
                    note: "You can leave out yo, “I”. Estoy already tells the listener you’re talking about yourself.",
                    reply: latin("Estoy en casa.", "I’m at home.")
                ),
                ReplyPractice(
                    scene: "Catching up after work",
                    rewindUse: .standalone(pronunciation: "Say te fue in two beats. Keep fue in one syllable."),
                    question: latin("¿Cómo te fue hoy?", "How did things go for you today?"),
                    focus: latin("te fue", "it went for you"),
                    note: "Swap te for me to describe your own day. Try bien, “well”, then add muy for emphasis.",
                    reply: latin("Me fue muy bien.", "It went very well for me.")
                ),
                ReplyPractice(
                    scene: "When you miss a detail",
                    rewindUse: .standalone(pronunciation: "Separate the o and í in oíste. Stress the í."),
                    question: latin("¿Me oíste bien?", "Did you hear me clearly?"),
                    focus: latin("oíste", "you heard"),
                    note: "Lo refers to what you missed. Use puedes with someone you address as tú. With usted, use puede.",
                    reply: latin("¿Lo puedes repetir?", "Can you repeat that?")
                ),
                ReplyPractice(
                    // Llevamos can ask what we took or what we should take.
                    scene: "Planning a celebration",
                    rewindUse: .requiresContext,
                    question: latin("¿Qué llevamos a la fiesta?", "What should we take to the party?"),
                    focus: latin("llevamos", "we take along"),
                    note: "Podemos means “we can”. Follow it with llevar and name the food you’d like to take.",
                    reply: latin("Podemos llevar fruta.", "We can take fruit.")
                )
            ]
        case .arabic:
            [
                ReplyPractice(
                    scene: "At the dinner table",
                    rewindUse: .standalone(pronunciation: "The “sh” in nashrab is one sound, like the start of “ship”."),
                    question: .init(nativeScript: "ماذا نشرب؟", transliteration: "Mādhā nashrab?", english: "What shall we drink?"),
                    focus: .init(nativeScript: "نشرب", transliteration: "nashrab", english: "we drink"),
                    note: "The family is choosing drinks together. Use urīd to say what you want. These examples use Standard Arabic. Your family may say it differently.",
                    reply: .init(nativeScript: "أريد بعض الماء.", transliteration: "Urīd baʿḍ al-māʾ.", english: "I’d like some water.")
                ),
                ReplyPractice(
                    scene: "Planning a visit",
                    rewindUse: .standalone(pronunciation: "In matā, hold the final ā longer than the first a."),
                    question: .init(nativeScript: "متى نلتقي؟", transliteration: "Matā naltaqī?", english: "When shall we meet?"),
                    focus: .init(nativeScript: "متى", transliteration: "matā", english: "when"),
                    note: "Keep naltaqī, “we meet”. Ghadan gives the day and masāʾan narrows it down to the evening.",
                    reply: .init(nativeScript: "نلتقي غدًا مساءً.", transliteration: "Naltaqī ghadan masāʾan.", english: "Let’s meet tomorrow evening.")
                ),
                ReplyPractice(
                    // Unvowelled أنت leaves anta and anti indistinguishable.
                    scene: "A call from home",
                    rewindUse: .requiresContext,
                    question: .init(nativeScript: "أين أنت؟", transliteration: "Ayna anta?", english: "Where are you?"),
                    focus: .init(nativeScript: "أين", transliteration: "ayna", english: "where"),
                    note: "You may hear anta for a male listener or anti for a female listener. Both can reply with anā, “I”.",
                    reply: .init(nativeScript: "أنا في البيت.", transliteration: "Anā fī al-bayt.", english: "I’m at home.")
                ),
                ReplyPractice(
                    // Written يومك does not identify the gendered possessive ending.
                    scene: "Catching up after work",
                    rewindUse: .requiresContext,
                    question: .init(nativeScript: "كيف كان يومك؟", transliteration: "Kayfa kāna yawmuk?", english: "How was your day?"),
                    focus: .init(nativeScript: "كيف", transliteration: "kayfa", english: "how"),
                    note: "The ending of yawmī means “my”. Try kāna yawmī, “my day was”, then add a description.",
                    reply: .init(nativeScript: "كان يومي جميلًا.", transliteration: "Kāna yawmī jamīlan.", english: "I had a lovely day.")
                ),
                ReplyPractice(
                    scene: "When you miss a detail",
                    rewindUse: .standalone(pronunciation: "In wāḍiḥ, hold the ā in the first syllable."),
                    question: .init(nativeScript: "هل الصوت واضح؟", transliteration: "Hal aṣ-ṣawt wāḍiḥ?", english: "Is the sound clear?"),
                    focus: .init(nativeScript: "واضح", transliteration: "wāḍiḥ", english: "clear"),
                    note: "Hal yumkin opens a polite request. Tikrār means “repetition”. Here you’re asking to hear the question again.",
                    reply: .init(nativeScript: "هل يمكن تكرار السؤال؟", transliteration: "Hal yumkin tikrār as-suʾāl?", english: "Could you repeat the question?")
                ),
                ReplyPractice(
                    scene: "Planning a celebration",
                    rewindUse: .standalone(pronunciation: "Say nuḥḍir in two beats, “nuḥ” then “ḍir”."),
                    question: .init(nativeScript: "ماذا نُحضِر للحفلة؟", transliteration: "Mādhā nuḥḍir lil-ḥafla?", english: "What should we bring to the party?"),
                    focus: .init(nativeScript: "نُحضِر", transliteration: "nuḥḍir", english: "we bring"),
                    note: "Saʾuḥḍir means “I’ll bring”. Name an item after baʿḍ, “some”, to make an offer.",
                    reply: .init(nativeScript: "سأُحضِر بعض الفاكهة.", transliteration: "Saʾuḥḍir baʿḍ al-fākiha.", english: "I’ll bring some fruit.")
                )
            ]
        case .french:
            [
                ReplyPractice(
                    scene: "At the dinner table",
                    rewindUse: .standalone(pronunciation: "Round your lips for “eu” in veux. The x is silent here."),
                    question: latin("Tu veux boire quoi ?", "What would you like to drink?"),
                    focus: latin("veux", "want"),
                    note: "With family, you may hear quoi at the end of a question. Try je voudrais, “I’d like”, to ask politely.",
                    reply: latin("Je voudrais de l’eau, merci.", "I’d like some water, thanks.")
                ),
                ReplyPractice(
                    scene: "Planning a visit",
                    rewindUse: .standalone(pronunciation: "In quand, let air through your nose on “an”. The d is silent here."),
                    question: latin("Tu viens quand ?", "When are you coming?"),
                    focus: latin("quand", "when"),
                    note: "Keep the verb sound in viens as you switch from tu to je. Demain soir gives the day and time together.",
                    reply: latin("Je viens demain soir.", "I’m coming tomorrow evening.")
                ),
                ReplyPractice(
                    scene: "A call from home",
                    rewindUse: .standalone(pronunciation: "Say où in one beat with rounded lips."),
                    question: latin("Tu es où ?", "Where are you?"),
                    focus: latin("où", "where"),
                    note: "Tu es often sounds like t’es in conversation. Start with je suis for “I am”, then add a place.",
                    reply: latin("Je suis à la maison.", "I’m at home.")
                ),
                ReplyPractice(
                    scene: "Catching up after work",
                    rewindUse: .standalone(pronunciation: "In bien passé, let air through your nose on the vowel in bien."),
                    question: latin("Ça s’est bien passé aujourd’hui ?", "Did it go well today?"),
                    focus: latin("bien passé", "gone well"),
                    note: "Echo the wording in the question. Add très before bien to say things went very well.",
                    reply: latin("Ça s’est très bien passé.", "It went very well.")
                ),
                ReplyPractice(
                    scene: "When you miss a detail",
                    rewindUse: .standalone(pronunciation: "In entendu, round your lips for the final u."),
                    question: latin("Tu as bien entendu ?", "Did you hear clearly?"),
                    focus: latin("entendu", "heard"),
                    note: "Redis-le asks someone close to say it again. Add plus lentement if you’d like them to slow down.",
                    reply: latin("Redis-le plus lentement, s’il te plaît.", "Say it again more slowly, please.")
                ),
                ReplyPractice(
                    scene: "Planning a celebration",
                    rewindUse: .standalone(pronunciation: "In apporte, the two p letters make one p sound."),
                    question: latin("On apporte quoi pour la fête ?", "What should we bring to the party?"),
                    focus: latin("apporte", "bring"),
                    note: "On often means “we” in conversation. Use on peut apporter to suggest something you could bring together.",
                    reply: latin("On peut apporter des fruits.", "We can bring fruit.")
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
