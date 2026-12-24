import AVFoundation
import Foundation
import UIKit

/// Audio session events the listening session reacts to.
nonisolated enum AudioSessionEvent: Sendable {
    case interruptionBegan
    case interruptionEnded(shouldResume: Bool)
    case mediaServicesReset
}

/// Configures `AVAudioSession` for Live Rewind and reports interruptions and
/// route changes.
///
/// Request A2DP for playback and the built-in microphone for capture. The
/// actual route is controlled by iOS and must be checked on each device.
@Observable
final class AudioSessionController {
    private(set) var headphonesConnected = false
    private var bluetoothUID: String?
    private var confirmedBluetoothUID: String?
    var needsBluetoothConfirmation: Bool { bluetoothUID != nil && !headphonesConnected }

    /// A2DP alone is insufficient evidence that a route is private. The
    /// confirmation is never persisted and expires on disconnect or stop.
    func confirmHeadphones() {
        let displayed = bluetoothUID
        refreshRoute()
        guard displayed == bluetoothUID else { return }
        confirmedBluetoothUID = bluetoothUID
        refreshRoute()
    }

    func forgetHeadphones() {
        confirmedBluetoothUID = nil
        refreshRoute()
    }

    weak var practiceRecorder: UtteranceRecorder?
    #if DEBUG
    weak var conversation: ConversationAudio?

    func configureForConversation(_ owner: ConversationAudio) throws {
        guard conversation == nil, practiceRecorder == nil else { throw ConversationAudio.Failure.busy }
        conversation = owner
        forgetHeadphones()
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.allowBluetoothHFP])
        try session.setPreferredIOBufferDuration(0.02)
        try session.setActive(true)
        try session.setPreferredInput(nil)
        refreshRoute()
    }
    #endif

    var conversationActive: Bool {
        #if DEBUG
        conversation != nil
        #else
        false
        #endif
    }
    var onUnsafeOutput: (() -> Void)?

    private(set) var outputName = "iPhone"
    private(set) var inputName = "iPhone Microphone"

    private var observers: [NSObjectProtocol] = []
    var onCaptureEvent: ((AudioSessionEvent) -> Void)?

    init() {
        observe()
        refreshRoute()
    }

    func configureForListening() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.allowBluetoothA2DP, .defaultToSpeaker])
        try session.setPreferredSampleRate(16_000)
        try session.setPreferredIOBufferDuration(0.1)
        try session.setActive(true)
        if let builtIn = session.availableInputs?.first(where: { $0.portType == .builtInMic }) {
            try? session.setPreferredInput(builtIn)
        }
        refreshRoute()
    }

    /// Short-utterance capture for pronunciation and tutor practice. Uses the
    /// same routing so feedback plays in AirPods when they are connected.
    func configureForPractice() throws {
        try configureForListening()
    }

    func configureForPlaybackOnly() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try session.setActive(true)
        refreshRoute()
    }

    func deactivate() {
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            Log.audio.error("Session deactivate failed")
        }
        refreshRoute()
    }

    func refreshRoute() {
        let route = AVAudioSession.sharedInstance().currentRoute
        let output = route.outputs.count == 1 ? route.outputs.first : nil
        if let output, Self.bluetoothPorts.contains(output.portType) {
            bluetoothUID = output.uid
        } else {
            bluetoothUID = nil
        }
        if confirmedBluetoothUID != bluetoothUID { confirmedBluetoothUID = nil }
        headphonesConnected = output?.portType == .headphones || confirmedBluetoothUID != nil
        outputName = route.outputs.first?.portName ?? "iPhone"
        inputName = route.inputs.first?.portName ?? "No microphone"
    }

    nonisolated static let bluetoothPorts: Set<AVAudioSession.Port> = [.bluetoothA2DP, .bluetoothHFP, .bluetoothLE]

    private func observe() {
        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()
        #if DEBUG
        observers.append(center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.conversation?.interrupt() }
        })
        #endif
        observers.append(center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.practiceRecorder?.cancel() }
        })
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: session, queue: .main) { [weak self] note in
            let typeValue = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionsValue = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            MainActor.assumeIsolated {
                guard let self, let typeValue, let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
                switch type {
                case .began:
                    #if DEBUG
                    self.conversation?.interrupt()
                    #endif
                    self.onUnsafeOutput?()
                    self.practiceRecorder?.cancel()
                    self.onCaptureEvent?(.interruptionBegan)
                case .ended:
                    let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue ?? 0)
                    self.onCaptureEvent?(.interruptionEnded(shouldResume: options.contains(.shouldResume)))
                @unknown default:
                    break
                }
            }
        })
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: session, queue: .main) { [weak self] note in
            let reasonValue = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            let previous = note.userInfo?[AVAudioSessionRouteChangePreviousRouteKey] as? AVAudioSessionRouteDescription
            let previousOutputs = previous?.outputs.map(\.uid)
            MainActor.assumeIsolated {
                guard let self else { return }
                #if DEBUG
                self.conversation?.checkRoute(lost: reasonValue == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue)
                #endif
                let outputs = AVAudioSession.sharedInstance().currentRoute.outputs.map(\.uid)
                if reasonValue == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue || previousOutputs != outputs {
                    self.forgetHeadphones()
                    self.onUnsafeOutput?()
                } else {
                    self.refreshRoute()
                }
            }
        })
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: session, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                #if DEBUG
                self?.conversation?.interrupt()
                #endif
                self?.forgetHeadphones()
                self?.onUnsafeOutput?()
                self?.practiceRecorder?.cancel()
                self?.onCaptureEvent?(.mediaServicesReset)
            }
        })
    }
}
