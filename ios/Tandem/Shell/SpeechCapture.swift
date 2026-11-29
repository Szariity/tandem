import SwiftUI
import Speech
import AVFoundation
import TandemCore

/// Long-press "+" → voice mode: listens on-device, transcribes live, then drops
/// the transcript into the normal capture flow (parser → preview → save).
struct VoiceCaptureView: View {
    let context: TDModule
    /// Optional close path for overlay hosts (no presentation to dismiss).
    var onClose: (() -> Void)? = nil
    var onFullForm: (TDCaptureParse) -> Void

    @Environment(\.dismiss) private var dismiss

    private func close() { if let onClose { onClose() } else { dismiss() } }
    @StateObject private var rec = SpeechRecognizer()
    @State private var finished = false

    @State private var stageUp = false   // mic disc floats up on entry

    var body: some View {
        if finished {
            CaptureSheet(context: context, initialText: rec.transcript,
                         onClose: close, onFullForm: onFullForm)
        } else {
            VStack(spacing: 14) {
                micStage
                    .offset(y: stageUp ? 0 : 44)
                    .opacity(stageUp ? 1 : 0)
                waveRow
                    .opacity(stageUp ? 1 : 0)
                statusLine
                    .frame(minHeight: 58)
                HStack(spacing: 10) {
                    Button { close() } label: {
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
                        Text(rec.listening ? "Done" : "Continue").font(.system(size: 15, weight: .bold))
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
                .padding(.horizontal, 8)
            }
            .padding(.top, 24).padding(.bottom, 18).padding(.horizontal, 10)
            .onAppear {
                withAnimation(.spring(duration: 0.45).delay(0.06)) { stageUp = true }
                Task { await rec.start() }
            }
            .onChange(of: rec.listening) { _, l in
                if !l && !rec.transcript.isEmpty { finished = true }
            }
            .onDisappear { rec.stop() }
        }
    }

    /// Live level history as bars — Voice Memos style. Reacts to your actual
    /// voice, which is the biggest "yes, it's listening" cue there is.
    private var waveRow: some View {
        HStack(spacing: 4) {
            ForEach(Array(rec.levels.enumerated()), id: \.offset) { _, lv in
                Capsule()
                    .fill(LinearGradient(colors: [TDC.brand1.opacity(0.9), TDC.brand2],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: 4, height: max(5, 40 * lv))
            }
        }
        .frame(height: 44)
        .opacity(rec.denied || rec.micError ? 0.25 : 1)
    }

    /// Mic stage: spinning loader while the engine warms up, ripples once live.
    private var micStage: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .stroke(TDC.brand1.opacity(0.30), lineWidth: 2)
                    .frame(width: 96 + CGFloat(i) * 24, height: 96 + CGFloat(i) * 24)
                    .scaleEffect(rec.listening ? 1.05 : 0.88)
                    .opacity(rec.listening ? 1 : 0)
                    .animation(
                        rec.listening
                            ? .easeInOut(duration: 1.1).repeatForever(autoreverses: true).delay(Double(i) * 0.16)
                            : .easeOut(duration: 0.25),
                        value: rec.listening)
            }
            Circle()
                .fill(TDC.brand1.opacity(0.16))
                .frame(width: 112, height: 112)
            Circle()
                .fill(LinearGradient(colors: [TDC.brand1, TDC.brand2],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 74, height: 74)
                .shadow(color: TDC.brand2.opacity(0.45), radius: 12, y: 4)
            Group {
                if rec.denied || rec.micError {
                    Image(systemName: "mic.slash.fill").font(.system(size: 29))
                } else if !rec.listening {
                    ProgressView().scaleEffect(1.25)
                } else {
                    Image(systemName: "mic.fill").font(.system(size: 29))
                }
            }
            .foregroundStyle(.white)
        }
        .frame(height: 148)
    }

    private var statusLine: some View {
        Group {
            if rec.denied {
                Text("Microphone or speech access is off — enable it in Settings, then try again")
                    .font(.system(size: 14, weight: .medium)).foregroundStyle(TDC.negative)
            } else if rec.micError {
                Text("Couldn't start the microphone — close and try again")
                    .font(.system(size: 14, weight: .medium)).foregroundStyle(TDC.negative)
            } else if !rec.listening && rec.transcript.isEmpty {
                Text("Warming up the mic…")
                    .font(.system(size: 14, weight: .medium)).foregroundStyle(TDC.text3)
            } else if rec.listening && rec.transcript.isEmpty {
                VStack(spacing: 5) {
                    HStack(spacing: 7) {
                        LiveDot()
                        Text("Listening").font(.system(size: 16, weight: .bold)).foregroundStyle(TDC.brand1)
                    }
                    Text("say something like “coffee R45 cash”")
                        .font(.system(size: 12)).foregroundStyle(TDC.text3)
                }
            } else {
                Text(rec.transcript)
                    .font(.system(size: 17, weight: .medium)).foregroundStyle(TDC.text)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 28)
    }
}

/// Little blinking "recording" dot next to the Listening label.
private struct LiveDot: View {
    @State private var on = false
    var body: some View {
        Circle().fill(TDC.brand1).frame(width: 8, height: 8)
            .scaleEffect(on ? 1.4 : 0.8).opacity(on ? 1 : 0.45)
            .animation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true), value: on)
            .onAppear { on = true }
    }
}

/// On-device speech-to-text. en-ZA first, device-only when supported — nothing
/// leaves the phone.
final class SpeechRecognizer: ObservableObject {
    @Published var transcript = ""
    @Published var listening = false
    @Published var denied = false      // permissions off
    @Published var micError = false    // engine/session failed to start
    /// Rolling RMS history (rightmost = latest) — drives the live waveform.
    @Published var levels: [CGFloat] = Array(repeating: 0.05, count: 30)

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
            await MainActor.run { self.micError = true }; return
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
            // RMS of this buffer → one waveform bar (downsample x4 for speed)
            let n = Int(buf.frameLength)
            guard n >= 4, let ch = buf.floatChannelData?[0] else { return }
            var sum: Float = 0
            let step = 4
            for i in stride(from: 0, to: n, by: step) { let v = ch[i]; sum += v * v }
            let lv = min(1, CGFloat(sqrtf(sum / Float(n / step))) * 7)
            Task { @MainActor [weak self] in
                guard let self, self.listening else { return }
                self.levels.removeFirst()
                self.levels.append(lv)
            }
        }
        engine.prepare()
        do {
            try engine.start()
            await MainActor.run { self.listening = true }
        } catch {
            await MainActor.run { self.micError = true }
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
        Task { @MainActor in
            self.listening = false
            self.levels = Array(repeating: 0.05, count: 30)
        }
    }
}
