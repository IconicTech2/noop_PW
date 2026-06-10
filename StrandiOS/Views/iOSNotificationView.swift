import SwiftUI
import UserNotifications
import StrandDesign

struct iOSNotificationView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var live: LiveState
    @StateObject private var store = NotificationSettingsStore()
    @StateObject private var behavior = BehaviorStore()
    @State private var notifStatus: UNAuthorizationStatus = .notDetermined
    @State private var showPermissionAlert = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                permissionCard
                alarmCard
                appListCard
            }
            .padding(16)
        }
        .background(StrandPalette.surfaceBase.ignoresSafeArea())
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
        .task { await checkPermission() }
    }

    // MARK: - Permission card

    private var permissionCard: some View {
        StrandCard(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "bell.badge.fill").foregroundStyle(StrandPalette.accent)
                    Text("iPhone Notifications").font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
                }
                switch notifStatus {
                case .authorized:
                    Label("Permission granted — BOOP can send you alarm and health alerts.", systemImage: "checkmark.circle.fill")
                        .font(StrandFont.subhead).foregroundStyle(StrandPalette.statusPositive)
                case .denied:
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Notifications blocked. Enable them in Settings → BOOP to receive alarms.")
                            .font(StrandFont.subhead).foregroundStyle(StrandPalette.statusCritical)
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                        .buttonStyle(.bordered).tint(StrandPalette.accent)
                    }
                default:
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Allow notifications so BOOP can wake you for alarms and send health nudges.")
                            .font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
                        Button("Allow Notifications") { Task { await requestPermission() } }
                            .buttonStyle(.borderedProminent).tint(StrandPalette.accent)
                            .foregroundStyle(.black)
                    }
                }

                Divider().overlay(StrandPalette.hairline)

                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle").font(.system(size: 13)).foregroundStyle(StrandPalette.textTertiary)
                    Text("To buzz your strap when specific apps notify you, create an iPhone Shortcut that calls BOOP via the Shortcuts app.")
                        .font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
                }
            }
        }
    }

    // MARK: - Alarm card

    private var alarmCard: some View {
        StrandCard(padding: 16) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "alarm.fill").foregroundStyle(StrandPalette.accent)
                    Text("Smart Alarm").font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
                }
                Text("Arms the strap alarm and schedules an iPhone backup notification at your target wake time.")
                    .font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)

                Toggle(isOn: $behavior.smartAlarmEnabled) {
                    Text("Enable smart alarm").font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
                }
                .toggleStyle(.switch).tint(StrandPalette.accent)

                if behavior.smartAlarmEnabled {
                    DatePicker("Wake time",
                               selection: alarmTimeBinding,
                               displayedComponents: .hourAndMinute)
                    .font(StrandFont.body)
                    .foregroundStyle(StrandPalette.textPrimary)

                    HStack(spacing: 8) {
                        Button("Apply") {
                            model.applySmartAlarm()
                            scheduleAlarmNotification()
                        }
                        .buttonStyle(.borderedProminent).tint(StrandPalette.accent)
                        .foregroundStyle(.black)

                        Button("Test buzz") { model.buzz(loops: 2) }
                            .buttonStyle(.bordered).tint(StrandPalette.accent)
                            .disabled(!live.bonded)
                    }
                }
            }
        }
        .onChange(of: behavior.smartAlarmEnabled) { _ in
            model.applySmartAlarm()
            if behavior.smartAlarmEnabled { scheduleAlarmNotification() } else { cancelAlarmNotification() }
        }
    }

    // MARK: - App list card

    private var appListCard: some View {
        StrandCard(padding: 16) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "app.badge.fill").foregroundStyle(StrandPalette.accent)
                    Text("App Buzz Preferences").font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
                }
                Text("Configure which apps buzz your strap. Use the Shortcuts app to trigger BOOP when these apps notify you.")
                    .font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)

                Toggle(isOn: $store.masterEnabled) {
                    Text("Wrist alerts enabled").font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
                }
                .toggleStyle(.switch).tint(StrandPalette.accent)

                if store.masterEnabled {
                    ForEach(store.activeCategories) { cat in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(cat.rawValue.uppercased())
                                .font(.system(size: 10, weight: .semibold)).tracking(0.8)
                                .foregroundStyle(StrandPalette.textTertiary)

                            ForEach(store.apps(in: cat)) { app in
                                appRow(app)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func appRow(_ app: NotifApp) -> some View {
        HStack(spacing: 12) {
            Image(systemName: app.fallbackSymbol)
                .foregroundStyle(StrandPalette.accent)
                .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(app.name).font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
            }

            Spacer()

            if store.isEnabled(app.id) {
                Picker("", selection: Binding(
                    get: { store.pattern(app.id) },
                    set: { store.setPattern(app.id, $0) }
                )) {
                    ForEach(BuzzPattern.allCases) { p in Text(p.label).tag(p) }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .tint(StrandPalette.accent)
            }

            Toggle("", isOn: Binding(
                get: { store.isEnabled(app.id) },
                set: { store.setEnabled(app.id, $0) }
            ))
            .labelsHidden()
            .toggleStyle(.switch).tint(StrandPalette.accent)
        }
        .padding(.vertical, 4)
    }

    // MARK: - Alarm helpers

    private var alarmTimeBinding: Binding<Date> {
        Binding(
            get: {
                var comps = Calendar.current.dateComponents([.hour, .minute], from: Date())
                comps.hour = behavior.smartAlarmMinutes / 60
                comps.minute = behavior.smartAlarmMinutes % 60
                return Calendar.current.date(from: comps) ?? Date()
            },
            set: {
                let comps = Calendar.current.dateComponents([.hour, .minute], from: $0)
                behavior.smartAlarmMinutes = (comps.hour ?? 7) * 60 + (comps.minute ?? 0)
            }
        )
    }

    private func scheduleAlarmNotification() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["boop.alarm"])
        let content = UNMutableNotificationContent()
        content.title = "BOOP Alarm"
        content.body = "Time to wake up!"
        content.sound = .defaultCritical
        var comps = DateComponents()
        comps.hour = behavior.smartAlarmMinutes / 60
        comps.minute = behavior.smartAlarmMinutes % 60
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        let request = UNNotificationRequest(identifier: "boop.alarm", content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request) { _ in }
    }

    private func cancelAlarmNotification() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["boop.alarm"])
    }

    private func checkPermission() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        await MainActor.run { notifStatus = settings.authorizationStatus }
    }

    private func requestPermission() async {
        do {
            let granted = try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
            await MainActor.run {
                notifStatus = granted ? .authorized : .denied
            }
        } catch {
            await MainActor.run { notifStatus = .denied }
        }
    }
}
