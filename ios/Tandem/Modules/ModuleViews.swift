import SwiftUI
import TandemCore
import UniformTypeIdentifiers

// MARK: - Settings — full page in the app design language

struct SettingsView: View {
    @Environment(MoneyStore.self) private var money
    @Environment(PlanStore.self) private var plan
    @Environment(ToastBus.self) private var toast
    @Environment(SyncEngine.self) private var sync
    @Environment(TDCalSync.self) private var calSync
    @AppStorage("td_theme") private var theme = "system"
    @AppStorage("td_money_lock") private var moneyLock = false
    @State private var packURL: URL? = nil
    @State private var showImporter = false
    @State private var packDB: TandemDatabase? = try? TandemDatabase()
    @State private var payeeTick = 0   // bump to re-read learnedPayees after a Forget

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

                        Button { calSync.requestAccessAndScan() } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "calendar.badge.clock").font(.system(size: 16))
                                    .foregroundStyle(TDC.violet).frame(width: 26)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Calendar events").font(.system(size: 15, weight: .medium)).foregroundStyle(TDC.text)
                                    Text(calSync.authorized
                                         ? (calSync.lastScanAt.map { "\(calSync.eventCount) events · scanned \($0.formatted(date: .omitted, time: .shortened))" } ?? "Access granted — tap to scan")
                                         : "Pull iOS calendars onto the timeline (one-way)")
                                        .font(.system(size: 12)).foregroundStyle(TDC.text3).lineLimit(2)
                                }
                                Spacer()
                                Text(calSync.authorized ? (calSync.scanning ? "…" : "Scan") : "Allow")
                                    .font(.system(size: 13, weight: .bold)).foregroundStyle(TDC.violet)
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(calSync.scanning)
                        .onReceive(NotificationCenter.default.publisher(for: TDCalSync.didScan)) { _ in
                            plan.reloadExternal()
                        }
                        if let e = calSync.lastError {
                            Text(e).font(.system(size: 11)).foregroundStyle(TDC.negative).lineLimit(2)
                        }
                    }

                    // What the app learned from your manual categorizing — review
                    // + forget wrong associations here (last choice wins on write).
                    settingsCard(title: "Payee memory") {
                        let learned = { _ = payeeTick; return money.learnedPayees() }()
                        if learned.isEmpty {
                            Text("Categorize a transaction once — next time the same payee prefills its category.")
                                .font(.system(size: 13)).foregroundStyle(TDC.text3)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            ForEach(learned.prefix(12), id: \.id) { l in
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(l.payee).font(.system(size: 14, weight: .medium)).foregroundStyle(TDC.text)
                                        Text(money.category(l.categoryID)?.name ?? l.categoryID)
                                            .font(.system(size: 12)).foregroundStyle(TDC.money)
                                    }
                                    Spacer()
                                    Text("×\(l.count)").font(.system(size: 11)).foregroundStyle(TDC.text3)
                                    Button { money.forgetPayee(id: l.id); payeeTick += 1 } label: {
                                        Text("Forget").font(.system(size: 12, weight: .semibold)).foregroundStyle(TDC.negative)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            if learned.count > 12 {
                                Text("…and \(learned.count - 12) more").font(.system(size: 11)).foregroundStyle(TDC.text3)
                            }
                        }
                    }

                    settingsCard(title: "Data") {
                        Button {
                            money.refreshDemo()
                            plan.refreshDemo()
                            toast.show("Demo data reloaded")
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "arrow.clockwise").font(.system(size: 16)).foregroundStyle(TDC.info).frame(width: 26)
                                Text("Reload demo data").font(.system(size: 15, weight: .medium)).foregroundStyle(TDC.text)
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                        if let packURL {
                            ShareLink(item: packURL) {
                                HStack(spacing: 12) {
                                    Image(systemName: "square.and.arrow.up").font(.system(size: 16)).foregroundStyle(TDC.brand1).frame(width: 26)
                                    Text("Export pack").font(.system(size: 15, weight: .medium)).foregroundStyle(TDC.text)
                                    Spacer()
                                }
                            }
                            .buttonStyle(.plain)
                        }
                        Button { showImporter = true } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "square.and.arrow.down").font(.system(size: 16)).foregroundStyle(TDC.brand1).frame(width: 26)
                                Text("Import pack").font(.system(size: 15, weight: .medium)).foregroundStyle(TDC.text)
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
                            guard let db = packDB, case .success(let url) = result else { return }
                            let ok = url.startAccessingSecurityScopedResource()
                            defer { if ok { url.stopAccessingSecurityScopedResource() } }
                            if let data = try? Data(contentsOf: url),
                               let n = try? DataPack.importJSON(db: db, data: data) {
                                toast.show("Imported \(n) rows — syncing…")
                                sync.cycle()
                            } else {
                                toast.show("Import failed — not a Tandem pack")
                            }
                        }
                    }
                    .onAppear {
                        if let db = packDB { packURL = try? DataPack.writeExportFile(db: db) }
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
