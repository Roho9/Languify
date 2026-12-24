import Foundation

/// Constructed at the outgoing capture boundary, before recognition begins.
/// A revision must never be reused in a room after withdrawal or a language switch.
public struct ConversationScope: Sendable, Equatable {
    public let account: String
    public let room: String
    public let revision: Int
    public let task: ConversationTask

    public init(account: String, room: String, revision: Int, task: ConversationTask) {
        self.account = account
        self.room = room
        self.revision = revision
        self.task = task
    }
}

/// Transient. Never encode raw turns or review cards into learning history.
/// `isolated` requires a clean, outgoing-only segment. If echo, overlap,
/// clipping or missing samples could change its meaning, pass false.
public struct ConversationTurn: Sendable {
    public let scope: ConversationScope
    public let text: String
    public let confidence: Double?
    public let assisted: Bool
    public let isolated: Bool
    public let alternatives: [String]
    public let edited: Bool
    public let id: UUID
    public let startMS: Int
    public let durationMS: Int

    public init(
        scope: ConversationScope, text: String, confidence: Double?, assisted: Bool,
        isolated: Bool, alternatives: [String] = [], edited: Bool = false,
        id: UUID = UUID(), startMS: Int = 0, durationMS: Int = 0
    ) {
        self.scope = scope
        self.text = text
        self.confidence = confidence
        self.assisted = assisted
        self.isolated = isolated
        self.alternatives = alternatives
        self.edited = edited
        self.id = id
        self.startMS = startMS
        self.durationMS = durationMS
    }
}

public enum ConversationSkill: String, Codable, Sendable {
    case chooseTime, askFollowUp, offerAlternatives, requestClarification
}

public struct ConversationReview: Equatable, Sendable {
    public let scope: ConversationScope
    public let turnID: UUID
    public let quote: String
    public let confidence: Double?
    public let skill: ConversationSkill
    public let strength: String
    public let alternative: ConversationPhrase
    public let why: String
    public let assisted: Bool
    public let edited: Bool

    public var register: String { scope.task.register }
    public var retry: String {
        if skill == .requestClarification {
            return scope.task.goal == .restaurant
                ? "Now you missed the party size. Ask to hear just that part again."
                : "Now you missed the platform. Ask to hear just that part again."
        }
        return scope.task.retry
    }
    public var sourceLabel: String {
        if edited { return "Your edited text · practice only" }
        return assisted ? "Your words · with help" : "Your words · without a hint"
    }
}

public enum ConversationCoach {

    public enum Abstention: Sendable, Equatable {
        case noConsent, helper, staleScope, unreliableAudio, ambiguousRecognition, unsupported
    }

    public enum Decision: Sendable, Equatable {
        case accepted(ConversationReview)
        case abstain(Abstention)
    }

    public static func review(
        _ turn: ConversationTurn, current: ConversationScope, mutualConsent: Bool, helper: Bool
    ) -> ConversationReview? {
        guard case .accepted(let review) = evaluate(
            turn, current: current, mutualConsent: mutualConsent, helper: helper
        ) else { return nil }
        return review
    }

    /// No shared context is needed. A match can describe a choice or question,
    /// but cannot establish comprehension, success, timing or intelligibility.
    public static func evaluate(
        _ turn: ConversationTurn, current: ConversationScope, mutualConsent: Bool, helper: Bool
    ) -> Decision {
        guard mutualConsent else { return .abstain(.noConsent) }
        guard !helper else { return .abstain(.helper) }
        guard turn.scope == current, current.revision >= 0,
              !current.room.isEmpty, !current.account.isEmpty else { return .abstain(.staleScope) }
        guard turn.text.utf8.count <= 1024, !turn.text.isEmpty else { return .abstain(.unsupported) }
        if !turn.edited {
            guard turn.isolated, let confidence = turn.confidence, (0.90...1).contains(confidence),
                  turn.startMS >= 0, turn.durationMS >= 0 else { return .abstain(.unreliableAudio) }
        }

        let task = current.task
        let lesson = task.lesson
        let input = key(turn.text)
        let skill: ConversationSkill
        let strength: String
        let why: String
        let alternative: ConversationPhrase
        let forms: [String]
        let followUp = [lesson.heard.native, lesson.heard.reading] + lesson.variants
        if followUp.map(key).contains(input) {
            forms = followUp
            alternative = lesson.alternative
            switch (task.goal, task.role) {
            case (.restaurant, .booking):
                skill = .askFollowUp
                strength = "The short reply gives a time and asks about outdoor seating."
                why = "That can work as it is. Try including the party size from your task so the host can confirm everything at once."
            case (.train, .booking):
                skill = .askFollowUp
                strength = "The reply picks a time and asks for the platform."
                why = "Try putting the time into the question. That makes it clear which train you mean."
            case (_, .host):
                skill = .offerAlternatives
                strength = "The reply explains the change and gives two other times."
                why = "Try asking which time works for the other person. It invites them to choose or suggest another option."
            }
        } else if let choice = task.timeChoices.first(where: { $0.match.map(key).contains(input) }) {
            forms = choice.match
            skill = .chooseTime
            alternative = choice.suggestion
            strength = "The reply clearly names a time that works."
            why = "That short answer can stand on its own. Try a polite closing when speaking with a stranger."
        } else if [task.repeatRequest.native, task.repeatRequest.reading].map(key).contains(input) {
            forms = [task.repeatRequest.native, task.repeatRequest.reading]
            skill = .requestClarification
            alternative = task.clarification
            strength = "The question asks for another chance to listen."
            why = "If the time is the part you missed, asking for just that detail can keep things moving."
        } else {
            return .abstain(.unsupported)
        }

        // Every hypothesis must be an equivalent rendering of this one card.
        // A different valid choice is still a conflict.
        if !turn.edited {
            let valid = Set(forms.map(key))
            guard turn.alternatives.count <= 8, turn.alternatives.allSatisfy({
                $0.utf8.count <= 1024 && valid.contains(key($0))
            }) else { return .abstain(.ambiguousRecognition) }
        }
        return .accepted(ConversationReview(
            scope: current, turnID: turn.id, quote: turn.text, confidence: turn.edited ? nil : turn.confidence,
            skill: skill, strength: strength, alternative: alternative, why: why,
            assisted: turn.assisted, edited: turn.edited
        ))
    }

    /// Treat sentence punctuation as a word boundary, never erase words or
    /// accents. An extra name, number, negative, or instruction causes a miss.
    private static func key(_ text: String) -> String {
        let marks = "….,!?¿¡。？！、，؟،।"
        let tokenized = text.lowercased()
            .split { $0.isWhitespace || marks.contains($0) }
        let separator = HeritageLanguage.mandarin.configuration.nativeScriptRatio(text) == 1 ? "" : " "
        return tokenized.joined(separator: separator)
    }
}
