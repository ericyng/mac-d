import SwiftUI

struct RemindersWindowView: View {
    @StateObject private var store = VaultStore.shared
    @StateObject private var settings = AppSettings.shared
    @State private var reminders: [Reminder] = []
    @State private var quickAddText: String = ""
    enum ViewMode: String, CaseIterable { case today, all, calendar }
    @State private var viewMode: ViewMode = .today
    @State private var selectedList: String? = nil
    @State private var undoStack: [[Reminder]] = []

    var body: some View {
        VStack(spacing: 0) {
            header
            listChips
            Divider()
            if store.vaultURL == nil {
                VStack(spacing: 12) {
                    Text("Open a vault to use reminders.")
                        .foregroundStyle(.secondary)
                    Button("Open Vault…") { store.openVault() }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                quickAddBar
                Divider()
                list
            }
        }
        .frame(minWidth: 320, idealWidth: 360, minHeight: 400, idealHeight: 520)
        .tint(settings.tint)
        .onAppear { reload(); schedule() }
        .onChange(of: store.notes) { _, _ in reload(); schedule() }
        .background(KeyHandler(onUndo: undo))
    }

    private var header: some View {
        HStack {
            Text("Reminders")
                .font(.headline)
            Spacer()
            Picker("", selection: $viewMode) {
                ForEach(ViewMode.allCases, id: \.self) { m in
                    Text(m.rawValue.capitalized).tag(m)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 180)
        }
        .padding(12)
    }

    private var availableLists: [String] {
        Array(Set(reminders.compactMap { $0.list })).sorted()
    }

    private var listChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip(label: "All", selected: selectedList == nil) { selectedList = nil }
                ForEach(availableLists, id: \.self) { l in
                    chip(label: l, selected: selectedList == l) { selectedList = l }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
    }

    private func chip(label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.caption)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(selected ? Color.accentColor : Color.secondary.opacity(0.15), in: Capsule())
                .foregroundStyle(selected ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    private var quickAddBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus.circle.fill")
                .foregroundStyle(.secondary)
            TextField("Quick add (try 'buy milk every monday at 9am')", text: $quickAddText)
                .textFieldStyle(.plain)
                .onSubmit { quickAdd() }
            if !quickAddText.isEmpty {
                Button("Add") { quickAdd() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var todayReminders: [Reminder] {
        let cal = Calendar.current
        let endOfDay = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date()))!
        return reminders.filter { r in
            guard r.enabled else { return false }
            guard let due = r.nextDue() else { return false }
            return due < endOfDay
        }
    }

    private var list: some View {
        Group {
            if viewMode == .calendar {
                CalendarView(reminders: reminders)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        let base: [Reminder] = viewMode == .today ? todayReminders : reminders
                        let visible = selectedList == nil ? base : base.filter { $0.list == selectedList }
                        let due = visible.filter { $0.isDue }
                            .sorted { ($0.pinned && !$1.pinned) || ($0.pinned == $1.pinned && ($0.nextDue() ?? .distantFuture) < ($1.nextDue() ?? .distantFuture)) }
                        let upcoming = visible.filter { !$0.isDue && $0.enabled && $0.nextDue() != nil }
                            .sorted { ($0.pinned && !$1.pinned) || ($0.pinned == $1.pinned && ($0.nextDue() ?? .distantFuture) < ($1.nextDue() ?? .distantFuture)) }

                        if !due.isEmpty {
                            section("Due now", items: due)
                        }
                        if !upcoming.isEmpty {
                            section(viewMode == .all ? "Upcoming" : "Later today / soon", items: upcoming)
                        }
                        let archived = reminders.filter { $0.schedule == .none && $0.lastCompleted != nil }
                        if viewMode == .all && !archived.isEmpty {
                            section("Archive", items: archived)
                        }
                        if due.isEmpty && upcoming.isEmpty {
                            Text(viewMode == .all ? "No reminders yet." : "Nothing due today. 🎉")
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 40)
                        }
                    }
                    .padding(12)
                }
            }
        }
    }

