//
//  ContentView.swift
//  Gasboard
//
//  Voice assistant powered by PersonaPlex-7B with STT and TTS.
//

import SwiftUI

struct ContentView: View {
    @State private var stt = SpeechRecognitionManager()
    @State private var tts = SpeechSynthesisManager()
    @State private var personaPlex = PersonaPlexService()
    @State private var messages: [ChatMessage] = []
    @State private var isProcessing = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                messageList

                Divider()

                controlBar
            }
            .navigationTitle("PersonaPlex-7B")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                await stt.requestAuthorization()
            }
        }
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if messages.isEmpty {
                        emptyState
                    }
                    ForEach(messages) { message in
                        MessageBubble(message: message)
                            .id(message.id)
                    }
                    if isProcessing {
                        TypingIndicator()
                    }
                    if let error = errorMessage {
                        ErrorBanner(message: error) {
                            errorMessage = nil
                        }
                    }
                    if stt.isRecording && !stt.transcript.isEmpty {
                        LiveTranscript(text: stt.transcript)
                    }
                }
                .padding()
            }
            .onChange(of: messages.count) {
                if let last = messages.last {
                    withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
            .onChange(of: isProcessing) {
                if isProcessing, let last = messages.last {
                    withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "waveform.and.mic")
                .font(.system(size: 64))
                .foregroundStyle(.secondary)
            Text("Tap the mic to start talking to PersonaPlex-7B")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 80)
    }

    private var controlBar: some View {
        HStack(spacing: 24) {
            if tts.isSpeaking {
                Button(action: { tts.stop() }) {
                    Label("Stop", systemImage: "speaker.slash.fill")
                }
                .buttonStyle(.bordered)
            }

            Spacer()

            micButton

            Spacer()

            Button(action: clearConversation) {
                Label("Clear", systemImage: "trash")
            }
            .buttonStyle(.bordered)
            .disabled(messages.isEmpty && !stt.isRecording)
        }
        .padding()
    }

    private var micButton: some View {
        Button(action: toggleRecording) {
            ZStack {
                Circle()
                    .fill(micButtonColor)
                    .frame(width: 72, height: 72)
                    .shadow(radius: stt.isRecording ? 8 : 2)
                Image(systemName: stt.isRecording ? "stop.fill" : "mic.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(.white)
            }
        }
        .disabled(!stt.canRecord || isProcessing)
        .scaleEffect(stt.isRecording ? 1.1 : 1.0)
        .animation(.spring(duration: 0.3), value: stt.isRecording)
    }

    private var micButtonColor: Color {
        if !stt.canRecord { return .gray }
        if stt.isRecording { return .red }
        return .accentColor
    }

    private func toggleRecording() {
        if stt.isRecording {
            let capturedTranscript = stt.transcript
            stt.stopRecording()
            guard !capturedTranscript.trimmingCharacters(in: .whitespaces).isEmpty else { return }
            Task {
                await sendMessage(capturedTranscript)
            }
        } else {
            errorMessage = nil
            do {
                try stt.startRecording()
            } catch {
                errorMessage = "Could not start recording: \(error.localizedDescription)"
            }
        }
    }

    private func sendMessage(_ text: String) async {
        let userMessage = ChatMessage(role: "user", content: text)
        messages.append(userMessage)
        isProcessing = true
        errorMessage = nil

        do {
            let response = try await personaPlex.chat(history: messages.dropLast(), userMessage: text)
            let assistantMessage = ChatMessage(role: "assistant", content: response)
            messages.append(assistantMessage)
            tts.speak(response)
        } catch {
            errorMessage = error.localizedDescription
        }

        isProcessing = false
    }

    private func clearConversation() {
        stt.stopRecording()
        tts.stop()
        messages.removeAll()
        errorMessage = nil
    }
}

// MARK: - Supporting Views

private struct MessageBubble: View {
    let message: ChatMessage

    var isUser: Bool { message.role == "user" }

    var body: some View {
        HStack {
            if isUser { Spacer(minLength: 48) }
            Text(message.content)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(isUser ? Color.accentColor : Color(.secondarySystemBackground))
                .foregroundStyle(isUser ? .white : .primary)
                .clipShape(RoundedRectangle(cornerRadius: 18))
            if !isUser { Spacer(minLength: 48) }
        }
    }
}

private struct TypingIndicator: View {
    @State private var dotPhase = 0

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(Color.secondary)
                    .frame(width: 8, height: 8)
                    .opacity(dotPhase == index ? 1.0 : 0.3)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .onAppear {
            Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { _ in
                dotPhase = (dotPhase + 1) % 3
            }
        }
    }
}

private struct LiveTranscript: View {
    let text: String

    var body: some View {
        HStack {
            Spacer(minLength: 48)
            Text(text)
                .italic()
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.accentColor.opacity(0.15))
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(Color.accentColor.opacity(0.4), lineWidth: 1)
                )
        }
    }
}

private struct ErrorBanner: View {
    let message: String
    let dismiss: () -> Void

    var body: some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.primary)
            Spacer()
            Button(action: dismiss) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(Color.red.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

#Preview {
    ContentView()
}
