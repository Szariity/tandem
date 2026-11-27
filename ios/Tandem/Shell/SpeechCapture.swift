import SwiftUI
import Speech
import AVFoundation
import TandemCore

/// Long-press "+" → voice mode: listens on-device, transcribes live, then drops
/// the transcript into the normal capture flow (parser → preview → save).
struct VoiceCaptureView: View {
    let context: TDModule
    var onFullForm: (TDCaptureParse) -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var rec = SpeechRecognizer()
    @State private var finished = false

    var body: some View {
        if finished {
            CaptureSheet(context: context, initialText: rec.transcript, onFullForm: onFullForm)
        } else {
            VStack(spacing: 20) {
                ZStack {
                    Circle()
                        .fill(TDC.brand1.opacity(0.16))
                        .frame(width: 118, height: 118)
                        .scaleEffect(rec.listening ? 1.18 : 1.0)
                        .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true),
                                   value: rec.listening)
                    Circle()
                        .fill(LinearGradient(colors: [TDC.brand1, TDC.brand2],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 76, height: 76)
                        .shadow(color: TDC.brand2.opacity(0.45), radius: 12, y: 4)
                    Image(systemName: "mic.fill").font(.system(size: 30)).foregroundStyle(.white)
                }
                .padding(.top, 8)

                Text(rec.denied
                     ? "Microphone or speech access is off — enable it in Settings"
                     : (rec.transcript.isEmpty ? "Listening…" : rec.transcript))
                    .font(.system(size: rec.transcript.isEmpty ? 14 : 17, weight: .medium))
                    .foregroundStyle(rec.denied ? TDC.negative : (rec.transcript.isEmpty ? TDC.text3 : TDC.text))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 28)

                HStack(spacing: 10) {
                    Button { dismiss() } label: {
                        Text("Cancel").font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(TDC.text2)
                            .padding(.horizontal, 18).padding(.vertical, 13)
                            .tdGlass(radius: 14, interactive: true)
                    }
                    .buttonStyle(.tdPressable)

                    Button {
                        rec.stop()
                        finished = true
                    } label: {
                        Text("Done").font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity).padding(.vertical, 13)
                            .background(LinearGradient(colors: [TDC.brand1, TDC.brand2],
                                                       startPoint: .leading, endPoint: .trailing),
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .shadow(color: TDC.brand2.opacity(0.4), radius: 10, y: 4)
                            .opacity(rec.transcript.isEmpty ? 0.45 : 1)
                    }
                    .buttonStyle(.tdPressable)
                    .disabled(rec.transcript.isEmpty)
                }
                .padding(.horizontal, 24)
            }
            .padding(.bottom, 24)
            .presentationDetents([.height(340)])
            .presentationDragIndicator(.visible)
            .onAppear { Task { await rec.start() } }
            .onChange(of: rec.listening) { _, l in
                if !l && !rec.transcript.isEmpty { finished = true }
            }
            .onDisappear { rec.stop() }
        }
    }
}

/// On-device speech-to-text. en-ZA first, device-only when supported — nothing
/// leaves the phone.
final class SpeechRecognizer: ObservableObject {
    @Published var transcript = ""
    @Published var listening = false
    @Published var denied = false

    private var recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-ZA")) ?? SFSpeechRecognizer()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private let engine = AVAudioEngine()

    func start() async {
        let speechOK = await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { s in
                c.resume(returning: s == .authorized)
            }
        }
        guard speechOK else { await MainActor.run { self.denied = true }; return }
        guard await AVAudioApplication.requestRecordPermission() else {
            await MainActor.run { self.denied = true }; return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            await MainActor.run { self.denied = true }; return
        }

        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        if recognizer?.supportsOnDeviceRecognition == true {
            req.requiresOnDeviceRecognition = true
        }
        request = req
        task = recognizer?.recognitionTask(with: req) { [weak self] result, error in
            guard let self else { return }
            if let result {
                let t = result.bestTranscription.formattedString
                Task { @MainActor in self.transcript = t }
            }
            if error != nil || result?.isFinal == true {
                Task { @MainActor in self.stop() }
            }
        }
        let input = engine.inputNode
        input.installTap(onBus: 0, bufferSize: 1024,
                         format: input.outputFormat(forBus: 0)) { [weak self] buf, _ in
            self?.request?.append(buf)
        }
        engine.prepare()
        do {
            try engine.start()
            await MainActor.run { self.listening = true }
        } catch {
            await MainActor.run { self.denied = true }
        }
    }

    func stop() {
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        Task { @MainActor in self.listening = false }
    }
}
