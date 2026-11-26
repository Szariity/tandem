import SwiftUI
import TandemCore

/// New/edit item sheet — task, event or time block (04-planner §2).
struct ItemFormView: View {
    @Environment(PlanStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let request: ItemFormRequest
    var onSave: (TDItem) -> Void

    @State private var title: String
    @State private var notes: String
    @State private var kind: TDItemKind
    @State private var important: Bool
    @State private var hasDue: Bool
    @State private var dueDate: Date
    @State private var hasSched: Bool
    @State private var schedDate: Date
    @State private var hasTime: Bool
    @State private var timeDate: Date
    @State private var durationMin: Int
    @State private var projectID: String?

    init(request: ItemFormRequest, onSave: @escaping (TDItem) -> Void) {
        self.request = request
        self.onSave = onSave
        let e = request.editing
        _title = State(initialValue: e?.title ?? "")
        _notes = State(initialValue: e?.notes ?? "")
        _kind = State(initialValue: e?.kind ?? request.kind)
        _important = State(initialValue: e?.important ?? (request.quadrant == .q1 || request.quadrant == .q2))
        _hasDue = State(initialValue: e?.dueDate != nil)
        _dueDate = State(initialValue: e?.dueDate?.toDate() ?? Date())
        _hasSched = State(initialValue: e?.scheduledDate != nil || request.date != nil)
        _schedDate = State(initialValue: (e?.scheduledDate ?? request.date)?.toDate() ?? Date())
        _hasTime = State(initialValue: e?.startTime != nil || request.time != nil)
        var comps = DateComponents()
        let tp = (e?.startTime ?? request.time ?? "09:00").split(separator: ":").compactMap { Int($0) }
        comps.hour = tp.first ?? 9; comps.minute = tp.count > 1 ? tp[1] : 0
        _timeDate = State(initialValue: Calendar.current.date(from: comps) ?? Date())
        _durationMin = State(initialValue: e?.durationMin ?? 30)
        _projectID = State(initialValue: e?.projectID)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    TextField("Title", text: $title)
                        .font(.system(size: 20, weight: .bold)).foregroundStyle(TDC.text)
                        .padding(.horizontal, 4)

                    HStack(spacing: 8) {
                        ForEach([TDItemKind.task, .event, .block], id: \.self) { k in
                            Button { kind = k } label: {
                                TDChip(title: k.rawValue.capitalized, selected: kind == k, accent: TDC.plan)
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                        Button { important.toggle() } label: {
                            Image(systemName: important ? "star.fill" : "star")
                                .font(.system(size: 18))
                                .foregroundStyle(important ? TDC.warning : TDC.text3)
                        }
                        .buttonStyle(.plain)
                    }

                    VStack(spacing: 0) {
                        Toggle("Due date", isOn: $hasDue).tint(TDC.plan)
                        if hasDue {
                            DatePicker("", selection: $dueDate, displayedComponents: .date)
                                .datePickerStyle(.graphical).tint(TDC.plan)
                        }
                        Divider().overlay(TDC.hairline)
                        Toggle("Scheduled", isOn: $hasSched).tint(TDC.plan)
                        if hasSched {
                            DatePicker("Day", selection: $schedDate, displayedComponents: .date).tint(TDC.plan)
                            Toggle("Start time", isOn: $hasTime).tint(TDC.plan)
                            if hasTime {
                                DatePicker("Time", selection: $timeDate, displayedComponents: .hourAndMinute).tint(TDC.plan)
                                Stepper("Duration: \(durationMin) min", value: $durationMin, in: 5...480, step: 5).tint(TDC.plan)
                            }
                        }
                    }
                    .font(.system(size: 14))
                    .foregroundStyle(TDC.text)
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .tdCard()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("PROJECT").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                Button { projectID = nil } label: {
                                    TDChip(title: "None", selected: projectID == nil, accent: TDC.plan)
                                }
                                .buttonStyle(.plain)
                                ForEach(store.projects) { p in
                                    Button { projectID = p.id } label: {
                                        TDChip(title: p.name, selected: projectID == p.id, accent: TDC.plan)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    TextField("Notes", text: $notes, axis: .vertical)
                        .font(.system(size: 14)).foregroundStyle(TDC.text)
                        .lineLimit(3...6)
                        .padding(14).tdCard()
                }
                .padding(.horizontal, 20).padding(.top, 8)
            }
            .background(TDAmbient(module: .plan))
            .navigationTitle(request.editing == nil ? "New item" : "Edit item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.foregroundStyle(TDC.text2)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .font(.system(size: 15, weight: .bold)).foregroundStyle(TDC.plan)
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func save() {
        var i = request.editing ?? TDItem(id: UUID().uuidString, kind: kind, title: "")
        i.kind = kind
        i.title = title.trimmingCharacters(in: .whitespaces)
        i.notes = notes
        i.important = important
        i.dueDate = hasDue ? TLocalDate(dueDate) : nil
        i.scheduledDate = hasSched ? TLocalDate(schedDate) : nil
        i.projectID = projectID
        if hasSched && hasTime {
            let c = Calendar.current.dateComponents([.hour, .minute], from: timeDate)
            i.startTime = String(format: "%02d:%02d", c.hour ?? 9, c.minute ?? 0)
            i.durationMin = durationMin
        } else {
            i.startTime = nil
        }
        // preset quadrant → set overrides (03.3.6)
        if request.editing == nil, let q = request.quadrant {
            switch q {
            case .q1: i.important = true; i.urgentOverride = true
            case .q2: i.important = true; i.urgentOverride = false
            case .q3: i.important = false; i.urgentOverride = true
            case .q4: i.important = false; i.urgentOverride = false
            }
        }
        onSave(i)
        dismiss()
    }
}
