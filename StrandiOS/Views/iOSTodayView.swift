import SwiftUI
import StrandDesign
import WhoopStore

// MARK: - iOS Home Dashboard

struct iOSTodayView: View {
    @EnvironmentObject var repo: Repository
    @EnvironmentObject var model: AppModel

    @State private var sparks: [String: [Double]] = [:]
    @State private var workouts: [WorkoutRow] = []
    @State private var appleDays: [AppleDaily] = []
    @State private var showWorkoutsSheet = false
    @State private var showActivityRecorder = false
    @State private var selectedDay: String = Repository.localDayKey(Date())
    @AppStorage("goal.steps") private var stepsGoal: Int = 10000
    @AppStorage("goal.calories") private var caloriesGoal: Double = 500
    @State private var showGoalEditor = false
    // Tappable metric detail sheets
    @State private var detailMetric: MetricDetail? = nil

    // MARK: - Derived state

    private var selectedMetric: DailyMetric? {
        repo.days.last(where: { $0.day == selectedDay })
    }

    private var isToday: Bool {
        selectedDay == Repository.localDayKey(Date())
    }

    private var canGoBack: Bool {
        guard let first = repo.days.first else { return false }
        return selectedDay > first.day
    }

    private var canGoForward: Bool {
        selectedDay < Repository.localDayKey(Date())
    }

