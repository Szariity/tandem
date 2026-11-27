import SwiftUI
import TandemCore

// MARK: - Settings — full page in the app design language

struct SettingsView: View {
    @Environment(MoneyStore.self) private var money
    @Environment(PlanStore.self) private var plan
    @Environment(ToastBus.self) private var toast
    @Environment(SyncEngine.self) private var sync
    @AppStorage("td_theme") private var theme = "system"
    @AppStorage("td_money_lock") private var moneyLock = false

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Settings").font(.system(size: 28, weight: .bold)).foregroundStyle(TDC.text)
                        .padding(.top, 26)

                    settingsCard(title: "Appearance") {
                        settingsRow("Theme") {
                            TDSeg(options: ["system", "light", "dark"], label: { $0.capitalized },
                                  selection: $theme, activeColor: TDC.brand1)
                                .frame(maxWidth: 260)
                        }
                    }

                    settingsCard(title: "Privacy") {
                        Toggle(isOn: $moneyLock) {
                            HStack(spacing: 12) {
                                Image(systemName: "faceid").font(.system(size: 18)).foregroundStyle(TDC.money).frame(width: 26)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Lock Money with Face ID").font(.system(size: 15, weight: .medium)).foregroundStyle(TDC.text)
                                    Text("Money stays hidden until unlocked").font(.system(size: 12)).foregroundStyle(TDC.text3)
                                }
                            }
                        }
                        .tint(TDC.money)
                    }

                    settingsCard(title: "Sync") {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Server URL").font(.system(size: 12, weight: .semibold)).foregroundStyle(TDC.text3)
                            TextField("https://…", text: Bindable(sync).serverURL)
                                .font(.system(size: 14, design: .monospaced)).foregroundStyle(TDC.text)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                                .keyboardType(.URL)
                        }
                        HStack(spacing: 12) {
                            if sync.apiKey.isEmpty {
                                Button { sync.linking ? sync.cancelLink() : sync.linkDevice() } label: {
                                    Label(sync.linking ? "Cancel" : "Link this device",
                                          systemImage: sync.linking ? "xmark.circle" : "link.badge.plus")
                                        .font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                                        .padding(.horizontal, 14).padding(.vertical, 9)
                                        .background(sync.linking ? TDC.text3 : TDC.brand1, in: Capsule())
                                }
                                .buttonStyle(.plain).disabled(sync.serverURL.isEmpty)
                            } else {
                                Button { sync.cycle() } label: {
                                    Label(sync.syncing ? "Syncing…" : "Sync now", systemImage: "arrow.triangle.2.circlepath")
                                        .font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                                        .padding(.horizontal, 14).padding(.vertical, 9)
                                        .background(sync.enabled ? TDC.brand1 : TDC.text3, in: Capsule())
                                }
                                .buttonStyle(.plain).disabled(!sync.enabled || sync.syncing)
                                Button { sync.unlink() } label: {
                                    Text("Unlink").font(.system(size: 12, weight: .semibold)).foregroundStyle(TDC.text3)
                                }
                                .buttonStyle(.plain)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                if let e = sync.lastError {
                                    Text(e).font(.system(size: 11)).foregroundStyle(TDC.negative).lineLimit(2)
                                } else if sync.linking {
                                    Text("Waiting for approval…").font(.system(size: 11)).foregroundStyle(TDC.warning)
                                } else if let at = sync.lastSyncAt {
                                    Text("Synced \(at, style: .time)").font(.system(size: 11)).foregroundStyle(TDC.positive)
                                } else {
                                    Text(sync.enabled ? "Not synced yet" : "Not linked")
                                        .font(.system(size: 11)).foregroundStyle(TDC.text3)
                                }
                                if sync.pending > 0 {
                                    Text("\(sync.pending) change\(sync.pending == 1 ? "" : "s") waiting")
                                        .font(.system(size: 11)).foregroundStyle(TDC.warning)
                                }
                            }
                        }
                        Text("This device: \(sync.deviceID.prefix(8))… · log at \(sync.lastSeq)")
                            .font(.system(size: 10)).foregroundStyle(TDC.text3)
                    }

                    settingsCard(title: "Data") {
                        Button {
                            money.resetDemo()
                            plan.resetDemo()
                            toast.show("Demo data reloaded")
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "arrow.clockwise").font(.system(size: 16)).foregroundStyle(TDC.info).frame(width: 26)
                                Text("Reload demo data").font(.system(size: 15, weight: .medium)).foregroundStyle(TDC.text)
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                        HStack(spacing: 12) {
                            Image(systemName: "square.and.arrow.up").font(.system(size: 16)).foregroundStyle(TDC.text3).frame(width: 26)
                            Text("Export / import pack").font(.system(size: 15)).foregroundStyle(TDC.text3)
                            Spacer()
                            Text("soon").font(.system(size: 11, weight: .bold)).foregroundStyle(TDC.text3)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(TDC.surface2, in: Capsule())
                        }
                    }

                    settingsCard(title: "About") {
                        infoRow("Version", Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")
                        infoRow("Build", Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—")
                        infoRow("Core", TandemCore.version)
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 110)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func settingsCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title.uppercased()).font(.system(size: 11, weight: .bold)).foregroundStyle(TDC.text3)
                .tracking(1.2)
            VStack(spacing: 16) { content() }
                .padding(18)
                .tdGlass(radius: 20)
        }
    }

    private func settingsRow<Content: View>(_ title: String, @ViewBuilder trailing: () -> Content) -> some View {
        HStack {
            Text(title).font(.system(size: 15, weight: .medium)).foregroundStyle(TDC.text)
            Spacer()
            trailing()
        }
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.system(size: 15)).foregroundStyle(TDC.text2)
            Spacer()
            Text(value).font(.system(size: 15, weight: .medium)).foregroundStyle(TDC.text)
        }
    }
}