    private func section(_ title: String, items: [Reminder]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            ForEach(items) { r in
                ReminderRowView(reminder: r, onDone: { done(r) }, onSnooze: { snooze(r) }, onOpen: { open(r) }, onToggle: { toggle(r) }, onRename: { newTitle in rename(r, to: newTitle) }, onPin: { pin(r) }, onCompletePrevious: { completePrevious(r) }, onSkip: { skip(r) })
            }
        }
    }

    private func reload() {
        reminders = store.loadReminders()
    }

    private func snapshot() {
        undoStack.append(reminders)
        if undoStack.count > 20 { undoStack.removeFirst() }
    }

    private func persist() {
        store.saveReminders(reminders)
        reload()
    }

    private func quickAdd() {
        let text = quickAddText.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        snapshot()
        var list = reminders
        var reminder = Reminder.fromNatural(text)
        // The id is a slug of the title, so adding the same title twice would
        // create two rows with one identity: Done would hit the first, and the
        // notification ids would overwrite each other.
        if list.contains(where: { $0.id == reminder.id }) {
            reminder.id += "-\(UUID().uuidString.prefix(8).lowercased())"
        }
        list.append(reminder)
        reminders = list
        quickAddText = ""
        persist()
    }

    private func done(_ r: Reminder) {
        guard let idx = reminders.firstIndex(where: { $0.id == r.id }) else { return }
        snapshot()
        reminders[idx].advance()
        persist()
    }

    private func snooze(_ r: Reminder) {
        guard let idx = reminders.firstIndex(where: { $0.id == r.id }) else { return }
        snapshot()
        reminders[idx].snooze(until: Date().addingTimeInterval(3600))
        persist()
    }

    private func toggle(_ r: Reminder) {
        guard let idx = reminders.firstIndex(where: { $0.id == r.id }) else { return }
        snapshot()
        reminders[idx].enabled.toggle()
        persist()
    }

    private func pin(_ r: Reminder) {
        guard let idx = reminders.firstIndex(where: { $0.id == r.id }) else { return }
        snapshot()
        reminders[idx].pinned.toggle()
        persist()
    }

    private func skip(_ r: Reminder) {
        guard let idx = reminders.firstIndex(where: { $0.id == r.id }) else { return }
        snapshot()
        reminders[idx].skip()
        persist()
    }

    private func completePrevious(_ r: Reminder) {
        guard let idx = reminders.firstIndex(where: { $0.id == r.id }) else { return }
        snapshot()
        reminders[idx].advanceCatchingUp()
        persist()
    }

    private func rename(_ r: Reminder, to newTitle: String) {
        let t = newTitle.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, let idx = reminders.firstIndex(where: { $0.id == r.id }) else { return }
        snapshot()
        reminders[idx].title = t
        persist()
    }

    private func open(_ r: Reminder) {
        if let note = store.remindersNote() {
            store.selectedNoteID = note.url
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func undo() {
        guard let prev = undoStack.popLast() else { return }
        reminders = prev
        persist()
    }

    private func schedule() {
        Task {
            if settings.remindersNotifications {
                _ = await ReminderScheduler.shared.requestAuthorizationIfNeeded()
            }
            await MainActor.run {
                ReminderScheduler.shared.reschedule(reminders: reminders)
            }
        }
    }
}

struct ReminderRowView: View {
    let reminder: Reminder
    let onDone: () -> Void
    let onSnooze: () -> Void
    let onOpen: () -> Void
    let onToggle: () -> Void
    let onRename: (String) -> Void
    let onPin: () -> Void
    let onCompletePrevious: () -> Void
    let onSkip: () -> Void

    @State private var isEditing: Bool = false
    @State private var editingTitle: String = ""

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Button(action: onToggle) {
                Image(systemName: reminder.enabled ? "circle" : "circle.slash")
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    if reminder.pinned {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                    if isEditing {
                        TextField("Title", text: $editingTitle, onCommit: {
                            onRename(editingTitle)
                            isEditing = false
                        })
                        .textFieldStyle(.roundedBorder)
                    } else {
                        Text(reminder.title)
                            .strikethrough(reminder.lastCompleted != nil && reminder.schedule == .none)
                            .onTapGesture(count: 2) {
                                editingTitle = reminder.title
                                isEditing = true
                            }
                    }
                }
                Text(reminder.scheduleSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if reminder.streak > 1 {
                    Text("🔥 \(reminder.streak)-day streak")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                }
                if let due = reminder.nextDue() {
                    Text(due, style: .relative)
                        .font(.caption2)
                        .foregroundStyle(reminder.isDue ? .red : .secondary)
                }
            }
            Spacer()
            HStack(spacing: 4) {
                Button("Done", action: onDone)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(!reminder.enabled)
                Menu {
                    Button(reminder.pinned ? "Unpin" : "Pin", action: onPin)
                    Button("Snooze 1 hour", action: onSnooze)
                    Button("Skip this occurrence", action: onSkip)
                    Button("Complete for previous occurrence", action: onCompletePrevious)
                    Button("Open note", action: onOpen)
                } label: {
                    Image(systemName: "ellipsis")
                }
                .menuStyle(.borderlessButton)
            }
        }
        .padding(8)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
        .gesture(DragGesture(minimumDistance: 30).onEnded { value in
            if value.translation.width > 80 { onDone() }
        })
    }
}

