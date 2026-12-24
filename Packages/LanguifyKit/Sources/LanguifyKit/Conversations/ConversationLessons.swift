/// Authored pilot pairs, pending independent speaker review. Each row maps
/// a *whole* turn to one optional expansion for that particular role.
struct ConversationLesson: Sendable {
    let hint: ConversationPhrase
    let heard: ConversationPhrase
    let alternative: ConversationPhrase
    let variants: [String]

    init(_ hint: ConversationPhrase, _ heard: ConversationPhrase,
         _ alternative: ConversationPhrase, variants: [String] = []) {
        self.hint = hint
        self.heard = heard
        self.alternative = alternative
        self.variants = variants
    }
}

extension ConversationTask {
    var lesson: ConversationLesson {
        switch (goal, role) {
        case (.restaurant, .booking): diner
        case (.restaurant, .host): restaurantHost
        case (.train, .booking): traveler
        case (.train, .host): stationAgent
        }
    }

    private var diner: ConversationLesson {
        let opening = "Do you have a table…?"
        let short = "Eight works. Outside?"
        let expanded = "Could we book a table outside for four at eight?"
        switch language {
        case .spanish:
            return .init(
                .init("¿Tiene una mesa…?", meaning: opening),
                .init("A las ocho está bien. ¿Afuera?", meaning: short),
                .init("¿Nos puede reservar una mesa afuera para cuatro a las ocho?", meaning: expanded),
                variants: ["A las 8 está bien. ¿Afuera?", "A las ocho está bien. ¿Afuera se puede?"]
            )
        case .french:
            return .init(
                .init("Vous avez une table… ?", meaning: opening),
                .init("Vingt heures, ça va. En terrasse ?", meaning: "Eight in the evening works. On the terrace?"),
                .init("On pourrait réserver une table en terrasse pour quatre à vingt heures ?",
                      meaning: "Could we book a table on the terrace for four at eight in the evening?"),
                variants: ["20 h, ça va. En terrasse ?"]
            )
        case .tamil:
            return .init(
                .init("டேபிள் இருக்கா…?", "Table irukkaa…?", meaning: opening),
                .init("எட்டு மணி சரி. வெளியே உட்காரலாமா?", "Ettu mani sari. Veliye utkaaralaamaa?", meaning: short),
                .init("எட்டு மணிக்கு நாலு பேருக்கு வெளியே ஒரு டேபிள் புக் பண்ணலாமா?",
                      "Ettu manikku naalu perukku veliye oru table book pannalaamaa?", meaning: expanded)
            )
        case .malayalam:
            return .init(
                .init("ഒരു ടേബിൾ ഉണ്ടോ…?", "Oru table undo…?", meaning: opening),
                .init("എട്ടുമണി മതി. പുറത്ത് ഇരിക്കാമോ?", "Ettumani mathi. Purath irikkaamo?", meaning: short),
                .init("എട്ടുമണിക്ക് നാല് പേർക്ക് പുറത്ത് ഒരു ടേബിൾ ബുക്ക് ചെയ്യാമോ?",
                      "Ettumanikku naalu perkku purath oru table book cheyyaamo?", meaning: expanded)
            )
        case .hindi:
            return .init(
                .init("क्या टेबल मिलेगी…?", "Kya table milegi…?", meaning: opening),
                .init("आठ बजे ठीक है। बाहर बैठ सकते हैं?", "Aath baje theek hai. Baahar baith sakte hain?", meaning: short),
                .init("क्या आठ बजे चार लोगों के लिए बाहर एक टेबल बुक हो सकती है?",
                      "Kya aath baje chaar logon ke liye baahar ek table book ho sakti hai?", meaning: expanded)
            )
        case .mandarin:
            return .init(
                .init("请问，还有位子吗？", "Qǐngwèn, hái yǒu wèizi ma?", meaning: "Excuse me, are there any seats left?"),
                .init("八点可以。能坐外面吗？", "Bā diǎn kěyǐ. Néng zuò wàimian ma?", meaning: short),
                .init("能帮我们订一张八点的室外四人桌吗？",
                      "Néng bāng wǒmen dìng yì zhāng bā diǎn de shìwài sìrénzhuō ma?", meaning: expanded)
            )
        case .arabic:
            return .init(
                .init("هل لديكم طاولة…؟", "Hal ladaykum ṭāwila…?", meaning: opening),
                .init("الثامنة مناسبة. هل يمكننا الجلوس في الخارج؟",
                      "Ath-thāmina munāsiba. Hal yumkinunā al-julūs fī al-khārij?", meaning: short),
                .init("هل يمكننا حجز طاولة في الخارج لأربعة أشخاص في الثامنة؟",
                      "Hal yumkinunā ḥajz ṭāwila fī al-khārij li-arbaʿat ashkhāṣ fī ath-thāmina?", meaning: expanded)
            )
        }
    }

