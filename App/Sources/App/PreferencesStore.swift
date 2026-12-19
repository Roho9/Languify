import Foundation
import LanguifyKit
import Observation

/// Owns user preferences, the learner profile and the local usage ledger,
/// persisted as JSON in UserDefaults. None of this contains conversation data.
@Observable
final class PreferencesStore {
    private let defaults: UserDefaults
    private enum Key {
        static let preferences = "languify.preferences.v1"
        static let profile = "languify.profile.v1"
        static let otherLanguages = "languify.otherLanguages.v1"
        static let replies = "languify.replies.v1"
        static let ledger = "languify.usage.v1"
        static let disclosure = "languify.ai-disclosure.v2"
    }

    /// Invalidate suspended work even if the user toggles consent back on
    /// or returns to the original language before a request finishes.
    private(set) var privacyRevision = UUID()
    @ObservationIgnored var onChange: ((UserPreferences, UserPreferences) -> Void)?

    func invalidatePrivacyRevision() {
        privacyRevision = UUID()
    }

    // Keep the original active profile keys so pre-multilingual installs retain
    // their progress. Only learning preferences follow a language switch.
    private var active: UserPreferences
    private var otherLanguages: [String: LanguageProgress]
    private(set) var replies: [String: ReplyConfidence] {
        didSet { save(replies, Key.replies) }
    }

    var progressByLanguage: [String: LanguageProgress] {
        var all = otherLanguages
        all[language.rawValue] = LanguageProgress(preferences: active, profile: profile, replies: replies)
        return all
    }

    func displayPreferences(for language: HeritageLanguage) -> UserPreferences {
        guard language != active.language else { return active }
        var prefs = UserPreferences(language: language)
        otherLanguages[language.rawValue]?.apply(to: &prefs)
        return prefs
    }

    func rateReply(_ scene: String, confidence: ReplyConfidence) {
        replies[scene] = confidence
    }

    var preferences: UserPreferences {
        get { active }
        set { update(newValue) }
    }

    private func update(_ value: UserPreferences, resetting: Bool = false) {
        let oldValue = active
        var next = value
        if oldValue.language != next.language || (oldValue.cloudProcessingConsent && !next.cloudProcessingConsent) {
            invalidatePrivacyRevision()
        }
        if !resetting && oldValue.language != next.language {
            otherLanguages[oldValue.language.rawValue] = LanguageProgress(preferences: oldValue, profile: profile, replies: replies)
            let defaults = UserPreferences(language: next.language)
            let restored = otherLanguages.removeValue(forKey: next.language.rawValue)
                ?? LanguageProgress(preferences: defaults, profile: .seeded(from: defaults.selfRating))
            restored.apply(to: &next)
            profile = restored.profile
            replies = restored.replies
            save(otherLanguages, Key.otherLanguages)
        } else if !resetting && oldValue.selfRating != next.selfRating {
            // A new language starts with default ratings. Adjust untouched
            // estimates only, preserving all measurements and practice.
            for (skill, seed) in LearnerProfile.seeded(from: next.selfRating).scores {
                let previous = profile.score(skill)
                if previous.evidenceCount == 0 && previous.verified == nil {
                    profile.scores[skill] = seed
                }
            }
        }
        active = next
        if active.cloudProcessingConsent {
            defaults.set(AppConfiguration.consentScope, forKey: Key.disclosure)
        } else {
            defaults.removeObject(forKey: Key.disclosure)
        }
        save(active, Key.preferences)
        onChange?(oldValue, active)
    }

    var profile: LearnerProfile {
        didSet { save(profile, Key.profile) }
    }

    var ledger: UsageLedger {
        didSet { save(ledger, Key.ledger) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        var prefs = Self.load(UserPreferences.self, Key.preferences, defaults) ?? UserPreferences()
        // Consent under the old policy or for a different processor does
        // not cover an expanded disclosure, new provider or new server.
        if defaults.string(forKey: Key.disclosure) != AppConfiguration.consentScope {
            prefs.cloudProcessingConsent = false
            prefs.proactiveSuggestions = false
            defaults.removeObject(forKey: Key.disclosure)
        }
        self.active = prefs
        self.otherLanguages = Self.load([String: LanguageProgress].self, Key.otherLanguages, defaults) ?? [:]
        self.replies = Self.load([String: ReplyConfidence].self, Key.replies, defaults) ?? [:]
        self.profile = Self.load(LearnerProfile.self, Key.profile, defaults) ?? .seeded(from: prefs.selfRating)
        self.ledger = Self.load(UsageLedger.self, Key.ledger, defaults) ?? UsageLedger()
    }

    var language: HeritageLanguage { preferences.language }

    func learnerSnapshot(recentWords: [String]) -> LearnerSnapshot {
        LearnerSnapshot(
            comprehension: preferences.selfRating.comprehension,
            speaking: preferences.selfRating.speaking,
            reading: preferences.selfRating.reading,
            recentWords: recentWords
        )
    }

    func completeOnboarding() {
        profile = .seeded(from: preferences.selfRating)
        preferences.hasCompletedOnboarding = true
    }

    /// The journal removes reviews for every language in one operation.
    /// Preserve language choices, ratings and goals, clear all practice results.
    func resetLearningHistory() {
        invalidatePrivacyRevision()
        replies = [:]
        profile = .seeded(from: active.selfRating)
        otherLanguages = otherLanguages.mapValues { progress in
            var reset = progress
            reset.profile = .seeded(from: reset.rating)
            reset.replies = [:]
            return reset
        }
        save(otherLanguages, Key.otherLanguages)
    }

    /// Erases preferences, profile and usage. Used by "Delete all data".
    func resetAll() {
        for key in [Key.preferences, Key.profile, Key.ledger, Key.otherLanguages, Key.replies] { defaults.removeObject(forKey: key) }
        otherLanguages = [:]
        replies = [:]
        update(UserPreferences(), resetting: true)
        profile = .seeded(from: preferences.selfRating)
        ledger = UsageLedger()
    }

    private func save<T: Encodable>(_ value: T, _ key: String) {
        do {
            defaults.set(try JSONEncoder().encode(value), forKey: key)
        } catch {
            Log.data.error("Failed to save \(key, privacy: .public)")
        }
    }

    private static func load<T: Decodable>(_ type: T.Type, _ key: String, _ defaults: UserDefaults) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
