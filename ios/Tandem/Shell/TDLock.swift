import SwiftUI
import LocalAuthentication

/// Money lock — blurs Money behind a Face ID / passcode gate (money-lock mockup).
/// Scope: Money only; Home/Plan/Train stay open. State is per app launch.
struct TDLockGate<Content: View>: View {
    @AppStorage("td_money_lock") private var locked = false
    @State private var unlocked = false
    @State private var failed = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            content()
                .blur(radius: locked && !unlocked ? 18 : 0)
                .allowsHitTesting(!locked || unlocked)
            if locked && !unlocked {
                VStack(spacing: 14) {
                    Image(systemName: "lock.fill").font(.system(size: 30)).foregroundStyle(TDC.money)
                    Text("Money is locked").font(.system(size: 19, weight: .bold)).foregroundStyle(TDC.text)
                    Button { unlock() } label: {
                        Label(failed ? "Try again" : "Unlock with Face ID", systemImage: "faceid")
                            .font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                            .padding(.horizontal, 24).padding(.vertical, 13)
                            .background(TDC.money, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    Text("Home, Plan and Train stay unlocked")
                        .font(.system(size: 12)).foregroundStyle(TDC.text3)
                }
                .padding(30)
                .background(.regularMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 24))
                .overlay(RoundedRectangle(cornerRadius: 24).stroke(TDC.hairline, lineWidth: 1))
                .padding(40)
            }
        }
        .onAppear { if locked { unlock() } }
    }

    private func unlock() {
        let ctx = LAContext()
        var err: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else {
            // no biometrics/passcode on this device → don't trap the user
            unlocked = true
            return
        }
        ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Unlock Tandem Money") { ok, _ in
            DispatchQueue.main.async { unlocked = ok; failed = !ok }
        }
    }
}
