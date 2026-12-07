import SwiftUI
import PersonalFinancialKit

struct NudgesView: View {
    @State var model: NudgesModel
    @State private var scheduler = NudgeNotificationScheduler.shared
    @State private var showingGoalEditor = false
    @State private var resolvingSkipNudge: NudgeLog?
    @State private var skipAmountText = ""

    var body: some View {
        List {
            if let error = model.loadError {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                    Button("Try again") { Task { await model.load() } }
                }
            }

            if let error = model.actionError {
                Section {
                    ErrorBanner(message: error)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }

            if let notice = model.statusNotice {
                Section {
                    Label(notice, systemImage: "bell.badge.fill")
                        .font(.subheadline)
                        .foregroundStyle(Color.brand)
                }
            }

            if let dashboard = model.dashboard {
                // Top KPI grid: Rescued Cash + North Star Goal
                Section {
                    HStack(spacing: 12) {
                        kpiCard(
                            title: "Rescued cash",
                            value: dashboard.stats.rescuedCashTotal.money(dashboard.stats.currency),
                            subtitle: dashboard.stats.avoidedCount > 0
                                ? "\(dashboard.stats.avoidedCount) avoided · \(dashboard.stats.avoidanceRatePct)%"
                                : "From impulse leaks",
                            symbol: "banknote.fill",
                            accent: .brand
                        )
                        if let goal = dashboard.goal {
                            Button { showingGoalEditor = true } label: {
                                kpiCard(
                                    title: "Goal progress",
                                    value: "\(goal.progressPct)%",
                                    subtitle: goal.goalName,
                                    symbol: "target",
                                    accent: .brandSky
                                )
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button { showingGoalEditor = true } label: {
                                kpiCard(
                                    title: "North Star goal",
                                    value: "Set goal",
                                    subtitle: "Tap to configure",
                                    symbol: "plus.circle.fill",
                                    accent: .brandSky
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }

                if let goal = dashboard.goal {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(goal.goalName).font(.headline)
                                Spacer()
                                Text("\(goal.progressPct)%").font(.subheadline.weight(.semibold)).foregroundStyle(Color.brand)
                            }
                            ProgressView(value: Double(goal.progressPct), total: 100)
                                .tint(.brand)
                            HStack {
                                Text("\(goal.currentAmount.money(goal.currency)) of \(goal.targetAmount.money(goal.currency))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button("Edit") { showingGoalEditor = true }
                                    .font(.caption.weight(.semibold))
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                // Active predictive window + native notification scheduler status
                if let window = activeWindow(from: dashboard) {
                    Section("Peak vulnerability window") {
                        LabeledContent("Target day", value: window.criticalDay)
                        LabeledContent("Impulsive category", value: window.criticalCategory.label)
                        LabeledContent("Peak hour", value: String(format: "%02d:00", window.criticalHour))
                        LabeledContent("Vulnerability score", value: "\(Int((window.vulnerabilityScore * 100).rounded())) / 100")
                        LabeledContent("Est. savings / run", value: window.estimatedSaved.money(window.currency))
                    }

                    Section("Preventive alert") {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Trigger: \(window.triggerTime.displaySchedule) (30m prior)", systemImage: "alarm.fill")
                                .font(.subheadline.weight(.semibold))
                            Text("“\(window.message)”")
                                .font(.subheadline)
                                .italic()
                                .foregroundStyle(.secondary)
                            schedulerBadge(trigger: window.triggerTime, message: window.message)
                        }
                        .padding(.vertical, 4)
                    }

                    if let prediction = model.freshPrediction, prediction.topClusters.count > 1 {
                        Section("Top spending hotspots") {
                            ForEach(prediction.topClusters) { cluster in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("\(cluster.day) · \(String(format: "%02d:00", cluster.hour))")
                                            .font(.subheadline.weight(.medium))
                                        Text("\(cluster.category.label) · \(cluster.transactionCount) visits")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text(cluster.totalSpent.money(prediction.currency))
                                            .font(.subheadline.monospacedDigit())
                                        Text("Score \(Int((cluster.vulnerabilityScore * 100).rounded()))")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(.orange)
                                    }
                                }
                            }
                        }
                    }
                } else {
                    Section {
                        ContentUnavailableView {
                            Label("Predictive engine idle", systemImage: "sparkles")
                        } description: {
                            Text("Once you have at least 5 expenses logged in the last 90 days, tap below to detect your highest-risk spending window and arm a weekly nudge.")
                        }
                        .listRowBackground(Color.clear)
                    }
                }

                // Nudge check-in history
                if !dashboard.recentNudges.isEmpty {
                    Section("Nudge check-ins") {
                        ForEach(dashboard.recentNudges) { nudge in
                            nudgeRow(nudge)
                        }
                    }
                }
            } else if model.isLoading {
                Section {
                    HStack {
                        Spacer()
                        ProgressView("Loading behavioral nudges…")
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                }
            }
        }
        .insetGroupedList()
        .navigationTitle("Behavioral Nudges")
        .toolbar {
            ToolbarItem(placement: .trailingAction) {
                Button {
                    showingGoalEditor = true
                } label: {
                    Image(systemName: "target")
                }
                .accessibilityLabel("Goal and nudge settings")
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                Task { await model.runAnalysis() }
            } label: {
                if model.isAnalyzing {
                    HStack(spacing: 8) {
                        ProgressView().tint(.white)
                        Text("Analyzing spending patterns…")
                    }
                } else {
                    Label(
                        model.dashboard?.recentNudges.isEmpty == false
                            ? "Refresh analysis & arm alert"
                            : "Run behavioral analysis",
                        systemImage: "sparkles"
                    )
                }
            }
            .buttonStyle(BrandButtonStyle())
            .disabled(model.isAnalyzing)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .background(.bar)
        }
        .refreshable { await model.load() }
        .task { await model.load() }
        .sheet(isPresented: $showingGoalEditor) {
            GoalEditorSheet(
                model: model,
                existingGoal: model.dashboard?.goal,
                fallbackCurrency: model.dashboard?.stats.currency ?? "USD"
            )
        }
        .alert(
            "Confirm rescued cash",
            isPresented: Binding(
                get: { resolvingSkipNudge != nil },
                set: { if !$0 { resolvingSkipNudge = nil } }
            ),
            presenting: resolvingSkipNudge
        ) { nudge in
            TextField("Amount saved", text: $skipAmountText)
                .keyboard(.decimal)
            Button("Rescue cash") {
                let parsed = ExpenseDraft.parseAmount(skipAmountText)
                resolvingSkipNudge = nil
                Task {
                    await model.resolve(nudgeId: nudge.id, outcome: .avoided, actualSaved: parsed ?? nudge.estimatedSaved)
                }
            }
            Button("Cancel", role: .cancel) { resolvingSkipNudge = nil }
        } message: { nudge in
            Text("How much did you save by skipping this \(nudge.criticalCategory.label.lowercased()) run (\(nudge.currency))?")
        }
    }

    private struct ActiveWindow {
        let criticalDay: String
        let criticalCategory: ExpenseCategory
        let criticalHour: Int
        let vulnerabilityScore: Double
        let triggerTime: NudgeTriggerTime
        let message: String
        let estimatedSaved: Decimal
        let currency: String
    }

    private func activeWindow(from dashboard: NudgeDashboard) -> ActiveWindow? {
        if let p = model.freshPrediction {
            return ActiveWindow(
                criticalDay: p.criticalDay,
                criticalCategory: p.criticalCategory,
                criticalHour: p.averageCriticalHour,
                vulnerabilityScore: p.vulnerabilityScore,
                triggerTime: p.triggerTime,
                message: p.suggestedMessage,
                estimatedSaved: p.estimatedSavings,
                currency: p.currency
            )
        }
        if let latest = dashboard.recentNudges.first {
            return ActiveWindow(
                criticalDay: latest.criticalDay,
                criticalCategory: latest.criticalCategory,
                criticalHour: latest.criticalHour,
                vulnerabilityScore: latest.vulnerabilityScore,
                triggerTime: latest.triggerTime,
                message: latest.nudgeMessage,
                estimatedSaved: latest.estimatedSaved,
                currency: latest.currency
            )
        }
        return nil
    }

    private func kpiCard(title: String, value: String, subtitle: String, symbol: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title.uppercased())
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Image(systemName: symbol)
                    .font(.caption)
                    .foregroundStyle(accent)
            }
            Text(value)
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.secondarySystemBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    @ViewBuilder
    private func schedulerBadge(trigger: NudgeTriggerTime, message: String) -> some View {
        switch scheduler.status {
        case .armed(let schedule, let nextFire):
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.brand)
                if let nextFire {
                    Text("Live in notification scheduler · next \(nextFire.formatted(date: .abbreviated, time: .shortened))")
                } else {
                    Text("Live in notification scheduler (\(schedule))")
                }
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(Color.brand)
        case .permissionDenied:
            Label("Notifications disabled in system Settings", systemImage: "bell.slash.fill")
                .font(.caption)
                .foregroundStyle(.orange)
        case .notScheduled, .unknown:
            Button {
                Task {
                    await scheduler.scheduleWeeklyNudge(trigger: trigger, message: message)
                }
            } label: {
                Label("Arm weekly local alert", systemImage: "bell.badge.fill")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.bordered)
            .tint(.brand)
        }
    }

    @ViewBuilder
    private func nudgeRow(_ nudge: NudgeLog) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(nudge.criticalDay) \(String(format: "%02d:00", nudge.criticalHour)) · \(nudge.criticalCategory.label)")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                outcomePill(nudge)
            }
            Text(nudge.nudgeMessage)
                .font(.caption)
                .foregroundStyle(.secondary)

            if nudge.outcome == .pending {
                HStack(spacing: 8) {
                    Button {
                        skipAmountText = "\(nudge.estimatedSaved)"
                        resolvingSkipNudge = nudge
                    } label: {
                        Label("I skipped it!", systemImage: "checkmark.circle.fill")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.brand)
                    .disabled(model.resolvingId == nudge.id)

                    Button("Spent") {
                        Task { await model.resolve(nudgeId: nudge.id, outcome: .spent) }
                    }
                    .font(.caption)
                    .buttonStyle(.bordered)
                    .disabled(model.resolvingId == nudge.id)

                    Button("Dismiss") {
                        Task { await model.resolve(nudgeId: nudge.id, outcome: .dismissed) }
                    }
                    .font(.caption)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .disabled(model.resolvingId == nudge.id)
                }
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func outcomePill(_ nudge: NudgeLog) -> some View {
        switch nudge.outcome {
        case .pending:
            Text("Pending")
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(.orange.opacity(0.15), in: Capsule())
                .foregroundStyle(.orange)
        case .avoided:
            let saved = nudge.actualSaved ?? nudge.estimatedSaved
            Text("+\(saved.money(nudge.currency))")
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(Color.brand.opacity(0.15), in: Capsule())
                .foregroundStyle(Color.brand)
        case .spent:
            Text("Spent")
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(.red.opacity(0.12), in: Capsule())
                .foregroundStyle(.red)
        case .dismissed:
            Text("Dismissed")
                .font(.caption2.weight(.medium))
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(.secondary.opacity(0.15), in: Capsule())
                .foregroundStyle(.secondary)
        }
    }
}
