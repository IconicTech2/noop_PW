import SwiftUI
import StrandDesign

struct iOSStrapDetailView: View {
    @EnvironmentObject var live: LiveState
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                connectionSection
                batterySection
                deviceSection
                actionsSection
            }
            .scrollContentBackground(.hidden)
            .background(StrandPalette.surfaceBase.ignoresSafeArea())
            .navigationTitle("Strap")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(StrandPalette.accent)
                }
            }
        }
    }

    // MARK: - Sections

    private var connectionSection: some View {
        Section("Connection") {
            strapRow(
                icon: "antenna.radiowaves.left.and.right",
                label: "BLE Status",
                value: live.connected ? "Connected" : "Disconnected",
                valueColor: live.connected ? StrandPalette.statusPositive : StrandPalette.statusCritical
            )
            strapRow(
                icon: "link",
                label: "Bond",
                value: live.bonded ? "Bonded" : "Not bonded",
                valueColor: live.bonded ? StrandPalette.statusPositive : StrandPalette.statusWarning
            )
            strapRow(
                icon: "hand.raised.fill",
                label: "Worn",
                value: live.worn ? "On wrist" : "Off wrist",
                valueColor: live.worn ? StrandPalette.statusPositive : StrandPalette.textTertiary
            )
            if let synced = live.lastSyncedAt {
                strapRow(
                    icon: "arrow.triangle.2.circlepath",
                    label: "Last sync",
                    value: lastSyncLabel(synced),
                    valueColor: StrandPalette.textSecondary
                )
            }
        }
        .listRowBackground(StrandPalette.surfaceRaised)
    }

    private var batterySection: some View {
        Section("Battery") {
            if let pct = live.batteryPct {
                HStack {
                    Label("Strap Battery", systemImage: batteryIcon(pct))
                        .foregroundStyle(StrandPalette.textPrimary)
                    Spacer()
                    Text("\(Int(pct.rounded()))%")
                        .foregroundStyle(batteryColor(pct))
                        .fontWeight(.semibold)
                }
                .listRowBackground(StrandPalette.surfaceRaised)

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 4).fill(StrandPalette.surfaceInset)
                        RoundedRectangle(cornerRadius: 4)
                            .fill(batteryColor(pct))
                            .frame(width: geo.size.width * CGFloat(pct / 100.0))
                    }
                }
                .frame(height: 8)
                .listRowBackground(StrandPalette.surfaceRaised)
            } else {
                strapRow(icon: "battery.0percent", label: "Strap Battery", value: "Unknown",
                         valueColor: StrandPalette.textTertiary)
                    .listRowBackground(StrandPalette.surfaceRaised)
            }

            if let charging = live.isCharging {
                HStack {
                    Label("On Charging Puck", systemImage: charging ? "bolt.fill" : "bolt.slash")
                        .foregroundStyle(StrandPalette.textPrimary)
                    Spacer()
                    Text(charging ? "Charging" : "Not charging")
                        .foregroundStyle(charging ? StrandPalette.statusPositive : StrandPalette.textTertiary)
                        .fontWeight(.medium)
                }
                .listRowBackground(StrandPalette.surfaceRaised)

                if charging {
                    Text("Puck battery level is not separately reported by the WHOOP firmware — only strap charging state is available.")
                        .font(.footnote)
                        .foregroundStyle(StrandPalette.textTertiary)
                        .listRowBackground(StrandPalette.surfaceRaised)
                }
            }
        }
    }

    private var deviceSection: some View {
        Section("Device") {
            if let frameType = live.lastFrameType {
                strapRow(icon: "cpu", label: "Last frame", value: frameType,
                         valueColor: StrandPalette.textSecondary)
            }
            if let event = live.lastEvent {
                strapRow(icon: "bolt.fill", label: "Last event", value: event,
                         valueColor: StrandPalette.textSecondary)
            }
            if live.puffinCaptureCount > 0 {
                strapRow(
                    icon: "tray.full.fill",
                    label: "Puffin frames",
                    value: "\(live.puffinCaptureCount)",
                    valueColor: StrandPalette.metricPurple
                )
            }
            if let hint = live.pairingHint {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(StrandPalette.statusWarning)
                    Text(hint)
                        .font(StrandFont.subhead)
                        .foregroundStyle(StrandPalette.textSecondary)
                }
                .listRowBackground(StrandPalette.surfaceRaised)
            }
        }
        .listRowBackground(StrandPalette.surfaceRaised)
    }

    private var actionsSection: some View {
        Section("Actions") {
            Button {
                model.buzz(loops: 1)
            } label: {
                Label("Test Buzz", systemImage: "iphone.radiowaves.left.and.right")
                    .foregroundStyle(StrandPalette.accent)
            }
            .disabled(!live.bonded)
            .listRowBackground(StrandPalette.surfaceRaised)
        }
    }

    // MARK: - Helpers

    @ViewBuilder
    private func strapRow(icon: String, label: String, value: String, valueColor: Color) -> some View {
        HStack {
            Label(label, systemImage: icon)
                .foregroundStyle(StrandPalette.textPrimary)
            Spacer()
            Text(value)
                .foregroundStyle(valueColor)
                .fontWeight(.medium)
        }
    }

    private func batteryIcon(_ pct: Double) -> String {
        switch pct {
        case 75...: return "battery.100percent"
        case 50...: return "battery.75percent"
        case 25...: return "battery.50percent"
        case 10...: return "battery.25percent"
        default:    return "battery.0percent"
        }
    }

    private func batteryColor(_ pct: Double) -> Color {
        pct > 40 ? StrandPalette.statusPositive
            : pct > 15 ? StrandPalette.statusWarning
            : StrandPalette.statusCritical
    }

    private func lastSyncLabel(_ ts: TimeInterval) -> String {
        let diff = Date().timeIntervalSince1970 - ts
        if diff < 60 { return "Just now" }
        if diff < 3600 { return "\(Int(diff / 60))m ago" }
        if diff < 86400 { return "\(Int(diff / 3600))h ago" }
        return "\(Int(diff / 86400))d ago"
    }
}