struct CalendarView: View {
    let reminders: [Reminder]
    @State private var month: Date = Date()
    private let cal = Calendar.current
    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Button { month = cal.date(byAdding: .month, value: -1, to: month)! } label: { Image(systemName: "chevron.left") }
                Spacer()
                Text(month, format: .dateTime.month(.wide).year())
                    .font(.headline)
                Spacer()
                Button { month = cal.date(byAdding: .month, value: 1, to: month)! } label: { Image(systemName: "chevron.right") }
            }
            .padding(.horizontal)
            let days = daysInMonth()
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 4) {
                ForEach(Array(["S","M","T","W","T","F","S"].enumerated()), id: \.offset) { _, d in
                    Text(d).font(.caption2.bold()).foregroundStyle(.secondary)
                }
                ForEach(days.indices, id: \.self) { i in
                    let day = days[i]
                    VStack(spacing: 2) {
                        if let day {
                            Text("\(cal.component(.day, from: day))")
                                .font(.caption)
                            let c = countDue(on: day)
                            if c > 0 {
                                Circle().fill(.red).frame(width: 6, height: 6)
                            }
                        } else {
                            Text("")
                        }
                    }
                    .frame(height: 32)
                }
            }
            .padding(.horizontal)
        }
        .padding(.vertical)
    }
    private func daysInMonth() -> [Date?] {
        guard let range = cal.range(of: .day, in: .month, for: month),
              let first = cal.date(from: cal.dateComponents([.year, .month], from: month)) else { return [] }
        let firstWeekday = cal.component(.weekday, from: first)
        var result: [Date?] = Array(repeating: nil, count: firstWeekday - 1)
        for d in 0..<range.count {
            result.append(cal.date(byAdding: .day, value: d, to: first))
        }
        return result
    }
    private func countDue(on day: Date) -> Int {
        let start = cal.startOfDay(for: day)
        let end = cal.date(byAdding: .day, value: 1, to: start)!
        return reminders.filter { r in
            guard let due = r.nextDue() else { return false }
            return due >= start && due < end
        }.count
    }
}

struct KeyHandler: NSViewRepresentable {
    let onUndo: () -> Void
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers == "z" {
                onUndo()
                return nil
            }
            return event
        }
        context.coordinator.monitor = monitor
        return v
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator() }
    class Coordinator {
        var monitor: Any?
        deinit {
            // The window can close while the app keeps running; leaving the
            // monitor installed would swallow Cmd+Z everywhere, once per visit.
            if let monitor { NSEvent.removeMonitor(monitor) }
        }
    }
}
