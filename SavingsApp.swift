import SwiftUI
import UserNotifications

// MARK: - Màu và định dạng tiền

let brand = Color(red: 0.07, green: 0.60, blue: 0.47)

private let moneyFormatter: NumberFormatter = {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.usesGroupingSeparator = true
    f.groupingSeparator = "."
    f.maximumFractionDigits = 0
    return f
}()

func vnd(_ value: Double) -> String {
    (moneyFormatter.string(from: NSNumber(value: value)) ?? "0") + " ₫"
}

func amountFrom(_ text: String) -> Double {
    let digits = text.filter { $0.isASCII && $0.isNumber }
    return Double(digits) ?? 0
}

// MARK: - Dữ liệu

struct Entry: Identifiable, Codable {
    var id = UUID()
    var amount: Double   // dương = nạp, âm = rút
    var note: String
    var date = Date()
}

struct Goal: Identifiable, Codable {
    var id = UUID()
    var name: String
    var emoji: String
    var target: Double
    var entries: [Entry] = []

    var saved: Double { entries.reduce(0) { $0 + $1.amount } }
    var progress: Double { target > 0 ? min(max(saved / target, 0), 1) : 0 }
}

final class Store: ObservableObject {
    @Published var goals: [Goal] = [] {
        didSet { saveGoals() }
    }
    @Published var reminderOn = false {
        didSet {
            UserDefaults.standard.set(reminderOn, forKey: "reminderOn")
            scheduleReminder()
        }
    }
    @Published var reminderTime = Store.defaultTime() {
        didSet {
            UserDefaults.standard.set(reminderTime.timeIntervalSince1970, forKey: "reminderTime")
            if reminderOn { scheduleReminder() }
        }
    }

    var total: Double { goals.reduce(0) { $0 + $1.saved } }

    init() {
        let d = UserDefaults.standard
        if let data = d.data(forKey: "goals"),
           let saved = try? JSONDecoder().decode([Goal].self, from: data) {
            goals = saved
        }
        let t = d.double(forKey: "reminderTime")
        if t > 0 { reminderTime = Date(timeIntervalSince1970: t) }
        reminderOn = d.bool(forKey: "reminderOn")
    }

    static func defaultTime() -> Date {
        Calendar.current.date(bySettingHour: 20, minute: 0, second: 0, of: Date()) ?? Date()
    }

    func goal(_ id: UUID) -> Goal? {
        goals.first { $0.id == id }
    }

    func addGoal(name: String, emoji: String, target: Double) {
        goals.append(Goal(name: name, emoji: emoji, target: target))
    }

    func addEntry(goalID: UUID, amount: Double, note: String) {
        guard let i = goals.firstIndex(where: { $0.id == goalID }) else { return }
        goals[i].entries.append(Entry(amount: amount, note: note))
    }

    func removeEntries(goalID: UUID, ids: [UUID]) {
        guard let i = goals.firstIndex(where: { $0.id == goalID }) else { return }
        goals[i].entries.removeAll { ids.contains($0.id) }
    }

    private func saveGoals() {
        if let data = try? JSONEncoder().encode(goals) {
            UserDefaults.standard.set(data, forKey: "goals")
        }
    }

    private func scheduleReminder() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["daily"])
        guard reminderOn else { return }
        let time = reminderTime
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            if !granted {
                DispatchQueue.main.async { self.reminderOn = false }
                return
            }
            let content = UNMutableNotificationContent()
            content.title = "Đến giờ tiết kiệm rồi! 🐷"
            content.body = "Hôm nay bạn đã bỏ ống heo chưa?"
            content.sound = .default
            let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: true)
            center.add(UNNotificationRequest(identifier: "daily", content: content, trigger: trigger))
        }
    }
}

// MARK: - App

@main
struct TietKiemApp: App {
    @StateObject private var store = Store()

    var body: some Scene {
        WindowGroup {
            TabView {
                GoalsView()
                    .tabItem { Label("Mục tiêu", systemImage: "flag.fill") }
                ReminderView()
                    .tabItem { Label("Nhắc nhở", systemImage: "bell.fill") }
            }
            .accentColor(brand)
            .environmentObject(store)
        }
    }
}

// MARK: - Danh sách mục tiêu

