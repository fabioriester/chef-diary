//
//  VoiceEditSheet.swift
//  Scroll and Cook
//
//  „Mikrofon-Modus" beim Rezept-Bearbeiten: Der Nutzer drückt aufs Mikro,
//  spricht eine Änderung ein („Mach das vegetarisch", „Schritt 3 ist nicht
//  200 sondern 180 Grad", „Verdopple die Mengen") und die KI passt das
//  Rezept entsprechend an.
//

import SwiftUI

struct VoiceEditSheet: View {
@EnvironmentObject private var language: LanguageManager
    @Environment(\.dismiss) private var dismiss
    @StateObject private var recorder = AudioRecorderService()

    let currentRecipe: ExtractedRecipeDTO
    let onUpdate: (ExtractedRecipeDTO) -> Void

    @State private var isApplying = false
    @State private var errorMessage: String?

    private let provider: RecipeExtractionProvider = OpenAIRecipeExtractionProvider()

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer(minLength: 0)

                ZStack {
                    Circle()
                        .stroke(Color.pink.opacity(0.18), lineWidth: 4)
                        .frame(width: 220, height: 220)

                    Circle()
                        .fill(Color.pink.opacity(0.20 + Double(recorder.level) * 0.5))
                        .frame(width: 130 + CGFloat(recorder.level) * 80,
                               height: 130 + CGFloat(recorder.level) * 80)
                        .animation(.easeOut(duration: 0.12), value: recorder.level)

                    Image(systemName: recorder.isRecording ? "waveform" : "mic.fill")
                        .font(.system(size: 48))
                        .foregroundStyle(.white)
                        .padding(40)
                        .background(Circle().fill(.pink))
                        .shadow(color: .pink.opacity(0.3), radius: 18, y: 4)
                }

                Text(timerText)
                    .font(.system(size: 36, weight: .light, design: .monospaced))

                instructionText
                    .padding(.horizontal)

                if isApplying {
                    ProgressView(language.localized("voice.edit.aiProcessing"))
                        .padding(.top)
                }

                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }

                Spacer(minLength: 0)

                actionButton
                    .padding(.bottom, 32)
            }
            .padding()
            .navigationTitle(language.localized("voice.edit.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.localized("voice.edit.close")) {
                        recorder.cancel()
                        dismiss()
                    }
                }
            }
            .onAppear {
                if case .idle = recorder.state {
                    recorder.start()
                }
            }
            .onChange(of: stateID) { _, newID in
                if newID == "finished" {
                    if case .finished(let data, let ext, _) = recorder.state {
                        Task { await applyEdit(data: data, ext: ext) }
                    }
                }
            }
        }
    }

    private var stateID: String {
        switch recorder.state {
        case .idle: return "idle"
        case .requestingPermission: return "perm"
        case .recording: return "recording"
        case .finished: return "finished"
        case .failed: return "failed"
        }
    }

    private var timerText: String {
        let total = Int(recorder.elapsed)
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    @ViewBuilder
    private var instructionText: some View {
        switch recorder.state {
        case .recording:
            Text(language.localized("voice.edit.hint"))
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        case .requestingPermission:
            Text(language.localized("voice.edit.micPermission"))
                .foregroundStyle(.secondary)
        case .idle:
            Text(language.localized("voice.edit.tapMic"))
                .foregroundStyle(.secondary)
        case .finished:
            Text(language.localized("voice.edit.processing"))
                .foregroundStyle(.secondary)
        case .failed(let msg):
            Text(msg)
                .font(.callout)
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)
        }
    }

    @ViewBuilder
    private var actionButton: some View {
        switch recorder.state {
        case .recording:
            Button { recorder.stop() } label: {
                Label(language.localized("voice.edit.stopRecording"), systemImage: "stop.fill")
                    .font(.headline)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .tint(.pink)
        case .failed:
            Button { recorder.start() } label: {
                Label(language.localized("voice.retry"), systemImage: "arrow.clockwise")
                    .padding(.horizontal, 28)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
        default:
            EmptyView()
        }
    }

    private func applyEdit(data: Data, ext: String) async {
        isApplying = true
        errorMessage = nil
        defer { isApplying = false }
        do {
            let updated = try await provider.applyVoiceEdit(
                to: currentRecipe,
                audioData: data,
                audioFileExtension: ext
            )
            onUpdate(updated)
            dismiss()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}