    private var restaurantHost: ConversationLesson {
        let opening = "What time?"
        let short = "Seven is full. Six or eight?"
        let expanded = "Seven is full. Would six or eight work for you?"
        switch language {
        case .spanish:
            return .init(
                .init("¿Para qué hora?", meaning: opening),
                .init("A las siete ya no hay lugar. ¿Seis u ocho?", meaning: short),
                .init("A las siete ya no hay lugar. ¿Le viene bien a las seis o a las ocho?", meaning: expanded),
                variants: ["A las siete ya no hay lugar. ¿A las seis o a las ocho?"]
            )
        case .french:
            return .init(
                .init("Pour quelle heure ?", meaning: opening),
                .init("C’est complet à dix-neuf heures. Dix-huit ou vingt heures ?", meaning: short),
                .init("C’est complet à dix-neuf heures. Dix-huit ou vingt heures, ça vous irait ?", meaning: expanded)
            )
        case .tamil:
            return .init(
                .init("எத்தனை மணிக்கு?", "Eththanai manikku?", meaning: opening),
                .init("ஏழு மணிக்கு இடம் இல்ல. ஆறா, எட்டா?", "Ezhu manikku idam illa. Aaraa, ettaa?", meaning: short),
                .init("ஏழு மணிக்கு இடம் இல்ல. ஆறு மணி இல்ல எட்டு மணி உங்களுக்கு சரியா?",
                      "Ezhu manikku idam illa. Aaru mani illa ettu mani ungalukku sariyaa?", meaning: expanded)
            )
        case .malayalam:
            return .init(
                .init("എത്ര മണിക്ക്?", "Ethra manikku?", meaning: opening),
                .init("ഏഴുമണിക്ക് സ്ഥലമില്ല. ആറോ എട്ടോ?", "Ezhumanikku sthalamilla. Aaro etto?", meaning: short),
                .init("ഏഴുമണിക്ക് സ്ഥലമില്ല. ആറുമണിയോ എട്ടുമണിയോ നിങ്ങൾക്ക് സൗകര്യമാണോ?",
                      "Ezhumanikku sthalamilla. Aarumaniyo ettumaniyo ningalkku saukaryamaano?", meaning: expanded)
            )
        case .hindi:
            return .init(
                .init("कितने बजे?", "Kitne baje?", meaning: opening),
                .init("सात बजे जगह नहीं है। छह या आठ बजे?", "Saat baje jagah nahin hai. Chhah ya aath baje?", meaning: short),
                .init("सात बजे जगह नहीं है। आपको छह या आठ बजे ठीक रहेगा?",
                      "Saat baje jagah nahin hai. Aapko chhah ya aath baje theek rahega?", meaning: expanded)
            )
        case .mandarin:
            return .init(
                .init("请问，几点？", "Qǐngwèn, jǐ diǎn?", meaning: opening),
                .init("七点订满了。六点还是八点？", "Qī diǎn dìngmǎn le. Liù diǎn háishi bā diǎn?", meaning: short),
                .init("七点订满了。六点或者八点您方便吗？",
                      "Qī diǎn dìngmǎn le. Liù diǎn huòzhě bā diǎn nín fāngbiàn ma?", meaning: expanded)
            )
        case .arabic:
            return .init(
                .init("في أي ساعة؟", "Fī ayyi sāʿa?", meaning: opening),
                .init("لا توجد طاولات في السابعة. السادسة أم الثامنة؟",
                      "Lā tūjad ṭāwilāt fī as-sābiʿa. As-sādisa am ath-thāmina?", meaning: short),
                .init("لا توجد طاولات في السابعة. هل تناسبكم السادسة أو الثامنة؟",
                      "Lā tūjad ṭāwilāt fī as-sābiʿa. Hal tunāsibukum as-sādisa aw ath-thāmina?", meaning: expanded)
            )
        }
    }

