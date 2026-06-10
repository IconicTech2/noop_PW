import SwiftUI
import StrandDesign

struct iOSTabView: View {
    @EnvironmentObject var repo: Repository

    var body: some View {
        TabView {
            iOSTodayView()
                .tabItem { Label("Home", systemImage: "house.fill") }
            LiveView()
                .tabItem { Label("Live", systemImage: "waveform.path.ecg") }
            SleepView()
                .tabItem { Label("Sleep", systemImage: "moon.stars.fill") }
            WorkoutsView()
                .tabItem { Label("Workouts", systemImage: "figure.run") }
            iOSMoreView()
                .tabItem { Label("More", systemImage: "ellipsis.circle.fill") }
        }
        .tint(StrandPalette.accent)
        .task { await repo.refresh() }
    }
}

struct iOSMoreView: View {
    var body: some View {
        NavigationStack {
            List {
                NavigationLink { IntelligenceView() } label: { Label("Intelligence", systemImage: "brain.head.profile") }
                NavigationLink { CoachView() } label: { Label("Coach", systemImage: "sparkles") }
                NavigationLink { TrendsView() } label: { Label("Trends", systemImage: "chart.xyaxis.line") }
                NavigationLink { HealthView() } label: { Label("Health", systemImage: "heart.text.square.fill") }
                NavigationLink { MetricExplorerView() } label: { Label("Explore", systemImage: "square.grid.2x2.fill") }
                NavigationLink { CompareView() } label: { Label("Compare", systemImage: "chart.line.uptrend.xyaxis") }
                NavigationLink { InsightsView() } label: { Label("Insights", systemImage: "lightbulb.fill") }
                NavigationLink { StressView() } label: { Label("Stress", systemImage: "gauge.with.dots.needle.50percent") }
                NavigationLink { BreathingView() } label: { Label("Breathe", systemImage: "lungs.fill") }
                NavigationLink { IntervalTimerView() } label: { Label("Intervals", systemImage: "timer") }
                NavigationLink { iOSHealthKitImportView() } label: { Label("Apple Health", systemImage: "heart.fill") }
                NavigationLink { DataSourcesView() } label: { Label("Data Sources", systemImage: "square.and.arrow.down.fill") }
                NavigationLink { AutomationsView() } label: { Label("Automations", systemImage: "wand.and.stars") }
                NavigationLink { iOSNotificationView() } label: { Label("Notifications", systemImage: "bell.badge.fill") }
                NavigationLink { SettingsView() } label: { Label("Settings", systemImage: "gearshape.fill") }
                NavigationLink { SupportView() } label: { Label("Support", systemImage: "heart.fill") }
            }
            .navigationTitle("More")
            .scrollContentBackground(.hidden)
            .background(StrandPalette.surfaceBase.ignoresSafeArea())
        }
    }
}
