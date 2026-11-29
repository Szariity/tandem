import SwiftUI
import Charts
import TandemCore

/// Train → Body (D31): bodyweight + tape measurements with a trend chart per kind.
struct TrainBodyView: View {
    @Environment(MeasureStore.self) private var store
    @State private var kind: MeasureKind = .weight
    @State private var showLog = false
    @State private var showAll = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                latestStrip
                trendCard
                historyCard
            }
            .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 150)
        }
        .scrollIndicators(.hidden)
        .sheet(isPresented: $showLog) { LogMeasurementSheet() }
    }

    // MARK: latest values — one chip card per kind that has data

    private var latestStrip: some View {
        let kinds = MeasureKind.allCases.filter { store.latest($0) != nil }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("BODY").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
                Spacer()
                Button { showLog = true } label: {
                    Label("Log", systemImage: "plus")
                        .font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(TDC.train, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            if kinds.isEmpty {
                HStack(spacing: 12) {
                    Image(systemName: "scalemass.fill").font(.system(size: 20)).foregroundStyle(TDC.train)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Track weight & measurements").font(.system(size: 14, weight: .semibold)).foregroundStyle(TDC.text)
                        Text("Log your first reading — trends show up after two.").font(.system(size: 12)).foregroundStyle(TDC.text2)
                    }
                    Spacer()
                }
                .padding(14).tdCard()
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(kinds) { k in
                            Button { kind = k } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(k.label).font(.system(size: 11, weight: .semibold)).foregroundStyle(TDC.text3)
                                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                                        Text(String(format: "%.1f", store.latest(k)!.value))
                                            .font(.system(size: 19, weight: .bold, design: .rounded)).foregroundStyle(TDC.text)
                                        Text(k.unit).font(.system(size: 11)).foregroundStyle(TDC.text3)
                                    }
                                    if let d = store.delta(k) {
                                        Text((d > 0 ? "+" : "") + String(format: "%.1f /wk", d))
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(k == .weight || k == .bodyfat
                                                           ? (d <= 0 ? TDC.positive : TDC.negative)
                                                           : (d >= 0 ? TDC.positive : TDC.negative))
                                    } else {
                                        Text("—").font(.system(size: 10)).foregroundStyle(TDC.text3)
                                    }
                                }
                                .padding(.horizontal, 12).padding(.vertical, 10)
                                .frame(minWidth: 96, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                            .background(kind == k ? TDC.train.opacity(0.12) : TDC.surfaceFill,
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(kind == k ? TDC.train.opacity(0.5) : .clear, lineWidth: 1))
                        }
                    }
                }
            }
        }
    }

    // MARK: trend chart for the selected kind

    private var trendCard: some View {
        let s = store.series(kind)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(kind.label.uppercased()) · TREND").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
                Spacer()
                Menu {
                    ForEach(MeasureKind.allCases) { k in
                        Button(k.label) { kind = k }
                    }
                } label: {
                    Label(kind.label, systemImage: "chevron.up.chevron.down")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(TDC.train)
                }
            }
            if s.count < 2 {
                Text(s.isEmpty ? "No \(kind.label.lowercased()) readings yet." : "One reading — log another to see the trend.")
                    .font(.system(size: 13)).foregroundStyle(TDC.text2).padding(.vertical, 10)
            } else {
                Chart(s) { m in
                    AreaMark(x: .value("Date", m.date.toDate()), y: .value(kind.unit, m.value))
                        .foregroundStyle(LinearGradient(colors: [TDC.train.opacity(0.28), .clear],
                                                        startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("Date", m.date.toDate()), y: .value(kind.unit, m.value))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(TDC.train).lineStyle(StrokeStyle(lineWidth: 2))
                    PointMark(x: .value("Date", m.date.toDate()), y: .value(kind.unit, m.value))
                        .foregroundStyle(TDC.train).symbolSize(24)
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day, count: max(1, s.count > 14 ? 7 : s.count > 4 ? 3 : 1))) { _ in
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated)).font(.system(size: 9))
                    }
                }
                .chartYAxis { AxisMarks(position: .leading) { _ in AxisValueLabel().font(.system(size: 9)) } }
                .frame(height: 150)
            }
        }
        .tdCard()
    }

    // MARK: history

    private var historyCard: some View {
        let s = store.series(kind).reversed()
        let shown = showAll ? Array(s) : Array(s.prefix(6))
        return VStack(alignment: .leading, spacing: 6) {
            Text("HISTORY").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
            if s.isEmpty { Text("Nothing logged for \(kind.label.lowercased()).").font(.system(size: 13)).foregroundStyle(TDC.text2) }
            ForEach(shown) { m in
                HStack {
                    Text(m.date.shortLabel()).font(.system(size: 13)).foregroundStyle(TDC.text2)
                    Spacer()
                    if !m.notes.isEmpty {
                        Text(m.notes).font(.system(size: 11)).foregroundStyle(TDC.text3).lineLimit(1)
                    }
                    Text(String(format: "%.1f %@", m.value, m.unit))
                        .font(.system(size: 13, weight: .semibold, design: .monospaced)).foregroundStyle(TDC.text)
                }
                .padding(.vertical, 4)
                .contextMenu {
                    Button("Delete", role: .destructive) { store.delete(m) }
                }
                TDC.hairline.frame(height: 1)
            }
            if s.count > 6 && !showAll {
                Button("Show all \(s.count)") { showAll = true }
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(TDC.train)
                    .buttonStyle(.plain)
            }
        }
        .tdCard()
    }
}

// MARK: - log sheet

struct LogMeasurementSheet: View {
    @Environment(MeasureStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var kind: MeasureKind = .weight
    @State private var valueText = ""
    @State private var date = Date()
    @State private var notes = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                TDSeg(options: MeasureKind.allCases, label: { $0.label },
                      selection: $kind, activeColor: TDC.train)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    TextField("0.0", text: $valueText)
                        .keyboardType(.decimalPad)
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                        .foregroundStyle(TDC.text).multilineTextAlignment(.center)
                        .frame(minWidth: 120)
                    Text(kind.unit).font(.system(size: 18)).foregroundStyle(TDC.text3)
                }
                .frame(maxWidth: .infinity)
                DatePicker("When", selection: $date, displayedComponents: .date)
                    .font(.system(size: 14)).foregroundStyle(TDC.text2)
                    .datePickerStyle(.compact)
                TextField("Notes (optional)", text: $notes)
                    .font(.system(size: 14)).foregroundStyle(TDC.text)
                    .padding(12).background(TDC.surfaceFill, in: RoundedRectangle(cornerRadius: 10))
                Button {
                    let v = Double(valueText.replacingOccurrences(of: ",", with: ".")) ?? 0
                    guard v > 0 else { return }
                    store.log(kind: kind, value: v, date: TLocalDate(date), notes: notes)
                    dismiss()
                } label: {
                    Text("Save").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 13)
                        .background(valueText.isEmpty ? TDC.track : TDC.train,
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain).disabled(valueText.isEmpty)
                Spacer()
            }
            .padding(20)
            .navigationTitle("Log measurement")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.foregroundStyle(TDC.text2)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
