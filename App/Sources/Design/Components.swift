import LanguifyKit
import SwiftUI

/// Shared measurements for content. System text styles, semantic colors
/// and the asset catalog accent respond to accessibility and appearance.
enum DesignTokens {
    static let pageInset: CGFloat = 24
    static let readingWidth: CGFloat = 560
    static let surfaceInset: CGFloat = 18
    static let surfaceRadius: CGFloat = 24
    static let controlMinimum: CGFloat = 44
}

// MARK: - Content surfaces

/// Grouped content container. Content uses solid materials; Liquid Glass is
/// reserved for controls and navigation that float above content, per HIG.
struct Card<Content: View>: View {
    var padding: CGFloat = DesignTokens.surfaceInset
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background.secondary, in: .rect(cornerRadius: DesignTokens.surfaceRadius, style: .continuous))
    }
}

struct SectionHeader: View {
    let title: String
    var subtitle: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.title3.weight(.semibold))
            if let subtitle {
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Phrase display

/// Shows a word or phrase in the learner's preferred order of native script,
/// transliteration and English, with a pronunciation button.
struct PhraseView: View {
    let nativeScript: String
    let transliteration: String
    let english: String
    var size: Size = .regular
    var language: HeritageLanguage? = nil
    var onPlay: (() -> Void)?

    enum Size { case large, regular, compact }
    @Environment(\.dynamicTypeSize) private var typeSize

    @Environment(AppServices.self) private var services

    var body: some View {
        let current = language ?? services.preferences.language
        let prefs = services.preferences.displayPreferences(for: current)
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(lines(prefs).enumerated()), id: \.offset) { index, line in
                    Text(line.text)
                        .font(index == 0 ? primaryFont : secondaryFont)
                        .foregroundStyle(index == 0 ? .primary : .secondary)
                        .frame(maxWidth: .infinity, alignment: line.rtl ? .trailing : .leading)
                        .multilineTextAlignment(line.rtl ? .trailing : .leading)
                        .textSelection(.enabled)
                        .accessibilityLabel(line.accessibility)
                }
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            if let onPlay {
                Button(action: onPlay) {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(size == .large ? .title2 : .body)
                        .frame(minWidth: DesignTokens.controlMinimum, minHeight: DesignTokens.controlMinimum)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Play pronunciation")
                .accessibilityHint("Plays through the current audio output")
            }
        }
    }

    private struct Line {
        let text: String
        let accessibility: String
        var rtl = false
    }

    private func lines(_ prefs: UserPreferences) -> [Line] {
        let config = prefs.language.configuration
        let showOriginal = !nativeScript.isEmpty && (prefs.showNativeScript || transliteration.isEmpty || config.isLatinScript)
        let native = showOriginal
            ? Line(text: nativeScript, accessibility: config.isLatinScript ? nativeScript : "\(nativeScript), in \(config.scriptName)", rtl: config.isRightToLeft)
            : nil
        let redundant = showOriginal && (config.isLatinScript || nativeScript == transliteration)
        let translit = transliteration.isEmpty || redundant ? nil : Line(text: transliteration, accessibility: transliteration)
        let eng = english.isEmpty ? nil : Line(text: english, accessibility: "Meaning: \(english)")
        let ordered: [Line?] = switch prefs.scriptDisplay {
        case .transliterationFirst: [translit, native, eng]
        case .nativeScriptFirst: [native, translit, eng]
        case .englishFirst: [eng, translit, native]
        }
        return ordered.compactMap { $0 }
    }

    private var primaryFont: Font {
        switch size {
        case .large: .largeTitle.weight(.semibold)
        case .regular: .title3.weight(.semibold)
        case .compact: .headline
        }
    }

    private var secondaryFont: Font {
        switch size {
        case .large: .title3
        case .regular: .body
        case .compact: .subheadline
        }
    }
}

// MARK: - Badges

struct StatusBadge: View {
    let status: LearningStatus
    var body: some View {
        Text(status.label)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.15), in: .capsule)
            .foregroundStyle(.primary)
    }
    private var color: Color {
        switch status {
        case .new: .blue
        case .learning: .orange
        case .reviewing: .teal
        case .mastered: .green
        }
    }
}

struct EstimateLabel: View {
    var body: some View {
        Label("Estimate", systemImage: "chart.line.uptrend.xyaxis")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .accessibilityLabel("Estimated from your practice, not a test result")
    }
}

// MARK: - Waveform

/// Live input level bars. Driven only by real microphone levels, so it is flat
/// whenever Languify is not actually capturing audio.
struct WaveformView: View {
    let levels: [Float]
    var isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let count = levels.count
            let spacing: CGFloat = 3
            let barWidth = max(2, (geo.size.width - spacing * CGFloat(count - 1)) / CGFloat(count))
            HStack(alignment: .center, spacing: spacing) {
                ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
                    Capsule()
                        .fill(isActive ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
                        .frame(width: barWidth, height: max(4, CGFloat(level) * geo.size.height))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: levels)
        }
        .accessibilityElement()
        .accessibilityLabel(isActive ? "Microphone level" : "Not listening")
    }
}

// MARK: - Helpers

extension View {
    /// Prominent full-width action using Liquid Glass.
    func primaryAction() -> some View {
        self
            .font(.headline)
            .buttonSizing(.flexible)
            .buttonStyle(.glassProminent)
            .controlSize(.large)
    }

    func secondaryAction() -> some View {
        self
            .font(.headline)
            .buttonSizing(.flexible)
            .buttonStyle(.glass)
            .controlSize(.large)
    }
}

extension Date {
    var relativeDescription: String {
        formatted(.relative(presentation: .named))
    }
}