    private var traveler: ConversationLesson {
        let opening = "Is there a train…?"
        let short = "Ten works. Which platform?"
        let expanded = "Which platform does the ten o’clock train leave from?"
        switch language {
        case .spanish:
            return .init(
                .init("¿Hay un tren…?", meaning: opening),
                .init("A las diez está bien. ¿De qué andén?", meaning: short),
                .init("¿De qué andén sale el tren de las diez?", meaning: expanded),
                variants: ["A las 10 está bien. ¿De qué andén?"]
            )
        case .french:
            return .init(
                .init("Il y a un train… ?", meaning: opening),
                .init("Dix heures, ça va. Quel quai ?", meaning: short),
                .init("De quel quai part le train de dix heures ?", meaning: expanded)
            )
        case .tamil:
            return .init(
                .init("ரயில் இருக்கா…?", "Rayil irukkaa…?", meaning: opening),
                .init("பத்து மணி சரி. எந்த பிளாட்பாரம்?", "Paththu mani sari. Endha platform?", meaning: short),
                .init("பத்து மணி ரயில் எந்த பிளாட்பாரத்திலிருந்து கிளம்பும்?",
                      "Paththu mani rayil endha platform-lirundhu kilambum?", meaning: expanded)
            )
        case .malayalam:
            return .init(
                .init("ട്രെയിൻ ഉണ്ടോ…?", "Train undo…?", meaning: opening),
                .init("പത്തുമണി മതി. ഏത് പ്ലാറ്റ്ഫോം?", "Pathumani mathi. Ethu platform?", meaning: short),
                .init("പത്തുമണിക്കുള്ള ട്രെയിൻ ഏത് പ്ലാറ്റ്ഫോമിൽ നിന്നാണ് പുറപ്പെടുന്നത്?",
                      "Pathumanikkulla train ethu platformil ninnaanu purappedunnathu?", meaning: expanded)
            )
        case .hindi:
            return .init(
                .init("क्या कोई ट्रेन है…?", "Kya koi train hai…?", meaning: opening),
                .init("दस बजे ठीक है। कौन सा प्लेटफ़ॉर्म?", "Das baje theek hai. Kaun sa platform?", meaning: short),
                .init("दस बजे की ट्रेन किस प्लेटफ़ॉर्म से चलेगी?",
                      "Das baje ki train kis platform se chalegi?", meaning: expanded)
            )
        case .mandarin:
            return .init(
                .init("请问，有火车吗？", "Qǐngwèn, yǒu huǒchē ma?", meaning: opening),
                .init("十点可以。几号站台？", "Shí diǎn kěyǐ. Jǐ hào zhàntái?", meaning: short),
                .init("十点的火车从几号站台出发？", "Shí diǎn de huǒchē cóng jǐ hào zhàntái chūfā?", meaning: expanded)
            )
        case .arabic:
            return .init(
                .init("هل يوجد قطار…؟", "Hal yūjad qiṭār…?", meaning: opening),
                .init("العاشرة مناسبة. أي رصيف؟", "Al-ʿāshira munāsiba. Ayy raṣīf?", meaning: short),
                .init("من أي رصيف ينطلق قطار العاشرة؟", "Min ayyi raṣīf yanṭaliq qiṭār al-ʿāshira?", meaning: expanded)
            )
        }
    }

