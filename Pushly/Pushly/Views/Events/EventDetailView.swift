import SwiftUI
import SwiftData

struct EventDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Bindable var event: Event

    @State private var showCompletionSheet = false
    @State private var showNextEventEditor = false
    @State private var showEditEditor = false
    @State private var suggestedNextDate: Date?
    @State private var showDeleteAlert = false
    @State private var showAmountEditor = false
    @State private var amountText = ""
    @State private var pendingFollowUpMonths: Int?

    private var daysLeft: Int { event.scheduledDate.daysFromNow }

    private var countdownLabel: String {
        if daysLeft > 0 { "DAYS LEFT" }
        else if daysLeft == 0 { "TODAY" }
        else { "DAYS PAST" }
    }

    var body: some View {
        ZStack {
            AppBackground()

            ScrollView {
                VStack(spacing: 16) {
                    heroCard
                    notificationCard
                    detailCard
                    completeButton
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 100)
            }
        }
        .navigationTitle("予定の詳細")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        showEditEditor = true
                    } label: {
                        Label("編集", systemImage: "pencil")
                    }

                    Button(role: .destructive) {
                        showDeleteAlert = true
                    } label: {
                        Label("削除", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.ink)
                }
            }
        }
        .navigationDestination(isPresented: $showEditEditor) {
            EventEditorView(event: event)
        }
        .alert("この予定を削除しますか？", isPresented: $showDeleteAlert) {
            Button("削除", role: .destructive) { deleteEvent() }
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text("通知も取り消されます。")
        }
        .sheet(isPresented: $showCompletionSheet) {
            CompletionSheet(event: event) { choice in
                showCompletionSheet = false
                switch choice {
                case .createNext:
                    suggestedNextDate = Calendar.current.date(byAdding: .year, value: 1, to: event.scheduledDate)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        showNextEventEditor = true
                    }
                case .followUp(let months):
                    pendingFollowUpMonths = months
                    completeAndDismiss {
                        event.followUpMonths = months
                        Task {
                            await NotificationScheduler.shared.scheduleFollowUp(for: event, months: months)
                        }
                    }
                case .justFinish:
                    completeAndDismiss()
                }
            }
        }
        .navigationDestination(isPresented: $showNextEventEditor) {
            if let template = event.template {
                EventEditorView(template: template, suggestedDate: suggestedNextDate, onSaved: {
                    completeEvent()
                    showNextEventEditor = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        dismiss()
                    }
                })
            }
        }
    }

    // MARK: - Hero Card

    private var heroCard: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(categoryColor(from: event.category?.hexColor ?? "#888888"))
                        .frame(width: 8, height: 8)
                    Text(event.category?.name ?? "")
                        .font(.system(size: 10, weight: .medium))
                        .textCase(.uppercase)
                        .foregroundStyle(.white.opacity(0.6))
                }

                Text(event.name)
                    .font(.system(size: 22, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)

                Text(event.scheduledDate.formattedYMD())
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.5))
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 0) {
                Text(countdownLabel)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.white.opacity(0.4))
                Text("\(abs(daysLeft))")
                    .font(.system(size: 64, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                if daysLeft != 0 {
                    Text("days")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.4))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(24)
        .background {
            ZStack {
                Color(red: 0.078, green: 0.078, blue: 0.102)

                if let hex = event.category?.hexColor {
                    Circle()
                        .fill(categoryColor(from: hex))
                        .frame(width: 200, height: 200)
                        .blur(radius: 60)
                        .opacity(0.45)
                        .offset(x: 80, y: -30)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    // MARK: - Notification Card

    private var notificationCard: some View {
        let enabledRules = (event.template?.notificationRules ?? []).filter(\.isEnabled)

        return Group {
            if !enabledRules.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("通知")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Palette.inkFaint)
                        .textCase(.uppercase)

                    ForEach(enabledRules, id: \.id) { rule in
                        HStack(spacing: 10) {
                            Image(systemName: "bell.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(categoryColor(from: event.category?.hexColor ?? "#888888"))

                            VStack(alignment: .leading, spacing: 1) {
                                Text(rule.timing.label)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(Palette.ink)
                                if !rule.message.isEmpty {
                                    Text(rule.message)
                                        .font(.system(size: 12))
                                        .foregroundStyle(Palette.inkSoft)
                                }
                            }

                            Spacer()
                        }
                    }
                }
                .padding(16)
                .background(Palette.surface)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
            }
        }
    }

    // MARK: - Detail Card

    private var detailCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !event.memo.isEmpty {
                detailRow(label: "メモ") {
                    Text(event.memo)
                        .font(.system(size: 14))
                        .foregroundStyle(Palette.ink)
                }
            }

            if !event.urlString.isEmpty {
                detailRow(label: "URL") {
                    if let url = URL(string: event.urlString),
                       let scheme = url.scheme,
                       ["http", "https"].contains(scheme) {
                        Link(event.urlString, destination: url)
                            .font(.system(size: 14))
                            .lineLimit(1)
                    } else {
                        Text(event.urlString)
                            .font(.system(size: 14))
                            .foregroundStyle(Palette.ink)
                            .lineLimit(1)
                    }
                }
            }

            amountRow
        }
        .padding(16)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Palette.ink.opacity(0.06), radius: 12, x: 0, y: 4)
    }

    private var amountRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("金額")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Palette.inkFaint)
                .textCase(.uppercase)

            if showAmountEditor {
                HStack {
                    Text("¥")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.inkSoft)
                    TextField("0", text: $amountText)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .keyboardType(.numberPad)
                        .foregroundStyle(Palette.ink)
                    Button("保存") {
                        saveAmount()
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                }
            } else {
                Button {
                    amountText = event.amount.map { "\($0 as NSDecimalNumber)" } ?? ""
                    showAmountEditor = true
                } label: {
                    HStack(spacing: 6) {
                        if let amount = event.amount {
                            Text("¥\(amount as NSDecimalNumber)")
                                .font(.system(size: 22, weight: .bold, design: .rounded))
                                .foregroundStyle(Palette.ink)
                        } else {
                            Text("金額を入力")
                                .font(.system(size: 14))
                                .foregroundStyle(Palette.inkFaint)
                        }
                        Image(systemName: "pencil")
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.inkFaint)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func saveAmount() {
        if let value = Int(amountText), value > 0 {
            event.amount = Decimal(value)
        } else {
            event.amount = nil
        }
        try? modelContext.save()
        showAmountEditor = false
    }

    private func detailRow<Content: View>(label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Palette.inkFaint)
                .textCase(.uppercase)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Delete

    private func deleteEvent() {
        let isOneShot = event.template?.isOneShot ?? false
        let templateRef = event.template

        NotificationScheduler.shared.cancelNotifications(for: event)
        modelContext.delete(event)

        if isOneShot, let t = templateRef {
            let remaining = (t.events ?? []).filter { $0.id != event.id }
            if remaining.isEmpty {
                modelContext.delete(t)
            }
        }

        try? modelContext.save()
        dismiss()
    }

    // MARK: - Complete

    private func completeEvent() {
        NotificationScheduler.shared.cancelNotifications(for: event)
        event.status = .completed
        event.completedAt = .now
        try? modelContext.save()
    }

    private func completeAndDismiss(additionalWork: (() -> Void)? = nil) {
        completeEvent()
        additionalWork?()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            dismiss()
        }
    }

    // MARK: - Complete Button

    private var completeButton: some View {
        Button {
            showCompletionSheet = true
        } label: {
            Text("予定を終了する")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Palette.ink)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(.top, 8)
    }
}
