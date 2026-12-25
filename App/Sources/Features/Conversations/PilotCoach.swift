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

    var instruction: String? {
        switch self {
        case .independentRecall: "Pause before looking at the example. Can you say the key detail from memory?"
        case .changeOneDetail: "Change just one detail. Keep the rest of your reply in your own words."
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
        return Task.isCancelled ? nil : result?.content.instruction
    }
}
#endif