    private func stepDay(by offset: Int) {
        let cal = Calendar.current
        guard let date = Repository.date(fromDayKey: selectedDay),
              let stepped = cal.date(byAdding: .day, value: offset, to: date)
        else { return }
        let newKey = Repository.localDayKey(stepped)
        if newKey <= Repository.localDayKey(Date()) {
            selectedDay = newKey
        }
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HealthAlertBanner()
                    scoresCard
                    liveCard
                    activityCard
                    goalsCard
                    additionalMetricsCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(StrandPalette.surfaceBase.ignoresSafeArea())
            .navigationTitle("BOOP")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    ConnectionStatusPill()
                }
            }
        }
        .task(id: selectedDay) { await loadWorkouts() }
        .task(id: repo.days.count) { await loadAll() }
        // Refresh Apple Health steps/calories every 5 minutes while the view is visible
        .onReceive(Timer.publish(every: 300, on: .main, in: .common).autoconnect()) { _ in
            Task { appleDays = await repo.appleDailyRows() }
        }
        .sheet(isPresented: $showWorkoutsSheet) {
            WorkoutsView()
                .environmentObject(repo)
                .environmentObject(model)
                .environmentObject(model.live)
        }
        .sheet(isPresented: $showActivityRecorder) {
            ActivityRecorderSheet()
                .environmentObject(repo)
                .environmentObject(model)
                .environmentObject(model.live)
        }
        .sheet(item: $detailMetric) { metric in
            MetricDetailSheet(metric: metric)
                .environmentObject(repo)
                .environmentObject(model)
                .environmentObject(model.live)
        }
    }

    // MARK: - Card 1: Scores + Date Nav

    private var scoresCard: some View {
        iOSCard(overline: nil) {
            VStack(spacing: 14) {
                // Date navigation header
                HStack(spacing: 0) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) { stepDay(by: -1) }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(canGoBack ? StrandPalette.textSecondary : StrandPalette.textTertiary.opacity(0.3))
                            .frame(width: 36, height: 36)
                    }
                    .disabled(!canGoBack)
                    .buttonStyle(.plain)

                    Spacer()

                    VStack(spacing: 2) {
                        Text(isToday ? "Today" : dayLabel(selectedDay))
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(StrandPalette.textPrimary)
                        Text(formattedDate(selectedDay))
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textTertiary)
                    }

                    Spacer()

                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) { stepDay(by: 1) }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(canGoForward ? StrandPalette.textSecondary : StrandPalette.textTertiary.opacity(0.3))
                            .frame(width: 36, height: 36)
                    }
                    .disabled(!canGoForward)
                    .buttonStyle(.plain)
                }

                Divider().overlay(StrandPalette.hairline)

                let d = selectedMetric
                HStack(spacing: 0) {
                    Button { detailMetric = .strain(d) } label: {
                        iOSScoreRing(
                            label: "Strain",
                            value: d?.strain.map { String(format: "%.1f", $0) } ?? "—",
                            unit: "of 21",
                            fraction: min((d?.strain ?? 0) / 21.0, 1.0),
                            color: StrandPalette.strainColor(d?.strain ?? 0)
                        )
                    }
                    .buttonStyle(.plain)
                    Button { detailMetric = .sleep(d) } label: {
                        iOSScoreRing(
                            label: "Sleep",
                            value: sleepHoursString(d?.totalSleepMin),
                            unit: "sleep",
                            fraction: min((d?.totalSleepMin ?? 0) / 480.0, 1.0),
                            color: StrandPalette.metricPurple
                        )
                    }
                    .buttonStyle(.plain)
                    Button { detailMetric = .recovery(d) } label: {
                        iOSScoreRing(
                            label: "Recovery",
                            value: d?.recovery.map { "\(Int($0.rounded()))%" } ?? "—",
                            unit: StrandPalette.recoveryState(d?.recovery ?? 0).lowercased(),
                            fraction: (d?.recovery ?? 0) / 100.0,
                            color: StrandPalette.recoveryColor(d?.recovery ?? 50)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Card 2: Live Metrics

    private var liveCard: some View {
        iOSCard(overline: "LIVE METRICS") {
            LiveMetricsCard(onTapMetric: { metric in detailMetric = metric })
        }
    }

    // MARK: - Card 3: Activity

    @ViewBuilder
    private var activityCard: some View {
        let todayKey = Repository.localDayKey(Date())
        let todayWorkouts = workouts.filter { w in
            Repository.localDayKey(Date(timeIntervalSince1970: TimeInterval(w.startTs))) == todayKey
        }
        let recentWorkouts = Array(workouts.prefix(3))
        let displayWorkouts = todayWorkouts.isEmpty ? recentWorkouts : todayWorkouts
        let overline = todayWorkouts.isEmpty ? "RECENT ACTIVITY" : "TODAY'S ACTIVITY"

        iOSCard(overline: overline) {
            VStack(alignment: .leading, spacing: 12) {
                if displayWorkouts.isEmpty {
                    DataPendingNote(
                        title: "No activity yet",
                        message: "Workouts will appear here once recorded or imported."
                    )
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(displayWorkouts.enumerated()), id: \.offset) { idx, w in
                            if idx > 0 {
                                Divider().overlay(StrandPalette.hairline).padding(.vertical, 8)
                            }
                            workoutRow(w)
                        }
                    }
                }
                HStack(spacing: 10) {
                    Button {
                        showActivityRecorder = true
                    } label: {
                        Label("Start Activity", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                            .foregroundStyle(.black)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(StrandPalette.accent)

                    Button {
                        showWorkoutsSheet = true
                    } label: {
                        Label("History", systemImage: "list.bullet")
                            .foregroundStyle(StrandPalette.accent)
                    }
                    .buttonStyle(.bordered)
                    .tint(StrandPalette.accent)
                }
            }
        }
    }

    @ViewBuilder
    private func workoutRow(_ w: WorkoutRow) -> some View {
        HStack(spacing: 10) {
            Image(systemName: sportIcon(w.sport))
                .foregroundStyle(StrandPalette.accent)
                .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(w.sport.capitalized)
                    .font(StrandFont.body)
                    .foregroundStyle(StrandPalette.textPrimary)
                if let avgHr = w.avgHr {
                    Text("\(avgHr) bpm avg")
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(workoutDuration(w))
                    .font(StrandFont.captionNumber)
                    .foregroundStyle(StrandPalette.textSecondary)
                if let strain = w.strain {
                    Text(String(format: "%.1f", strain))
                        .font(StrandFont.captionNumber)
                        .foregroundStyle(StrandPalette.strainColor(strain))
                }
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: - Card 4: Daily Goals

    @ViewBuilder
    private var goalsCard: some View {
        let d = appleDays.first(where: { $0.day == selectedDay })
        let steps = d?.steps ?? 0
        let calories = d?.activeKcal ?? 0
        let stepsFrac = min(Double(steps) / Double(stepsGoal), 1.0)
        let calFrac = min(calories / caloriesGoal, 1.0)

        iOSCard(overline: "DAILY GOALS") {
            VStack(spacing: 14) {
                HStack {
                    Text("Goals").font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
                    Spacer()
                    Button("Edit") { showGoalEditor = true }
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(StrandPalette.accent)
                }

                goalRow(
                    icon: "figure.walk",
                    label: "Steps",
                    value: steps > 0 ? "\(steps.formatted())" : "—",
                    goal: "\(stepsGoal.formatted())",
                    fraction: stepsFrac,
                    color: StrandPalette.metricCyan
                )

                goalRow(
                    icon: "flame.fill",
                    label: "Active Cal",
                    value: calories > 0 ? "\(Int(calories.rounded())) kcal" : "—",
                    goal: "\(Int(caloriesGoal)) kcal",
                    fraction: calFrac,
                    color: StrandPalette.metricAmber
                )

                if steps == 0 && calories == 0 {
                    Text("Steps and active calories come from your iPhone or Apple Watch via Apple Health — the WHOOP strap does not have a step counter. Import Apple Health data in More → Apple Health to populate these.")
                        .font(StrandFont.footnote)
                        .foregroundStyle(StrandPalette.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .sheet(isPresented: $showGoalEditor) {
            GoalEditorSheet(stepsGoal: $stepsGoal, caloriesGoal: $caloriesGoal)
        }
    }

    @ViewBuilder
    private func goalRow(icon: String, label: String, value: String, goal: String, fraction: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(label, systemImage: icon)
                    .font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
                Spacer()
                Text(value)
                    .font(StrandFont.captionNumber).foregroundStyle(color)
                Text("/ \(goal)")
                    .font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4).fill(color.opacity(0.15))
                    RoundedRectangle(cornerRadius: 4)
                        .fill(color)
                        .frame(width: geo.size.width * CGFloat(fraction))
                        .animation(.easeOut(duration: 0.4), value: fraction)
                }
            }
            .frame(height: 6)
        }
    }

    // MARK: - Card 5: Additional Metrics

    @ViewBuilder
    private var additionalMetricsCard: some View {
        let d = selectedMetric
        iOSCard(overline: "ADDITIONAL METRICS") {
            VStack(spacing: 12) {
                // Row 1: VO2 Max + Weight
                HStack(spacing: 12) {
                    metricTile(
                        label: "VO2 MAX",
                        value: sparks["vo2max"]?.last.map { String(format: "%.1f", $0) } ?? "—",
                        unit: "ml/kg/min",
                        color: StrandPalette.metricCyan
                    )
                    weightTile
                }

                // Row 2: RHR + SpO2
                HStack(spacing: 12) {
                    metricTile(
                        label: "RHR",
                        value: d?.restingHr.map { "\($0)" } ?? "—",
                        unit: "bpm resting",
                        color: StrandPalette.metricRose
                    )
                    metricTile(
                        label: "SPO2",
                        value: d?.spo2Pct.map { String(format: "%.1f%%", $0) } ?? "—",
                        unit: "mean sleep",
                        color: StrandPalette.metricCyan
                    )
                }

                // Row 3: Resp Rate + Skin Temp
                HStack(spacing: 12) {
                    metricTile(
                        label: "RESP RATE",
                        value: d?.respRateBpm.map { String(format: "%.1f", $0) } ?? "—",
                        unit: "brpm sleep",
                        color: StrandPalette.metricPurple
                    )
                    metricTile(
                        label: "SKIN TEMP",
                        value: d?.skinTempDevC.map { (($0 >= 0) ? "+" : "") + String(format: "%.1f°C", $0) } ?? "—",
                        unit: "vs baseline",
                        color: StrandPalette.metricAmber
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var weightTile: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("WEIGHT")
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(StrandPalette.textTertiary)
            if let weight = sparks["weight"]?.last {
                Text(String(format: "%.1f kg", weight))
                    .font(StrandFont.title1)
                    .foregroundStyle(StrandPalette.metricAmber)
                let vals = sparks["weight"] ?? []
                if vals.count > 1 {
                    Sparkline(
                        values: vals,
                        gradient: Gradient(colors: [StrandPalette.metricAmber.opacity(0.5),
                                                    StrandPalette.metricAmber]),
                        showsHover: false
                    )
                    .frame(height: 24)
                }
            } else {
                Text("—")
                    .font(StrandFont.title1)
                    .foregroundStyle(StrandPalette.textTertiary)
                Text("kg")
                    .font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(StrandPalette.surfaceBase, in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private func metricTile(label: String, value: String, unit: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(StrandPalette.textTertiary)
            Text(value)
                .font(StrandFont.title1)
                .foregroundStyle(color)
            Text(unit)
                .font(StrandFont.caption)
                .foregroundStyle(StrandPalette.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(StrandPalette.surfaceBase, in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Loading

    private func loadAll() async {
        sparks["weight"] = await sparkValues("weight", source: "apple-health", window: 90)
        sparks["vo2max"] = await sparkValues("vo2max", source: "apple-health", window: 365)
        appleDays = await repo.appleDailyRows()
    }

    private func loadWorkouts() async {
        workouts = await repo.workoutRows()
    }

    private func sparkValues(_ key: String, source: String, window: Int) async -> [Double] {
        let all = await repo.series(key: key, source: source)
        guard !all.isEmpty else { return [] }
        let cutoff = Repository.localDayKey(
            Calendar.current.date(byAdding: .day, value: -(window - 1), to: Date()) ?? Date()
        )
        return all.filter { $0.day >= cutoff }.map { $0.value }
    }

    // MARK: - Formatting helpers

    private func sleepHoursString(_ minutes: Double?) -> String {
        guard let m = minutes else { return "—" }
        let h = Int(m) / 60; let mm = Int(m) % 60
        return "\(h)h \(mm)m"
    }

    private func workoutDuration(_ w: WorkoutRow) -> String {
        let secs = w.durationS ?? Double(max(w.endTs - w.startTs, 0))
        let mins = Int((secs / 60).rounded())
        if mins >= 60 { return "\(mins / 60)h \(mins % 60)m" }
        return "\(mins)m"
    }

    private func formattedDate(_ key: String) -> String {
        guard let date = Repository.date(fromDayKey: key) else { return key }
        let f = DateFormatter()
        f.dateFormat = "MMM d, yyyy"
        return f.string(from: date)
    }

    private func dayLabel(_ key: String) -> String {
        guard let date = Repository.date(fromDayKey: key) else { return key }
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
        if Calendar.current.isDate(date, inSameDayAs: yesterday) { return "Yesterday" }
        let f = DateFormatter(); f.dateFormat = "EEEE"
        return f.string(from: date)
    }

    private func sportIcon(_ sport: String) -> String {
        let s = sport.lowercased()
        if s.contains("run") || s.contains("walk") { return "figure.run" }
        if s.contains("cycl") || s.contains("bike") || s.contains("rid") { return "figure.outdoor.cycle" }
        if s.contains("swim") { return "figure.pool.swim" }
        if s.contains("yoga") || s.contains("stretch") { return "figure.yoga" }
        if s.contains("lift") || s.contains("strength") || s.contains("gym") { return "dumbbell" }
        if s.contains("hike") { return "figure.hiking" }
        return "figure.run"
    }
}

// MARK: - Card builder

private func iOSCard<C: View>(overline: String?, @ViewBuilder content: () -> C) -> some View {
    VStack(alignment: .leading, spacing: 12) {
        if let overline {
            Text(overline)
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(StrandPalette.textTertiary)
        }
        content()
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(StrandPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    .overlay(
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(StrandPalette.hairline, lineWidth: 1)
    )
}

// MARK: - Score Ring

private struct iOSScoreRing: View {
    let label: String
    let value: String
    let unit: String
    let fraction: Double
    let color: Color

    private let diameter: CGFloat = 76
    private let strokeWidth: CGFloat = 6

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .stroke(color.opacity(0.15), lineWidth: strokeWidth)
                    .frame(width: diameter, height: diameter)
                Circle()
                    .trim(from: 0, to: CGFloat(max(0, min(fraction, 1.0))))
                    .stroke(color, style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round))
                    .frame(width: diameter, height: diameter)
                    .rotationEffect(.degrees(-90))
                Text(value)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(StrandPalette.textPrimary)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }
            VStack(spacing: 2) {
                Text(label)
                    .font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textSecondary)
                Text(unit)
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Live Metrics Card (isolated)

private struct LiveMetricsCard: View {
    @EnvironmentObject var live: LiveState
    @EnvironmentObject var repo: Repository
    @EnvironmentObject var model: AppModel
    var onTapMetric: ((MetricDetail) -> Void)? = nil

    var body: some View {
        HStack(spacing: 0) {
            Button { onTapMetric?(.heartRate(model.bpm)) } label: {
                iOSScoreRing(
                    label: "Heart Rate",
                    value: model.bpm.map { "\($0)" } ?? "—",
                    unit: "bpm",
                    fraction: min(Double(model.bpm ?? 0) / 200.0, 1.0),
                    color: StrandPalette.metricRose
                )
            }
            .buttonStyle(.plain)
            let stress = computeStress()
            Button { onTapMetric?(.stress(stress.label, stress.rmssd, repo.today?.avgHrv)) } label: {
                iOSScoreRing(
                    label: "Stress",
                    value: stress.label,
                    unit: "stress",
                    fraction: stress.fraction,
                    color: stress.color
                )
            }
            .buttonStyle(.plain)
            Button { onTapMetric?(.hrv(repo.today?.avgHrv)) } label: {
                iOSScoreRing(
                    label: "HRV",
                    value: repo.today?.avgHrv.map { "\(Int($0.rounded()))" } ?? "—",
                    unit: "ms HRV",
                    fraction: min((repo.today?.avgHrv ?? 0) / 120.0, 1.0),
                    color: StrandPalette.metricPurple
                )
            }
            .buttonStyle(.plain)
        }
    }

    private func computeStress() -> (label: String, color: Color, fraction: Double, rmssd: Double?) {
        let rrs = live.rr.filter { $0 > 300 && $0 < 2000 }
        guard rrs.count >= 5 else { return ("—", StrandPalette.textTertiary, 0.0, nil) }
        let rmssd = AppModel.rmssd(rrs)
        let baseline = repo.today?.avgHrv ?? 60
        let ratio = baseline > 0 ? rmssd / baseline : 0
        if ratio >= 0.85 { return ("Low",  StrandPalette.statusPositive, 0.2, rmssd) }
        if ratio >= 0.60 { return ("Mod.", StrandPalette.statusWarning,  0.55, rmssd) }
        return ("High", StrandPalette.statusCritical, 0.9, rmssd)
    }
}

// MARK: - Connection Status Pill (tappable → strap detail sheet)

private struct ConnectionStatusPill: View {
    @EnvironmentObject var live: LiveState
    @EnvironmentObject var model: AppModel
    @State private var showDetail = false

    var body: some View {
        Button { showDetail = true } label: {
            HStack(spacing: 5) {
                Circle()
                    .fill(pillColor)
                    .frame(width: 7, height: 7)
                Text(pillText)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(StrandPalette.textPrimary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(StrandPalette.surfaceRaised, in: Capsule())
            .overlay(Capsule().strokeBorder(StrandPalette.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showDetail) {
            iOSStrapDetailView()
                .environmentObject(live)
                .environmentObject(model)
        }
    }

    private var pillColor: Color {
        live.bonded ? StrandPalette.statusPositive
            : live.connected ? StrandPalette.statusWarning
            : StrandPalette.statusCritical
    }

    private var pillText: String {
        live.bonded ? "Connected" : live.connected ? "Connecting" : "Disconnected"
    }
}

// MARK: - Goal Editor Sheet

private struct GoalEditorSheet: View {
    @Binding var stepsGoal: Int
    @Binding var caloriesGoal: Double
    @Environment(\.dismiss) private var dismiss

    @State private var stepsText: String = ""
    @State private var calText: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Step Goal") {
                    TextField("Steps", text: $stepsText)
                        .keyboardType(.numberPad)
                }
                Section("Active Calorie Goal") {
                    TextField("kcal", text: $calText)
                        .keyboardType(.decimalPad)
                }
            }
            .scrollContentBackground(.hidden)
            .background(StrandPalette.surfaceBase.ignoresSafeArea())
            .navigationTitle("Edit Goals")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }.foregroundStyle(StrandPalette.textSecondary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        if let v = Int(stepsText), v > 0 { stepsGoal = v }
                        if let v = Double(calText), v > 0 { caloriesGoal = v }
                        dismiss()
                    }
                    .foregroundStyle(StrandPalette.accent)
                }
            }
        }
        .onAppear {
            stepsText = "\(stepsGoal)"
            calText = "\(Int(caloriesGoal))"
        }
    }
}

// MARK: - Metric Detail Model

enum MetricDetail: Identifiable {
    case recovery(DailyMetric?)
    case strain(DailyMetric?)
    case sleep(DailyMetric?)
    case heartRate(Int?)
    case stress(String, Double?, Double?)   // label, rmssd, baseline
    case hrv(Double?)

    var id: String {
        switch self {
        case .recovery:  return "recovery"
        case .strain:    return "strain"
        case .sleep:     return "sleep"
        case .heartRate: return "heartRate"
        case .stress:    return "stress"
        case .hrv:       return "hrv"
        }
    }

    var title: String {
        switch self {
        case .recovery:  return "Recovery"
        case .strain:    return "Day Strain"
        case .sleep:     return "Sleep"
        case .heartRate: return "Heart Rate"
        case .stress:    return "Stress"
        case .hrv:       return "HRV"
        }
    }

    var icon: String {
        switch self {
        case .recovery:  return "arrow.clockwise.heart.fill"
        case .strain:    return "bolt.heart.fill"
        case .sleep:     return "moon.stars.fill"
        case .heartRate: return "heart.fill"
        case .stress:    return "waveform.path.ecg"
        case .hrv:       return "waveform"
        }
    }

    var accentColor: Color {
        switch self {
        case .recovery:  return StrandPalette.accent
        case .strain:    return StrandPalette.strain066
        case .sleep:     return StrandPalette.metricPurple
        case .heartRate: return StrandPalette.metricRose
        case .stress:    return StrandPalette.statusWarning
        case .hrv:       return StrandPalette.metricPurple
        }
    }

    var explanation: String {
        switch self {
        case .recovery:
            return "Recovery (0–100%) reflects how ready your body is to take on physical strain. It's computed from your overnight HRV, resting heart rate, and sleep quality. Green (≥67%) means go hard. Yellow (34–66%) means be smart. Red (<34%) means prioritise rest."
        case .strain:
            return "Day Strain (0–21) measures cumulative cardiovascular load throughout the day. It's based on your heart rate zone distribution. A strain of 14–17 is high; 10–13 is medium; under 10 is light. Matching strain to recovery keeps you in a positive adaptation cycle."
        case .sleep:
            return "Sleep tracks total time asleep, broken into light, deep, REM, and awake stages. Deep sleep drives physical recovery; REM sleep consolidates memory and emotional regulation. Aim for ≥15% deep and ≥20% REM of your total sleep time."
        case .heartRate:
            return "Live heart rate from your WHOOP strap via Bluetooth. Measured continuously by the optical sensor on the back of the device. The displayed value is a 10-second median to filter out single-beat spikes."
        case .stress:
            return "Stress level is computed from your live heart rate variability (RMSSD from R-R intervals). When RMSSD drops well below your personal baseline, the nervous system is under load — this correlates with physiological stress regardless of cause (training, work, poor sleep)."
        case .hrv:
            return "Heart Rate Variability (HRV) measures the variation in time between consecutive heartbeats in milliseconds. Higher HRV indicates a well-recovered, adaptable autonomic nervous system. WHOOP measures HRV overnight during slow-wave sleep for the most stable reading."
        }
    }
}

// MARK: - Metric Detail Sheet

private struct MetricDetailSheet: View {
    let metric: MetricDetail
    @EnvironmentObject var repo: Repository
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var live: LiveState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    heroSection
                    Divider().overlay(StrandPalette.hairline)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("WHAT IT MEANS")
                            .font(.system(size: 10, weight: .semibold)).tracking(0.8)
                            .foregroundStyle(StrandPalette.textTertiary)
                        Text(metric.explanation)
                            .font(StrandFont.body)
                            .foregroundStyle(StrandPalette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    extraSection
                }
                .padding(20)
            }
            .background(StrandPalette.surfaceBase.ignoresSafeArea())
            .navigationTitle(metric.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.foregroundStyle(StrandPalette.accent)
                }
            }
        }
    }

    @ViewBuilder
    private var heroSection: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle().fill(metric.accentColor.opacity(0.15)).frame(width: 64, height: 64)
                Image(systemName: metric.icon)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(metric.accentColor)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(heroValue)
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(metric.accentColor)
                Text(heroSubtitle)
                    .font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
            }
        }
    }

    @ViewBuilder
    private var extraSection: some View {
        switch metric {
        case .recovery(let d):
            if let d {
                metricRow("HRV",        d.avgHrv.map { "\(Int($0.rounded())) ms" } ?? "—")
                metricRow("Resting HR", d.restingHr.map { "\($0) bpm" } ?? "—")
                metricRow("Sleep",      d.totalSleepMin.map { sleepStr($0) } ?? "—")
            }
        case .strain(let d):
            if let d {
                metricRow("Strain",         d.strain.map { String(format: "%.1f / 21", $0) } ?? "—")
                metricRow("Workouts today", d.exerciseCount.map { "\($0)" } ?? "—")
            }
        case .sleep(let d):
            if let d {
                metricRow("Total sleep", d.totalSleepMin.map { sleepStr($0) } ?? "—")
                metricRow("Deep",        d.deepMin.map { sleepStr($0) } ?? "—")
                metricRow("REM",         d.remMin.map { sleepStr($0) } ?? "—")
                metricRow("Light",       d.lightMin.map { sleepStr($0) } ?? "—")
                metricRow("Efficiency",  d.efficiency.map { "\(Int($0.rounded()))%" } ?? "—")
            }
        case .heartRate:
            metricRow("Current", model.bpm.map { "\($0) bpm" } ?? "—")
            metricRow("Zone",    model.bpm.map { hrZone($0) } ?? "—")
        case .stress(let label, let rmssd, let baseline):
            metricRow("Status", label)
            if let rmssd    { metricRow("Live RMSSD",        String(format: "%.1f ms", rmssd)) }
            if let bl = baseline { metricRow("Baseline HRV", "\(Int(bl.rounded())) ms") }
            if live.rr.count < 5 {
                Text("Connect your WHOOP strap and wait a few seconds for R-R intervals to stream in.")
                    .font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .hrv(let v):
            metricRow("Last night HRV", v.map { "\(Int($0.rounded())) ms" } ?? "—")
            metricRow("Source",         "WHOOP overnight measurement")
        }
    }

    @ViewBuilder
    private func metricRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(StrandFont.body).foregroundStyle(StrandPalette.textSecondary)
            Spacer()
            Text(value).font(StrandFont.captionNumber).foregroundStyle(StrandPalette.textPrimary)
        }
        .padding(.vertical, 4)
    }

    private var heroValue: String {
        switch metric {
        case .recovery(let d):  return d?.recovery.map { "\(Int($0.rounded()))%" } ?? "—"
        case .strain(let d):    return d?.strain.map { String(format: "%.1f", $0) } ?? "—"
        case .sleep(let d):     return d?.totalSleepMin.map { sleepStr($0) } ?? "—"
        case .heartRate(let v): return v.map { "\($0) bpm" } ?? "—"
        case .stress(let l, _, _): return l
        case .hrv(let v):       return v.map { "\(Int($0.rounded())) ms" } ?? "—"
        }
    }

    private var heroSubtitle: String {
        switch metric {
        case .recovery(let d): return d?.recovery.map { StrandPalette.recoveryState($0).capitalized } ?? "No data"
        case .strain(let d):   return d?.strain != nil ? "of 21" : "No data"
        case .sleep(let d):    return d?.efficiency.map { String(format: "%.0f%% efficiency", $0) } ?? "Last night"
        case .heartRate:       return "live"
        case .stress(_, let rmssd, _): return rmssd != nil ? "from live R-R" : "Need live R-R data"
        case .hrv:             return "overnight mean"
        }
    }

    private func sleepStr(_ mins: Double) -> String {
        let m = max(0, Int(mins.rounded()))
        return m >= 60 ? "\(m/60)h \(m%60)m" : "\(m)m"
    }

    private func hrZone(_ bpm: Int) -> String {
        switch bpm {
        case ..<100: return "Zone 1 — Rest/Recovery"
        case ..<120: return "Zone 2 — Aerobic Base"
        case ..<140: return "Zone 3 — Tempo"
        case ..<160: return "Zone 4 — Threshold"
        default:     return "Zone 5 — Max Effort"
        }
    }
}

// MARK: - Activity Recorder Sheet

struct ActivityRecorderSheet: View {
    @EnvironmentObject var repo: Repository
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var live: LiveState
    @Environment(\.dismiss) private var dismiss

    private let sports = ["Running", "Walking", "Cycling", "Strength Training",
                          "HIIT", "Yoga", "Swimming", "Tennis", "Basketball", "Other"]

    @State private var sport: String = "Running"
    @State private var isRecording = false
    @State private var startDate: Date?
    @State private var elapsed: TimeInterval = 0
    @State private var ticker: Timer?
    @State private var hrSamples: [Int] = []

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if isRecording { recordingView } else { setupView }
            }
            .background(StrandPalette.surfaceBase.ignoresSafeArea())
            .navigationTitle(isRecording ? sport : "New Activity")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !isRecording {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Cancel") { dismiss() }.foregroundStyle(StrandPalette.textSecondary)
                    }
                }
            }
        }
        .onReceive(model.$bpm) { bpm in
            guard isRecording, let bpm else { return }
            hrSamples.append(bpm)
            if hrSamples.count > 3600 { hrSamples.removeFirst(hrSamples.count - 3600) }
        }
        .onDisappear { stopTicker() }
    }

    private var setupView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("ACTIVITY TYPE")
                        .font(.system(size: 10, weight: .semibold)).tracking(0.8)
                        .foregroundStyle(StrandPalette.textTertiary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], spacing: 10) {
                        ForEach(sports, id: \.self) { s in
                            Button { sport = s } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: sportIcon(s))
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(sport == s ? .black : StrandPalette.accent)
                                    Text(s)
                                        .font(StrandFont.body)
                                        .foregroundStyle(sport == s ? .black : StrandPalette.textPrimary)
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 12).padding(.vertical, 10)
                                .background(sport == s ? StrandPalette.accent : StrandPalette.surfaceRaised,
                                            in: RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if !live.bonded {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(StrandPalette.statusWarning)
                        Text("Connect your WHOOP strap for live heart rate during the workout.")
                            .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                    }
                    .padding(12)
                    .background(StrandPalette.statusWarning.opacity(0.1),
                                in: RoundedRectangle(cornerRadius: 10))
                }

                Button { beginActivity() } label: {
                    Label("Start \(sport)", systemImage: "play.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(maxWidth: .infinity).foregroundStyle(.black).padding(.vertical, 14)
                }
                .background(StrandPalette.accent, in: RoundedRectangle(cornerRadius: 12))
                .buttonStyle(.plain)
            }
            .padding(20)
        }
    }

    private var recordingView: some View {
        VStack(spacing: 32) {
            Spacer()
            VStack(spacing: 6) {
                Text(elapsedString)
                    .font(.system(size: 64, weight: .semibold, design: .monospaced))
                    .foregroundStyle(StrandPalette.textPrimary).monospacedDigit()
                Text(sport).font(StrandFont.subhead).foregroundStyle(StrandPalette.textTertiary)
            }
            HStack(spacing: 0) {
                liveCell("heart.fill",  model.bpm.map { "\($0)" } ?? "—",   "bpm",    StrandPalette.metricRose)
                liveCell("flame.fill",  estimatedKcalString,                "kcal",   StrandPalette.metricAmber)
                liveCell("waveform",    avgHrString,                         "avg HR", StrandPalette.metricPurple)
            }
            .padding(.horizontal, 20)
            Spacer()
            Button { finishActivity() } label: {
                Label("Stop & Save", systemImage: "stop.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(maxWidth: .infinity).foregroundStyle(.white).padding(.vertical, 14)
            }
            .background(StrandPalette.metricRose, in: RoundedRectangle(cornerRadius: 12))
            .buttonStyle(.plain)
            .padding(.horizontal, 20).padding(.bottom, 32)
        }
    }

    @ViewBuilder
    private func liveCell(_ icon: String, _ value: String, _ unit: String, _ color: Color) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 14, weight: .medium)).foregroundStyle(color)
            Text(value).font(.system(size: 28, weight: .bold, design: .rounded)).foregroundStyle(StrandPalette.textPrimary)
            Text(unit).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
        }
        .frame(maxWidth: .infinity)
    }

    private func beginActivity() {
        startDate = Date(); elapsed = 0; hrSamples = []; isRecording = true
        model.startRealtimeHR()
        ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            elapsed = Date().timeIntervalSince(startDate ?? Date())
        }
    }

    private func finishActivity() {
        stopTicker(); model.stopRealtimeHR()
        guard let start = startDate else { dismiss(); return }
        let end = Date()
        let durationS = end.timeIntervalSince(start)
        let avgHr = hrSamples.isEmpty ? nil : Int((hrSamples.map(Double.init).reduce(0,+) / Double(hrSamples.count)).rounded())
        let maxHr = hrSamples.max()
        let kcal  = estimatedKcal(durationS: durationS, avgHr: avgHr)
        let row = WorkoutRow(
            startTs: Int(start.timeIntervalSince1970), endTs: Int(end.timeIntervalSince1970),
            sport: sport, source: "noop-recorded",
            durationS: durationS, energyKcal: kcal,
            avgHr: avgHr, maxHr: maxHr,
            strain: nil, distanceM: nil, zonesJSON: nil, notes: nil)
        Task { await repo.saveWorkout(row); await repo.refresh() }
        isRecording = false
        dismiss()
    }

    private func stopTicker() { ticker?.invalidate(); ticker = nil }

    /// HR-based calorie estimate (Keytel et al. formula, defaults 75kg / 30y when profile unavailable).
    private func estimatedKcal(durationS: TimeInterval, avgHr: Int?) -> Double? {
        guard let hr = avgHr else { return nil }
        let mins = durationS / 60; let w = 75.0; let a = 30.0
        let kcalPerMin = (0.6309 * Double(hr) + 0.1988 * w + 0.2017 * a - 55.0969) / 4.184
        return max(0, kcalPerMin * mins)
    }

    private var elapsedString: String {
        let t = Int(elapsed); let h = t/3600; let m = (t%3600)/60; let s = t%60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }

    private var estimatedKcalString: String {
        guard !hrSamples.isEmpty else { return "—" }
        let avg = Int((hrSamples.map(Double.init).reduce(0,+)/Double(hrSamples.count)).rounded())
        return estimatedKcal(durationS: elapsed, avgHr: avg).map { "\(Int($0.rounded()))" } ?? "—"
    }

    private var avgHrString: String {
        guard !hrSamples.isEmpty else { return "—" }
        return "\(Int((hrSamples.map(Double.init).reduce(0,+)/Double(hrSamples.count)).rounded()))"
    }

    private func sportIcon(_ s: String) -> String {
        let l = s.lowercased()
        if l.contains("run") { return "figure.run" }
        if l.contains("walk") { return "figure.walk" }
        if l.contains("cycl") { return "figure.outdoor.cycle" }
        if l.contains("swim") { return "figure.pool.swim" }
        if l.contains("yoga") { return "figure.yoga" }
        if l.contains("strength") { return "dumbbell.fill" }
        if l.contains("hiit") { return "figure.highintensity.intervaltraining" }
        if l.contains("tennis") { return "figure.tennis" }
        if l.contains("basket") { return "figure.basketball" }
        return "figure.mixed.cardio"
    }
}
