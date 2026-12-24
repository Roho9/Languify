import Foundation

public enum ConversationGoal: String, Codable, CaseIterable, Sendable {
    case restaurant, train

    public var title: String {
        switch self {
        case .restaurant: "Book a table"
        case .train: "Find a train"
        }
    }
}

public enum ConversationRole: String, Codable, CaseIterable, Sendable {
    case booking, host
}

public struct ConversationPhrase: Equatable, Sendable {
    public let native: String
    public let reading: String
    public let meaning: String

    init(_ native: String, _ reading: String? = nil, meaning: String) {
        self.native = native
        self.reading = reading ?? native
        self.meaning = meaning
    }
}

/// Only show the local role. In particular the booking role never sees the
/// available times before the partner offers them. Hints are sentence starters.
public struct ConversationTask: Equatable, Sendable {
    public let language: HeritageLanguage
    public let goal: ConversationGoal
    public let role: ConversationRole

    public init(language: HeritageLanguage, goal: ConversationGoal, role: ConversationRole) {
        self.language = language
        self.goal = goal
        self.role = role
    }

    public var objective: String {
        switch (goal, role) {
        case (.restaurant, .booking):
            "Ask for a table for four at seven. Agree on a time and ask to sit outside."
        case (.restaurant, .host):
            "Seven is full. Offer six or eight. The terrace is open. Check the party size and confirm the plan."
        case (.train, .booking):
            "Ask for the nine o’clock train. Choose a departure and find out which platform to use."
        case (.train, .host):
            "The nine o’clock train is canceled. Offer eight or ten. The eight leaves from platform two and the ten from platform five."
        }
    }

    public var retry: String {
        switch (goal, role) {
        case (.restaurant, .booking): "Now there are three of you. Ask for an outside table at the time you agreed on."
        case (.restaurant, .host): "Six just filled up too. Explain the change and offer eight."
        case (.train, .booking): "Now you need to travel tomorrow. Ask if your chosen train leaves from the same platform."
        case (.train, .host): "The ten now leaves from platform three. Explain the change and check that the traveler understood."
        }
    }

    public var hint: ConversationPhrase { lesson.hint }

    public var repeatRequest: ConversationPhrase {
        let meaning = "Could you say that again?"
        switch language {
        case .spanish: return .init("¿Puede repetirlo?", meaning: meaning)
        case .french: return .init("Vous pouvez répéter ?", meaning: meaning)
        case .tamil: return .init("இன்னொரு தடவை சொல்ல முடியுமா?", "Innoru thadavai solla mudiyumaa?", meaning: meaning)
        case .malayalam: return .init("ഒന്നുകൂടി പറയാമോ?", "Onnukoodi parayaamo?", meaning: meaning)
        case .hindi: return .init("ज़रा फिर से कहेंगे?", "Zara phir se kahenge?", meaning: meaning)
        case .mandarin: return .init("您能再说一遍吗？", "Nín néng zài shuō yí biàn ma?", meaning: meaning)
        case .arabic: return .init("هل يمكن إعادة الكلام؟", "Hal yumkin iʿādat al-kalām?", meaning: meaning)
        }
    }

    public var slowerRequest: ConversationPhrase {
        let meaning = "A little more slowly, please."
        switch language {
        case .spanish: return .init("Un poco más despacio, por favor.", meaning: meaning)
        case .french: return .init("Un peu plus lentement, s’il vous plaît.", meaning: meaning)
        case .tamil: return .init("கொஞ்சம் மெதுவா பேசுங்க.", "Konjam medhuvaa pesunga.", meaning: meaning)
        case .malayalam: return .init("ഒന്ന് പതുക്കെ പറയണേ.", "Onnu pathukke parayane.", meaning: meaning)
        case .hindi: return .init("ज़रा धीरे बोलिए।", "Zara dheere boliye.", meaning: meaning)
        case .mandarin: return .init("请说慢一点。", "Qǐng shuō màn yìdiǎn.", meaning: meaning)
        case .arabic: return .init("ببطء أكثر، من فضلك.", "Bibuṭʾ akthar, min faḍlik.", meaning: meaning)
        }
    }

    var register: String {
        switch language {
        case .spanish: "Everyday Latin American Spanish, with polite address."
        case .french: "Everyday French in France, using vous with a stranger."
        case .hindi: "Polite Hindi for a service encounter."
        case .mandarin: "Polite Mandarin with Simplified Chinese."
        case .arabic: "Modern Standard Arabic. A home dialect may sound different."
        case .tamil: "Everyday spoken Tamil. Local wording varies."
        case .malayalam: "Everyday spoken Malayalam. Local wording varies."
        }
    }
}
