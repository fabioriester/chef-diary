//
//  AudioRecorderService.swift
//  Scroll and Cook
//
//  Kleine ObservableObject-Hülle um AVAudioRecorder. Liefert ein laufendes
//  Pegelmeter (für die Wellenform-Animation) und am Ende die rohen m4a-Daten,
//  die direkt an Whisper geschickt werden können.
//

import Foundation
import AVFoundation
import SwiftUI
import Combine

@MainActor
final class AudioRecorderService: NSObject, ObservableObject {
    enum State {
        case idle
        case requestingPermission
        case recording
        case finished(Data, fileExtension: String, duration: TimeInterval)
        case failed(String)
    }

    @Published private(set) var state: State = .idle
    /// Lautstärke 0…1 fürs UI-Meter.
    @Published private(set) var level: Float = 0
    /// Sekunden seit Start.
    @Published private(set) var elapsed: TimeInterval = 0

    private var recorder: AVAudioRecorder?
    private var meteringTimer: Timer?
    private var startDate: Date?
    private var outputURL: URL?

    var isRecording: Bool {
        if case .recording = state { return true }
        return false
    }

    // MARK: - Aufnahme starten

    func start() {
        state = .requestingPermission
        AVAudioApplication.requestRecordPermission { [weak self] granted in
            Task { @MainActor in
                guard let self else { return }
                guard granted else {
                    self.state = .failed(AppLocalization.string("error.audio.micDenied"))
                    return
                }
                self.beginRecording()
            }
        }
    }

    private func beginRecording() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)

            let url = URL(fileURLWithPath: NSTemporaryDirectory())
                .appendingPathComponent("\(UUID().uuidString).m4a")
            outputURL = url

            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 22050,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
            ]

            recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder?.delegate = self
            recorder?.isMeteringEnabled = true
            recorder?.record()
            startDate = Date()
            startMetering()
            state = .recording
        } catch {
            state = .failed(AppLocalization.format("error.audio.recordFailed %@", error.localizedDescription))
        }
    }

    // MARK: - Aufnahme beenden

    func stop() {
        recorder?.stop()
        stopMetering()
        let duration = startDate.map { Date().timeIntervalSince($0) } ?? 0
        guard let outputURL else {
            state = .failed(AppLocalization.string("error.audio.noFile"))
            return
        }
        do {
            let data = try Data(contentsOf: outputURL)
            try? FileManager.default.removeItem(at: outputURL)
            state = .finished(data, fileExtension: "m4a", duration: duration)
        } catch {
            state = .failed(AppLocalization.format("error.audio.readFailed %@", error.localizedDescription))
        }
    }

    func cancel() {
        recorder?.stop()
        recorder = nil
        stopMetering()
        if let outputURL {
            try? FileManager.default.removeItem(at: outputURL)
        }
        outputURL = nil
        state = .idle
        level = 0
        elapsed = 0
    }

    // MARK: - Metering

    private func startMetering() {
        meteringTimer?.invalidate()
        meteringTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let recorder = self.recorder else { return }
                recorder.updateMeters()
                let db = recorder.averagePower(forChannel: 0)
                // Normalisieren -60 dB … 0 dB auf 0…1
                let normalized: Float
                if db < -60 { normalized = 0 }
                else { normalized = pow(10, db / 20) }
                self.level = normalized
                if let start = self.startDate {
                    self.elapsed = Date().timeIntervalSince(start)
                }
            }
        }
    }

    private func stopMetering() {
        meteringTimer?.invalidate()
        meteringTimer = nil
    }
}

extension AudioRecorderService: @preconcurrency AVAudioRecorderDelegate {
    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        if !flag {
            state = .failed(AppLocalization.string("error.audio.interrupted"))
        }
    }
}
