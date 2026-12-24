import Foundation

/// One local profile per account and language. Never store the room, a partner
/// identifier, raw text, speech timing or ASR probabilities in this projection.
/// The turn UUID is generated locally and is never a server credential.
public struct ConversationProgress: Codable, Equatable, Sendable {
    public struct Entry: Codable, Equatable, Identifiable, Sendable {
        public let id: UUID
        public let goal: ConversationGoal
        public let skill: ConversationSkill
        public let assisted: Bool
        public let date: Date
    }

    public let language: HeritageLanguage
    public private(set) var entries: [Entry] = []
    public var independent: Int { entries.count - assisted }
    public var assisted: Int { entries.filter(\.assisted).count }
    public var level: String { "Gathering evidence" }

    public init(language: HeritageLanguage) {
        self.language = language
    }

    /// Only after fresh history consent and explicit learner acceptance.
    /// These counts describe reviewed turns, never a proficiency estimate.
    public mutating func record(_ review: ConversationReview, at date: Date, consent: Bool) {
        guard consent, !review.edited, review.scope.task.language == language,
              !entries.contains(where: { $0.id == review.turnID }) else { return }
        entries.append(Entry(id: review.turnID, goal: review.scope.task.goal, skill: review.skill, assisted: review.assisted, date: date))
        prune(at: date)
    }

    public mutating func remove(turnID: UUID) {
        entries.removeAll { $0.id == turnID }
    }

    public mutating func prune(at date: Date) {
        entries.removeAll { date.timeIntervalSince($0.date) >= 30 * 86_400 }
        if entries.count > 30 { entries.removeFirst(entries.count - 30) }
    }

    /// A practice hypothesis. Revisit repeated assisted attempts first.
    /// An independent reply lets the learner try the skill in a new context
    /// after three days. Removing an entry recomputes this from what remains.
    public func suggestion(at date: Date) -> ConversationGoal {
        let recent = entries.filter { (0..<(30 * 86_400)).contains(date.timeIntervalSince($0.date)) }
        guard let latest = recent.last else { return .restaurant }
        for goal in ConversationGoal.allCases {
            let lastTwo = recent.filter { $0.goal == goal }.suffix(2)
            if lastTwo.count == 2 && lastTwo.allSatisfy(\.assisted) { return goal }
        }
        if latest.assisted || date.timeIntervalSince(latest.date) < 3 * 86_400 { return latest.goal }
        return latest.goal == .restaurant ? .train : .restaurant
    }
}
