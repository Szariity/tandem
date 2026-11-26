import SwiftUI
import TandemCore

/// Root: compact → floating tab bar; regular → sidebar layout (D18).
struct RootView: View {
    @Environment(MoneyStore.self) private var money
    @Environment(PlanStore.self) private var plan
    @Environment(TrainStore.self) private var train
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var module: TDModule = .home
    @State private var form: FormRequest? = nil
    @State private var itemForm: ItemFormRequest? = nil
    @State private var showCapture = false
    @State private var showSettings = false
    @Environment(ToastBus.self) private var toast

    var body: some View {
        ZStack(alignment: .bottom) {
            if sizeClass == .regular {
                padLayout
            } else {
                phoneLayout
            }

            // toast overlay
            VStack {
                Spacer()
                ToastView()
                    .padding(.bottom, sizeClass == .compact ? 100 : 28)
            }
            .animation(.spring(duration: 0.3), value: toast.message != nil)
        }
        .sheet(item: $form) { req in
            TransactionFormView(request: req)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $itemForm) { req in
            ItemFormView(request: req) { plan.save($0) }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .confirmationDialog("Quick add", isPresented: $showCapture, titleVisibility: .visible) {
            Button("Task") { itemForm = ItemFormRequest(kind: .task) }
            Button("Event") { itemForm = ItemFormRequest(kind: .event) }
            Button("Expense") { form = FormRequest(type: .expense) }
            Button("Income") { form = FormRequest(type: .income) }
            Button("Transfer") { form = FormRequest(type: .transfer) }
            Button("Cancel", role: .cancel) {}
        }
        .onAppear {
            TDNotify.requestAuth()
            TDNotify.reschedule(plan: plan, train: train)
        }
    }

    // MARK: phone (compact) — floating capsule tab bar

    private var phoneLayout: some View {
        ZStack(alignment: .bottom) {
            moduleContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 0) {
                tabButton(.home)
                tabButton(.plan)
                captureButton
                tabButton(.money)
                tabButton(.train)
            }
            .padding(.horizontal, 8)
            .frame(height: 62)
            .background(.regularMaterial)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(TDC.hairline, lineWidth: 1))
            .shadow(color: .black.opacity(0.28), radius: 16, y: 6)
            .padding(.horizontal, 12)
            .padding(.bottom, 14)
        }
    }

    private func tabButton(_ m: TDModule) -> some View {
        Button { module = m } label: {
            VStack(spacing: 3) {
                Image(systemName: m.icon).font(.system(size: 18))
                Text(m.label).font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(module == m ? m.accent : TDC.text3)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    private var captureButton: some View {
        Button { showCapture = true } label: {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [TDC.brand1, TDC.brand2],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 54, height: 54)
                    .shadow(color: TDC.brand2.opacity(0.55), radius: 12, y: 4)
                Image(systemName: "plus").font(.system(size: 22, weight: .bold)).foregroundStyle(.white)
            }
            .offset(y: -14)
        }
        .buttonStyle(.plain)
    }

    // MARK: iPad (regular) — sidebar

    private var padLayout: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    TDBrandMark(size: 30)
                    Text("Tandem").font(.system(size: 19, weight: .bold)).foregroundStyle(TDC.text)
                }
                .padding(.horizontal, 8).padding(.bottom, 12)

                Button { showCapture = true } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus").font(.system(size: 15, weight: .bold))
                        Text("Capture").font(.system(size: 15, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(LinearGradient(colors: [TDC.brand1, TDC.brand2],
                                               startPoint: .leading, endPoint: .trailing))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .shadow(color: TDC.brand2.opacity(0.4), radius: 10, y: 4)
                }
                .buttonStyle(.plain)
                .padding(.bottom, 10)

                ForEach(TDModule.allCases) { m in
                    Button { module = m } label: {
                        HStack(spacing: 12) {
                            Image(systemName: m.icon)
                                .font(.system(size: 16))
                                .foregroundStyle(module == m ? m.accent : TDC.text2)
                                .frame(width: 22)
                            Text(m.label)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(module == m ? TDC.text : TDC.text2)
                            Spacer()
                        }
                        .padding(.horizontal, 12).padding(.vertical, 11)
                        .background(module == m ? m.accent.opacity(0.18) : .clear)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Button { showSettings = true } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "gearshape.fill").font(.system(size: 16)).foregroundStyle(TDC.text2).frame(width: 22)
                        Text("Settings").font(.system(size: 15, weight: .medium)).foregroundStyle(TDC.text2)
                        Spacer()
                    }
                    .padding(.horizontal, 12).padding(.vertical, 11)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.top, 52).padding(.bottom, 22)
            .frame(width: 268)
            .background { Rectangle().fill(.regularMaterial).ignoresSafeArea() }
            .overlay(alignment: .trailing) { TDC.hairline.frame(width: 1) }

            moduleContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private var moduleContent: some View {
        switch module {
        case .home:
            HomeView(goTo: { module = $0 }, openSettings: { showSettings = true })
        case .money:
            TDLockGate { MoneyRootView(form: $form) }
        case .plan:
            PlanRootView()
        case .focus:
            FocusRootView()
        case .train:
            TrainRootView()
        }
    }
}

/// Module stub card — keeps the shell feeling real while slices land.
struct ModulePlaceholder: View {
    let module: TDModule
    let title: String
    let detail: String

    var body: some View {
        ZStack {
            TDAmbient(module: module)
            VStack(spacing: 14) {
                Spacer()
                ZStack {
                    RoundedRectangle(cornerRadius: 24)
                        .fill(module.accent.opacity(0.15))
                        .frame(width: 84, height: 84)
                    Image(systemName: module.icon)
                        .font(.system(size: 36)).foregroundStyle(module.accent)
                }
                Text(title).font(.system(size: 26, weight: .bold)).foregroundStyle(TDC.text)
                Text(detail).font(.system(size: 14)).foregroundStyle(TDC.text2)
                    .multilineTextAlignment(.center).frame(maxWidth: 340)
                Spacer()
            }
            .padding(24)
        }
    }
}
