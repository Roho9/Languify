/// Short turns are common. A complete time choice can support a polite
/// reformulation even if there is no evidence of the rest of the plan.
struct TimeChoice {
    let match: [String]
    let suggestion: ConversationPhrase
}

extension ConversationTask {
    var timeChoices: [TimeChoice] {
        guard role == .booking else { return [] }
        let six = "Six o’clock, please."
        let eight = "Eight o’clock, please."
        let ten = "Ten o’clock, please."
        let early, common, late: TimeChoice
        switch language {
        case .spanish:
            early = .init(match: ["A las seis está bien", "A las 6 está bien", "A las seis me viene bien"],
                          suggestion: .init("A las seis, por favor.", meaning: six))
            common = .init(match: ["A las ocho está bien", "A las 8 está bien", "A las ocho me viene bien"],
                           suggestion: .init("A las ocho, por favor.", meaning: eight))
            late = .init(match: ["A las diez está bien", "A las 10 está bien", "A las diez me viene bien"],
                         suggestion: .init("A las diez, por favor.", meaning: ten))
        case .french:
            if goal == .restaurant {
                return [
                    .init(match: ["Dix-huit heures, ça va", "18 h ça va"],
                          suggestion: .init("Dix-huit heures, s’il vous plaît.", meaning: "Six in the evening, please.")),
                    .init(match: ["Vingt heures, ça va", "20 h ça va"],
                          suggestion: .init("Vingt heures, s’il vous plaît.", meaning: "Eight in the evening, please."))
                ]
            }
            return [
                .init(match: ["Huit heures, ça va", "8 h ça va"],
                      suggestion: .init("Huit heures, s’il vous plaît.", meaning: eight)),
                .init(match: ["Dix heures, ça va", "10 h ça va"],
                      suggestion: .init("Dix heures, s’il vous plaît.", meaning: ten))
            ]
        case .tamil:
            early = .init(match: ["ஆறு மணி சரி", "Aaru mani sari"],
                          suggestion: .init("ஆறு மணிக்கு, தயவுசெய்து.", "Aaru manikku, thayavuseithu.", meaning: six))
            common = .init(match: ["எட்டு மணி சரி", "Ettu mani sari"],
                           suggestion: .init("எட்டு மணிக்கு, தயவுசெய்து.", "Ettu manikku, thayavuseithu.", meaning: eight))
            late = .init(match: ["பத்து மணி சரி", "Paththu mani sari"],
                         suggestion: .init("பத்து மணிக்கு, தயவுசெய்து.", "Paththu manikku, thayavuseithu.", meaning: ten))
        case .malayalam:
            early = .init(match: ["ആറുമണി മതി", "Aarumani mathi"],
                          suggestion: .init("ആറുമണിക്ക് മതി, നന്ദി.", "Aarumanikku mathi, nandi.", meaning: "Six is fine, thank you."))
            common = .init(match: ["എട്ടുമണി മതി", "Ettumani mathi"],
                           suggestion: .init("എട്ടുമണിക്ക് മതി, നന്ദി.", "Ettumanikku mathi, nandi.", meaning: "Eight is fine, thank you."))
            late = .init(match: ["പത്തുമണി മതി", "Pathumani mathi"],
                         suggestion: .init("പത്തുമണിക്ക് മതി, നന്ദി.", "Pathumanikku mathi, nandi.", meaning: "Ten is fine, thank you."))
        case .hindi:
            early = .init(match: ["छह बजे ठीक है", "Chhah baje theek hai"],
                          suggestion: .init("छह बजे ठीक है, धन्यवाद।", "Chhah baje theek hai, dhanyavaad.", meaning: "Six is fine, thank you."))
            common = .init(match: ["आठ बजे ठीक है", "Aath baje theek hai"],
                           suggestion: .init("आठ बजे ठीक है, धन्यवाद।", "Aath baje theek hai, dhanyavaad.", meaning: "Eight is fine, thank you."))
            late = .init(match: ["दस बजे ठीक है", "Das baje theek hai"],
                         suggestion: .init("दस बजे ठीक है, धन्यवाद।", "Das baje theek hai, dhanyavaad.", meaning: "Ten is fine, thank you."))
        case .mandarin:
            early = .init(match: ["六点可以", "Liù diǎn kěyǐ", "6点可以"],
                          suggestion: .init("六点可以，谢谢。", "Liù diǎn kěyǐ, xièxie.", meaning: "Six is fine, thank you."))
            common = .init(match: ["八点可以", "Bā diǎn kěyǐ", "8点可以"],
                           suggestion: .init("八点可以，谢谢。", "Bā diǎn kěyǐ, xièxie.", meaning: "Eight is fine, thank you."))
            late = .init(match: ["十点可以", "Shí diǎn kěyǐ", "10点可以"],
                         suggestion: .init("十点可以，谢谢。", "Shí diǎn kěyǐ, xièxie.", meaning: "Ten is fine, thank you."))
        case .arabic:
            early = .init(match: ["السادسة مناسبة", "As-sādisa munāsiba"],
                          suggestion: .init("السادسة مناسبة، شكرًا.", "As-sādisa munāsiba, shukran.", meaning: "Six is fine, thank you."))
            common = .init(match: ["الثامنة مناسبة", "Ath-thāmina munāsiba"],
                           suggestion: .init("الثامنة مناسبة، شكرًا.", "Ath-thāmina munāsiba, shukran.", meaning: "Eight is fine, thank you."))
            late = .init(match: ["العاشرة مناسبة", "Al-ʿāshira munāsiba"],
                         suggestion: .init("العاشرة مناسبة، شكرًا.", "Al-ʿāshira munāsiba, shukran.", meaning: "Ten is fine, thank you."))
        }
        return goal == .restaurant ? [early, common] : [common, late]
    }

    var clarification: ConversationPhrase {
        let meaning = "Could you repeat the time?"
        switch language {
        case .spanish: return .init("¿Me puede repetir la hora?", meaning: meaning)
        case .french: return .init("Vous pouvez répéter l’heure ?", meaning: meaning)
        case .tamil: return .init("நேரத்தை இன்னொரு தடவை சொல்ல முடியுமா?", "Neraththai innoru thadavai solla mudiyumaa?", meaning: meaning)
        case .malayalam: return .init("സമയം ഒന്നുകൂടി പറയാമോ?", "Samayam onnukoodi parayaamo?", meaning: meaning)
        case .hindi: return .init("समय फिर से बता देंगे?", "Samay phir se bata denge?", meaning: meaning)
        case .mandarin: return .init("您能再说一遍时间吗？", "Nín néng zài shuō yí biàn shíjiān ma?", meaning: meaning)
        case .arabic: return .init("هل يمكن تكرار الوقت؟", "Hal yumkin takrār al-waqt?", meaning: meaning)
        }
    }
}