    private var stationAgent: ConversationLesson {
        let opening = "Which train?"
        let short = "The nine o’clock train is canceled. Eight or ten?"
        let expanded = "The nine o’clock train is canceled. Would eight or ten work for you?"
        switch language {
        case .spanish:
            return .init(
                .init("¿Qué tren?", meaning: opening),
                .init("Se canceló el tren de las nueve. ¿Ocho o diez?", meaning: short),
                .init("Se canceló el tren de las nueve. ¿Le queda bien el de las ocho o el de las diez?", meaning: expanded)
            )
        case .french:
            return .init(
                .init("Quel train ?", meaning: opening),
                .init("Le train de neuf heures est supprimé. Huit ou dix heures ?", meaning: short),
                .init("Le train de neuf heures est supprimé. Celui de huit heures ou de dix heures vous conviendrait ?", meaning: expanded)
            )
        case .tamil:
            return .init(
                .init("எந்த ரயில்?", "Endha rayil?", meaning: opening),
                .init("ஒன்பது மணி ரயில் ரத்து. எட்டா, பத்தா?", "Onbadhu mani rayil raththu. Ettaa, paththaa?", meaning: short),
                .init("ஒன்பது மணி ரயில் ரத்து. எட்டு மணி இல்ல பத்து மணி உங்களுக்கு சரியா?",
                      "Onbadhu mani rayil raththu. Ettu mani illa paththu mani ungalukku sariyaa?", meaning: expanded)
            )
        case .malayalam:
            return .init(
                .init("ഏത് ട്രെയിൻ?", "Ethu train?", meaning: opening),
                .init("ഒമ്പതുമണിക്കുള്ള ട്രെയിൻ റദ്ദാക്കി. എട്ടോ പത്തോ?",
                      "Ombathumanikkulla train raddaakki. Etto patho?", meaning: short),
                .init("ഒമ്പതുമണിക്കുള്ള ട്രെയിൻ റദ്ദാക്കി. എട്ടുമണിയോ പത്തുമണിയോ നിങ്ങൾക്ക് സൗകര്യമാണോ?",
                      "Ombathumanikkulla train raddaakki. Ettumaniyo pathumaniyo ningalkku saukaryamaano?", meaning: expanded)
            )
        case .hindi:
            return .init(
                .init("कौन सी ट्रेन?", "Kaun si train?", meaning: opening),
                .init("नौ बजे की ट्रेन रद्द हो गई है। आठ या दस बजे?", "Nau baje ki train radd ho gayi hai. Aath ya das baje?", meaning: short),
                .init("नौ बजे की ट्रेन रद्द हो गई है। आपको आठ या दस बजे ठीक रहेगा?",
                      "Nau baje ki train radd ho gayi hai. Aapko aath ya das baje theek rahega?", meaning: expanded)
            )
        case .mandarin:
            return .init(
                .init("哪趟车？", "Nǎ tàng chē?", meaning: opening),
                .init("九点的车取消了。八点还是十点？",
                      "Jiǔ diǎn de chē qǔxiāo le. Bā diǎn háishi shí diǎn?", meaning: short),
                .init("九点的车取消了。八点或者十点您方便吗？",
                      "Jiǔ diǎn de chē qǔxiāo le. Bā diǎn huòzhě shí diǎn nín fāngbiàn ma?", meaning: expanded)
            )
        case .arabic:
            return .init(
                .init("أي قطار؟", "Ayy qiṭār?", meaning: opening),
                .init("أُلغي قطار التاسعة. الثامنة أم العاشرة؟", "Ulghiya qiṭār at-tāsiʿa. Ath-thāmina am al-ʿāshira?", meaning: short),
                .init("أُلغي قطار التاسعة. هل تناسبكم الثامنة أو العاشرة؟",
                      "Ulghiya qiṭār at-tāsiʿa. Hal tunāsibukum ath-thāmina aw al-ʿāshira?", meaning: expanded)
            )
        }
    }
}