struct GoalsView: View {
    @EnvironmentObject var store: Store
    @State private var showAdd = false

    var body: some View {
        NavigationView {
            List {
                Section {
                    SummaryCard(total: store.total, count: store.goals.count)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                Section(header: Text("Mục tiêu của bạn")) {
                    if store.goals.isEmpty {
                        Text("Chưa có mục tiêu nào. Nhấn dấu + để tạo mục tiêu đầu tiên.")
                            .foregroundColor(.secondary)
                    }
                    ForEach(store.goals) { goal in
                        NavigationLink(destination: GoalDetailView(goalID: goal.id)) {
                            GoalRow(goal: goal)
                        }
                    }
                    .onDelete { store.goals.remove(atOffsets: $0) }
                }
            }
            .listStyle(InsetGroupedListStyle())
            .navigationTitle("Tiết Kiệm")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showAdd = true } label: {
                        Image(systemName: "plus.circle.fill").font(.title3)
                    }
                }
            }
            .sheet(isPresented: $showAdd) {
                AddGoalView().environmentObject(store)
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}

struct SummaryCard: View {
    let total: Double
    let count: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Tổng đã tiết kiệm")
                .font(.subheadline)
                .foregroundColor(Color.white.opacity(0.85))
            Text(vnd(total))
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text("\(count) mục tiêu")
                .font(.footnote)
                .foregroundColor(Color.white.opacity(0.85))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(brand)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

struct GoalRow: View {
    let goal: Goal

    var body: some View {
        HStack(spacing: 14) {
            Text(goal.emoji)
                .font(.system(size: 30))
                .frame(width: 52, height: 52)
                .background(brand.opacity(0.12))
                .clipShape(Circle())
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(goal.name)
                        .font(.headline)
                        .lineLimit(1)
                    Spacer()
                    Text("\(Int(goal.progress * 100))%")
                        .font(Font.subheadline.bold())
                        .foregroundColor(brand)
                }
                ProgressView(value: goal.progress)
                    .progressViewStyle(LinearProgressViewStyle(tint: brand))
                Text("\(vnd(goal.saved)) / \(vnd(goal.target))")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 6)
    }
}

// MARK: - Chi tiết mục tiêu

enum AmountMode: String, Identifiable {
    case deposit, withdraw
    var id: String { rawValue }
}

struct GoalDetailView: View {
    @EnvironmentObject var store: Store
    let goalID: UUID
    @State private var mode: AmountMode?

    var body: some View {
        if let goal = store.goal(goalID) {
            VStack(spacing: 16) {
                VStack(spacing: 8) {
                    Text(goal.emoji).font(.system(size: 52))
                    Text(vnd(goal.saved))
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text("Mục tiêu: \(vnd(goal.target))")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    ProgressView(value: goal.progress)
                        .progressViewStyle(LinearProgressViewStyle(tint: brand))
                        .padding(.horizontal, 32)
                    Text(statusText(goal))
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
                .padding(.top, 8)

                HStack(spacing: 12) {
                    actionButton("Nạp tiền", "plus.circle.fill", brand) { mode = .deposit }
                    actionButton("Rút tiền", "minus.circle.fill", Color.orange) { mode = .withdraw }
                }
                .padding(.horizontal)

                List {
                    Section(header: Text("Lịch sử")) {
                        if goal.entries.isEmpty {
                            Text("Chưa có giao dịch nào. Nhấn Nạp tiền để bắt đầu.")
                                .foregroundColor(.secondary)
                        }
                        ForEach(history(goal)) { entry in
                            EntryRow(entry: entry)
                        }
                        .onDelete { offsets in
                            let list = history(goal)
                            store.removeEntries(goalID: goalID, ids: offsets.map { list[$0].id })
                        }
                    }
                }
                .listStyle(InsetGroupedListStyle())
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle(goal.name)
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $mode) { m in
                AmountSheet(goalID: goalID, isDeposit: m == .deposit)
                    .environmentObject(store)
            }
        } else {
            Text("Mục tiêu này đã bị xóa.")
                .foregroundColor(.secondary)
        }
    }

    private func history(_ g: Goal) -> [Entry] {
        g.entries.sorted { $0.date > $1.date }
    }

    private func statusText(_ g: Goal) -> String {
        if g.target > 0 && g.saved >= g.target { return "🎉 Bạn đã đạt mục tiêu!" }
        return "Còn thiếu \(vnd(max(g.target - g.saved, 0)))"
    }

    private func actionButton(_ title: String, _ icon: String, _ color: Color,
                              _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .foregroundColor(.white)
                .background(color)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}

struct EntryRow: View {
    let entry: Entry

    private var title: String {
        if !entry.note.isEmpty { return entry.note }
        return entry.amount >= 0 ? "Nạp tiền" : "Rút tiền"
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Text((entry.amount >= 0 ? "+" : "−") + vnd(abs(entry.amount)))
                .font(.headline)
                .foregroundColor(entry.amount >= 0 ? brand : Color.orange)
        }
    }
}

// MARK: - Nạp / rút tiền

struct AmountSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let goalID: UUID
    let isDeposit: Bool
    @State private var amountText = ""
    @State private var note = ""

