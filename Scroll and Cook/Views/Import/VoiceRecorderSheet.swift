//
//  VoiceRecorderSheet.swift
//  Scroll and Cook
//
//  Rezept per Sprache aufnehmen: Start → Stoppen → Absenden.
//  Die Aufnahme startet NICHT automatisch – der Nutzer steuert alles selbst.
//

import SwiftUI

struct VoiceRecorderSheet: View {
@EnvironmentObject private var language: LanguageManager
    @Environment(\.dismiss) private var dismiss
    @StateObject private var recorder = AudioRecorderService()
    let onFinish: (Data, String) -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 28) {
                Spacer(minLength: 0)

                ZStack {
                    Circle()
                        .stroke(Color.red.opacity(0.15), lineWidth: 4)
                        .frame(width: 220, height: 220)

                    Circle()
                        .fill(Color.red.opacity(recorder.isRecording ? 0.20 + Double(recorder.level) * 0.5 : 0.12))
                        .frame(
                            width: recorder.isRecording ? 130 + CGFloat(recorder.level) * 80 : 130,
                            height: recorder.isRecording ? 130 + CGFloat(recorder.level) * 80 : 130
                        )
                        .animation(.easeOut(duration: 0.12), value: recorder.level)

                    Image(systemName: heroSymbol)
                        .font(.system(size: 48))
                        .foregroundStyle(.white)
                        .padding(40)
                        .background(Circle().fill(heroTint))
                        .shadow(color: heroTint.opacity(0.3), radius: 18, y: 4)
                }

                Text(timerText)
                    .font(.system(size: 44, weight: .light, design: .monospaced))
                    .foregroundStyle(.primary)

                statusText

                Spacer(minLength: 0)

                actionButtons
                    .padding(.bottom, 32)
            }
            .padding()
            .navigationTitle(language.localized("voice.recordRecipe.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.localized("common.cancel")) {
                        recorder.cancel()
                        dismiss()
                    }
                }
            }
        }
    }

    private var heroSymbol: String {
        switch recorder.state {
        case .finished: return "checkmark"
        case .recording: return "waveform"
        default: return "mic.fill"
        }
    }

    private var heroTint: Color {
        switch recorder.state {
        case .finished: return .green
        case .recording: return .red
        default: return .pink
        }
    }

    private var timerText: String {
        let total = Int(recorder.elapsed)
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    @ViewBuilder
    private var statusText: some View {
        switch recorder.state {
        case .idle:
            Text(language.localized("voice.recordRecipe.hint"))
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        case .requestingPermission:
            ProgressView(language.localized("voice.micPrompt"))
        case .recording:
            Text(language.localized("voice.recording"))
                .font(.callout.weight(.medium))
                .foregroundStyle(.red)
        case .finished:
            Text(language.localized("voice.readyToSend"))
                .font(.callout)
                .foregroundStyle(.secondary)
        case .failed(let msg):
            Label(msg, systemImage: "exclamationmark.triangle")
                .font(.callout)
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        switch recorder.state {
        case .idle, .requestingPermission:
            Button {
                recorder.start()
            } label: {
                Label(language.localized("voice.start"), systemImage: "mic.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .tint(.pink)
            .disabled(isRequestingPermission)

        case .recording:
            Button {
                recorder.stop()
            } label: {
                Label(language.localized("voice.stop"), systemImage: "stop.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)

        case .finished:
            HStack(spacing: 12) {
                Button {
                    recorder.cancel()
                } label: {
                    Label(language.localized("voice.retry"), systemImage: "arrow.counterclockwise")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.bordered)

                Button {
                    if case .finished(let data, let ext, _) = recorder.state {
                        onFinish(data, ext)
                        dismiss()
                    }
                } label: {
                    Label(language.localized("voice.send"), systemImage: "paperplane.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
            }

        case .failed:
            Button {
                recorder.start()
            } label: {
                Label(language.localized("voice.retry"), systemImage: "arrow.clockwise")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private var isRequestingPermission: Bool {
        if case .requestingPermission = recorder.state { return true }
        return false
    }
}
