import Foundation
import LanguifyKit
import Observation
import Speech

/// Only the selected language is required. A companion English model helps
/// with speech that switches between languages.
@Observable
final class SpeechModelManager {
    enum ModelState: Equatable {
        case unknown
        case unsupported
        case notInstalled
        case downloading(Double)
        case installed
        case failed(String)

        var isReady: Bool { self == .installed }
    }

    private(set) var states: [String: ModelState] = [:]

    private var reservations: [Locale] = []
    private var installing: Set<String> = []
    private var releasing: Set<Locale> = []
    private var reservationRevision = 0
    private var refreshRevision: [String: Int] = [:]
    private let loadState: (String) async -> ModelState
    private let loadReservations: () async -> [Locale]

    init(loadState: @escaping (String) async -> ModelState = SpeechModelManager.currentState,
         loadReservations: @escaping () async -> [Locale] = { await AssetInventory.reservedLocales }) {
        self.loadState = loadState
        self.loadReservations = loadReservations
    }

    func releasableLocales(keeping language: HeritageLanguage) -> [Locale] {
        language.configuration.releasableSpeechLocales(reservations, installing: installing)
            .filter { !releasing.contains($0) }
    }

    /// Called only from an explicit user action in Speech models.
    func release(_ locale: Locale, keeping language: HeritageLanguage) async {
        guard releasableLocales(keeping: language).contains(locale) else { return }
        releasing.insert(locale)
        defer { releasing.remove(locale) }
        if await AssetInventory.release(reservedLocale: locale) {
            let stale = states.keys.filter {
                Locale(identifier: $0).language.languageCode == locale.language.languageCode
            }
            for id in stale {
                refreshRevision[id, default: 0] += 1
                states[id] = nil
            }
        }
        await refreshReservations()
    }

    private func refreshReservations() async {
        reservationRevision += 1
        let revision = reservationRevision
        let current = await loadReservations()
        guard revision == reservationRevision else { return }
        reservations = current
    }

    func state(for localeIdentifier: String) -> ModelState {
        states[localeIdentifier] ?? .unknown
    }

    func requiredLocales(for language: HeritageLanguage) -> [String] {
        [language.configuration.speechLocaleIdentifier, language.configuration.englishLocaleIdentifier]
    }

    func isReady(for language: HeritageLanguage) -> Bool {
        state(for: language.configuration.speechLocaleIdentifier).isReady
    }

    func refresh(for language: HeritageLanguage) async {
        // Check installed assets before recording. The two read-only probes
        // and the reservation inventory are independent. Downloads stay serial.
        let config = language.configuration
        async let primary: Void = refreshState(config.speechLocaleIdentifier)
        async let english: Void = refreshState(config.englishLocaleIdentifier)
        await refreshReservations()
        _ = await (primary, english)
    }

    private func refreshState(_ id: String) async {
        guard !installing.contains(id) else { return }
        refreshRevision[id, default: 0] += 1
        let revision = refreshRevision[id]
        let status = await loadState(id)
        if revision == refreshRevision[id] { states[id] = status }
    }

    /// Downloads any missing models for `language`, reporting progress.
    func install(for language: HeritageLanguage) async {
        for id in requiredLocales(for: language) {
            await install(localeIdentifier: id)
        }
    }

    func install(localeIdentifier id: String) async {
        guard installing.insert(id).inserted else { return }
        defer { installing.remove(id) }
        refreshRevision[id, default: 0] += 1
        guard SpeechTranscriber.isAvailable, let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: id)) else {
            states[id] = .unsupported
            return
        }
        let module = SpeechTranscriber(locale: locale, preset: .transcription)
        do {
            _ = try await AssetInventory.reserve(locale: locale)
            await refreshReservations()
            guard let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) else {
                states[id] = await loadState(id)
                return
            }
            states[id] = .downloading(0)
            let progress = request.progress
            let poll = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    self?.states[id] = .downloading(progress.fractionCompleted)
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
            do { try await request.downloadAndInstall() } catch {
                poll.cancel()
                throw error
            }
            poll.cancel()
            states[id] = await loadState(id)
        } catch {
            await refreshReservations()
            let full = reservations.count >= AssetInventory.maximumReservedLocales
            states[id] = .failed(full && !reservations.contains(locale)
                ? "Model limit reached. In Profile, open Speech models to release a language you no longer need."
                : "Couldn’t download this model. Check your connection and available storage.")
            Log.speech.error("Model install failed for \(id, privacy: .public)")
        }
    }

    private static func currentState(_ id: String) async -> ModelState {
        guard SpeechTranscriber.isAvailable, let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: id)) else { return .unsupported }
        let module = SpeechTranscriber(locale: locale, preset: .transcription)
        switch await AssetInventory.status(forModules: [module]) {
        case .installed: return .installed
        case .downloading: return .downloading(0)
        case .supported: return .notInstalled
        case .unsupported: return .unsupported
        @unknown default: return .unknown
        }
    }
}