    private var amount: Double { amountFrom(amountText) }
    private var saved: Double { store.goal(goalID)?.saved ?? 0 }
    private var isValid: Bool { amount > 0 && (isDeposit || amount <= saved) }

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Số tiền (₫)")) {
                    TextField("Ví dụ: 50000", text: $amountText)
                        .keyboardType(.numberPad)
                    if amount > 0 {
                        Text(vnd(amount)).foregroundColor(.secondary)
                    }
                    if !isDeposit && amount > saved {
                        Text("Số tiền rút vượt quá số dư hiện có (\(vnd(saved)))")
                            .font(.footnote)
                            .foregroundColor(.red)
                    }
                }
                Section(header: Text("Ghi chú")) {
                    TextField("Không bắt buộc", text: $note)
                }
            }
            .navigationTitle(isDeposit ? "Nạp tiền" : "Rút tiền")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        let cleanNote = note.trimmingCharacters(in: .whitespaces)
                        store.addEntry(goalID: goalID,
                                       amount: isDeposit ? amount : -amount,
                                       note: cleanNote)
                        dismiss()
                    }
                    .disabled(!isValid)
                }
            }
        }
    }
}

// MARK: - Mục tiêu mới

struct AddGoalView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var emoji = "🐷"
    @State private var targetText = ""

    private let emojis = ["🐷", "🏠", "✈️", "📱", "🚗", "🎓"]

    private var target: Double { amountFrom(targetText) }
    private var cleanName: String { name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Tên mục tiêu")) {
                    TextField("Ví dụ: Mua điện thoại mới", text: $name)
                }
                Section(header: Text("Số tiền cần đạt (₫)")) {
                    TextField("Ví dụ: 10000000", text: $targetText)
                        .keyboardType(.numberPad)
                    if target > 0 {
                        Text(vnd(target)).foregroundColor(.secondary)
                    }
                }
                Section(header: Text("Biểu tượng")) {
                    Picker("Biểu tượng", selection: $emoji) {
                        ForEach(emojis, id: \.self) { item in
                            Text(item).tag(item)
                        }
                    }
                    .pickerStyle(SegmentedPickerStyle())
                }
            }
            .navigationTitle("Mục tiêu mới")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Tạo") {
                        store.addGoal(name: cleanName, emoji: emoji, target: target)
                        dismiss()
                    }
                    .disabled(cleanName.isEmpty || target <= 0)
                }
            }
        }
    }
}

// MARK: - Nhắc nhở

struct ReminderView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        NavigationView {
            Form {
                Section(
                    header: Text("Nhắc nhở mỗi ngày"),
                    footer: Text("App sẽ gửi thông báo nhắc bạn bỏ ống heo vào giờ bạn chọn.")
                ) {
                    Toggle("Bật nhắc nhở", isOn: $store.reminderOn)
                    if store.reminderOn {
                        DatePicker("Giờ nhắc",
                                   selection: $store.reminderTime,
                                   displayedComponents: .hourAndMinute)
                    }
                }
                Section(header: Text("Dữ liệu")) {
                    Text("Dữ liệu được lưu ngay trong máy. Xóa app sẽ mất dữ liệu.")
                        .foregroundColor(.secondary)
                }
            }
            .navigationTitle("Nhắc nhở")
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}
