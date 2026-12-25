#if DEBUG
import Foundation
import FoundationModels
import LanguifyKit

/// An on-device model can select the focus of a drill, never author or
/// validate a correction. It receives approved English descriptions only.
@Generable
nonisolated enum DrillFocus {
    case independentRecall
    case changeOneDetail
    case confirmTogether
    case abstain

    func instruction(for skill: ConversationSkill) -> String? {
        switch self {
        case .independentRecall:
            switch skill {
            case .chooseTime: "Without looking, say which time works and add a polite closing."
            case .askFollowUp: "Say your choice from memory, then ask for the detail you still need."
            case .offerAlternatives: "From memory, explain what changed before offering a time."
            case .requestClarification: "Ask for the missing detail in your own words, without the repeat button."
            }
        case .changeOneDetail:
            switch skill {
            case .requestClarification: "Ask about just the part you missed. Leave out the details you already know."
            case .offerAlternatives: "Say what changed first. Leave a pause after your offer for the other person to choose."
            default: "Name the new detail where your partner can hear it clearly. Keep the rest in your own words."
            }
        case .confirmTogether: "Finish with a question that checks you both understood the plan."
        case .abstain: nil
        }
    }
}

actor PilotCoach {
    static let shared = PilotCoach()
    private var running = false

    func focus(for review: ConversationReview, previous: ConversationProgress) async -> String? {
        guard !running, !Task.isCancelled, !review.edited,
              SystemLanguageModel.default.isAvailable,
              SystemLanguageModel.default.supportsLocale(Locale(identifier: "en-US")) else { return nil }
        running = true
        defer { running = false }
        let session = LanguageModelSession(instructions: """
        Choose one speaking drill focus. Prioritize independent recall if help was needed,
        changing a detail for transfer, or checking mutual understanding for a practiced task.
        Abstain if the evidence doesn't support a choice. Never assess fluency.
        """)
        let prompt = """
        Observation: \(review.strength)
        Practice opportunity: \(review.why)
        Assisted: \(review.assisted). Prior independent examples: \(previous.independent).
        Prior assisted examples: \(previous.assisted). Retry: \(review.retry)
        """
        let result = try? await session.respond(to: prompt, generating: DrillFocus.self)
        return Task.isCancelled ? nil : result?.content.instruction(for: review.skill)
    }
}
#endif
