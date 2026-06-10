import SwiftUI
import HealthKit
import StrandDesign
import WhoopStore

@MainActor
struct iOSHealthKitImportView: View {
    @EnvironmentObject var repo: Repository
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var authStatus: HKAuthorizationRequestStatus = .unknown
    @State private var importing = false
    @State private var progress: String = ""
    @State private var summary: String?
    @State private var errorMessage: String?
    @State private var dayWindow: Int = 90

    private let store = HKHealthStore()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    headerCard
                    if HKHealthStore.isHealthDataAvailable() {
                        configCard
                        actionCard
                    } else {
                        unavailableCard
                    }
                    if let summary { resultCard(summary) }
                    if let errorMessage { errorCard(errorMessage) }
                }
                .padding(16)
            }
            .background(StrandPalette.surfaceBase.ignoresSafeArea())
            .navigationTitle("Apple Health")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(StrandPalette.accent)
                }
            }
        }
        .task { await checkAuth() }
    }

    // MARK: - Cards

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "heart.fill").foregroundStyle(.red)
                Text("Apple Health").font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
            }
            Text("Import your health data directly from Apple Health — steps, calories, heart rate, HRV, sleep, SpO₂, weight, respiratory rate, and VO₂ max. Data stays on device.")
                .font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(StrandPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 14))
    }

    private var configCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("IMPORT RANGE").font(.system(size: 10, weight: .semibold)).tracking(0.8).foregroundStyle(StrandPalette.textTertiary)
            Picker("", selection: $dayWindow) {
                Text("30 days").tag(30)
                Text("90 days").tag(90)
                Text("180 days").tag(180)
                Text("1 year").tag(365)
                Text("All time").tag(3650)
            }
            .pickerStyle(.segmented)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(StrandPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 14))
    }

    private var actionCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch authStatus {
            case .shouldRequest, .unknown:
                Button {
                    Task { await requestAndImport() }
                } label: {
                    Label("Authorise & Import", systemImage: "arrow.down.heart.fill")
                        .frame(maxWidth: .infinity).foregroundStyle(.black)
                }
                .buttonStyle(.borderedProminent).tint(StrandPalette.accent)
                .disabled(importing)

            case .unnecessary:
                if importing {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text(progress.isEmpty ? "Importing…" : progress)
                            .font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
                    }
                } else {
                    Button {
                        Task { await runImport() }
                    } label: {
                        Label("Re-import from Health", systemImage: "arrow.clockwise.heart.fill")
                            .frame(maxWidth: .infinity).foregroundStyle(.black)
                    }
                    .buttonStyle(.borderedProminent).tint(StrandPalette.accent)
                }

            @unknown default:
                Button {
                    Task { await requestAndImport() }
                } label: {
                    Label("Import Health Data", systemImage: "arrow.down.heart.fill")
                        .frame(maxWidth: .infinity).foregroundStyle(.black)
                }
                .buttonStyle(.borderedProminent).tint(StrandPalette.accent)
                .disabled(importing)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(StrandPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 14))
    }

    private var unavailableCard: some View {
        Label("Apple Health is not available on this device.", systemImage: "xmark.circle")
            .foregroundStyle(StrandPalette.textTertiary)
            .padding(16)
            .background(StrandPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder private func resultCard(_ text: String) -> some View {
        Label(text, systemImage: "checkmark.circle.fill")
            .font(StrandFont.subhead).foregroundStyle(StrandPalette.statusPositive)
            .padding(16)
            .background(StrandPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder private func errorCard(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(StrandFont.subhead).foregroundStyle(StrandPalette.statusCritical)
            .padding(16)
            .background(StrandPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 14))
    }

    // MARK: - HealthKit helpers

    private var readTypes: Set<HKObjectType> {
        var types = Set<HKObjectType>()
        let quantityIds: [HKQuantityTypeIdentifier] = [
            .stepCount, .activeEnergyBurned, .basalEnergyBurned,
            .heartRate, .restingHeartRate, .heartRateVariabilitySDNN,
            .oxygenSaturation, .respiratoryRate, .bodyMass, .vo2Max,
            .bodyFatPercentage, .bodyMassIndex
        ]
        for id in quantityIds {
            if let t = HKQuantityType.quantityType(forIdentifier: id) { types.insert(t) }
        }
        if let sleep = HKCategoryType.categoryType(forIdentifier: .sleepAnalysis) { types.insert(sleep) }
        return types
    }

    private func checkAuth() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        do {
            let status = try await store.statusForAuthorizationRequest(toShare: [], read: readTypes)
            authStatus = status
        } catch {
            authStatus = .unknown
        }
    }

    private func requestAndImport() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        do {
            try await store.requestAuthorization(toShare: [], read: readTypes)
            authStatus = .unnecessary
            await runImport()
        } catch {
            errorMessage = "Authorization failed: \(error.localizedDescription)"
        }
    }

    private func runImport() async {
        importing = true
        errorMessage = nil
        summary = nil

        let end = Date()
        let start = Calendar.current.date(byAdding: .day, value: -dayWindow, to: end) ?? end
        let deviceId = repo.deviceId

        do {
            progress = "Querying health data…"
            guard let wstore = await repo.storeHandle() else {
                throw ImportError.noStore
            }

            // Fetch all quantities as daily aggregates
            async let stepsP    = dailySumQuery(.stepCount, unit: .count(), start: start, end: end)
            async let activeP   = dailySumQuery(.activeEnergyBurned, unit: .kilocalorie(), start: start, end: end)
            async let basalP    = dailySumQuery(.basalEnergyBurned, unit: .kilocalorie(), start: start, end: end)
            async let hrP       = dailyAvgQuery(.heartRate, unit: HKUnit.count().unitDivided(by: .minute()), start: start, end: end)
            async let rhrP      = dailyAvgQuery(.restingHeartRate, unit: HKUnit.count().unitDivided(by: .minute()), start: start, end: end)
            async let hrvP      = dailyAvgQuery(.heartRateVariabilitySDNN, unit: .secondUnit(with: .milli), start: start, end: end)
            async let spo2P     = dailyAvgQuery(.oxygenSaturation, unit: HKUnit(from: "%"), start: start, end: end)
            async let respP     = dailyAvgQuery(.respiratoryRate, unit: HKUnit.count().unitDivided(by: .minute()), start: start, end: end)
            async let weightP   = dailyLatestQuery(.bodyMass, unit: .gramUnit(with: .kilo), start: start, end: end)
            // VO2 max: ml/(kg·min) — must be built programmatically; HKUnit(from: "ml/kg/min") throws
            let vo2Unit = HKUnit.literUnit(with: .milli)
                .unitDivided(by: HKUnit.gramUnit(with: .kilo).unitMultiplied(by: HKUnit.minute()))
            async let vo2P      = dailyLatestQuery(.vo2Max, unit: vo2Unit, start: start, end: end)

            let (steps, active, basal, hr, rhr, hrv, spo2, resp, weight, vo2) = try await (stepsP, activeP, basalP, hrP, rhrP, hrvP, spo2P, respP, weightP, vo2P)

            progress = "Processing…"

            // Build set of all days
            var allDays = Set<String>()
            for dict in [steps, active, basal, hr, rhr, hrv, spo2, resp, weight, vo2] { allDays.formUnion(dict.keys) }

            // AppleDaily rows
            let appleRows = allDays.sorted().compactMap { day -> AppleDaily? in
                AppleDaily(day: day,
                           steps: steps[day].map { Int($0) },
                           activeKcal: active[day],
                           basalKcal: basal[day],
                           vo2max: vo2[day],
                           avgHr: hr[day].map { Int($0.rounded()) },
                           maxHr: nil,
                           walkingHr: nil,
                           weightKg: weight[day])
            }
            try await wstore.upsertAppleDaily(appleRows, deviceId: deviceId)

            // DailyMetric rows
            let dmRows = allDays.sorted().compactMap { day -> DailyMetric? in
                DailyMetric(day: day,
                            totalSleepMin: nil, efficiency: nil,
                            deepMin: nil, remMin: nil, lightMin: nil, disturbances: nil,
                            restingHr: rhr[day].map { Int($0.rounded()) },
                            avgHrv: hrv[day],
                            recovery: nil, strain: nil, exerciseCount: nil,
                            spo2Pct: spo2[day].map { $0 * 100 },
                            skinTempDevC: nil,
                            respRateBpm: resp[day])
            }
            try await wstore.upsertDailyMetrics(dmRows, deviceId: "\(deviceId)-hk")

            // Generic metric series
            let seriesData: [(String, [String: Double])] = [
                ("steps", steps), ("active_kcal", active), ("basal_kcal", basal),
                ("resting_hr", rhr), ("hrv", hrv), ("spo2", spo2),
                ("resp_rate", resp), ("weight", weight), ("vo2max", vo2),
            ]
            var points: [MetricPoint] = []
            for (key, dict) in seriesData {
                for (day, value) in dict {
                    points.append(MetricPoint(day: day, key: key, value: value))
                }
            }
            try await wstore.upsertMetricSeries(points, deviceId: deviceId)

            progress = "Refreshing…"
            await repo.refresh()

            let totalDays = allDays.count
            summary = "Imported \(totalDays) days of health data from Apple Health."
        } catch {
            errorMessage = "Import failed: \(error.localizedDescription)"
        }
        importing = false
    }

    // MARK: - HK query helpers

    private func dailySumQuery(_ id: HKQuantityTypeIdentifier, unit: HKUnit, start: Date, end: Date) async throws -> [String: Double] {
        guard let type = HKQuantityType.quantityType(forIdentifier: id) else { return [:] }
        return try await withCheckedThrowingContinuation { continuation in
            let interval = DateComponents(day: 1)
            let anchor = Calendar.current.startOfDay(for: start)
            let query = HKStatisticsCollectionQuery(quantityType: type,
                                                    quantitySamplePredicate: HKQuery.predicateForSamples(withStart: start, end: end),
                                                    options: .cumulativeSum,
                                                    anchorDate: anchor,
                                                    intervalComponents: interval)
            query.initialResultsHandler = { _, results, error in
                if let error { continuation.resume(throwing: error); return }
                var out: [String: Double] = [:]
                let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd"; fmt.locale = Locale(identifier: "en_US_POSIX")
                results?.enumerateStatistics(from: start, to: end) { stat, _ in
                    if let sum = stat.sumQuantity() {
                        out[fmt.string(from: stat.startDate)] = sum.doubleValue(for: unit)
                    }
                }
                continuation.resume(returning: out)
            }
            store.execute(query)
        }
    }

    private func dailyAvgQuery(_ id: HKQuantityTypeIdentifier, unit: HKUnit, start: Date, end: Date) async throws -> [String: Double] {
        guard let type = HKQuantityType.quantityType(forIdentifier: id) else { return [:] }
        return try await withCheckedThrowingContinuation { continuation in
            let interval = DateComponents(day: 1)
            let anchor = Calendar.current.startOfDay(for: start)
            let query = HKStatisticsCollectionQuery(quantityType: type,
                                                    quantitySamplePredicate: HKQuery.predicateForSamples(withStart: start, end: end),
                                                    options: .discreteAverage,
                                                    anchorDate: anchor,
                                                    intervalComponents: interval)
            query.initialResultsHandler = { _, results, error in
                if let error { continuation.resume(throwing: error); return }
                var out: [String: Double] = [:]
                let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd"; fmt.locale = Locale(identifier: "en_US_POSIX")
                results?.enumerateStatistics(from: start, to: end) { stat, _ in
                    if let avg = stat.averageQuantity() {
                        out[fmt.string(from: stat.startDate)] = avg.doubleValue(for: unit)
                    }
                }
                continuation.resume(returning: out)
            }
            store.execute(query)
        }
    }

    private func dailyLatestQuery(_ id: HKQuantityTypeIdentifier, unit: HKUnit, start: Date, end: Date) async throws -> [String: Double] {
        guard let type = HKQuantityType.quantityType(forIdentifier: id) else { return [:] }
        return try await withCheckedThrowingContinuation { continuation in
            let pred = HKQuery.predicateForSamples(withStart: start, end: end)
            let sort = [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]
            let query = HKSampleQuery(sampleType: type, predicate: pred, limit: HKObjectQueryNoLimit, sortDescriptors: sort) { _, samples, error in
                if let error { continuation.resume(throwing: error); return }
                let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd"; fmt.locale = Locale(identifier: "en_US_POSIX")
                var out: [String: Double] = [:]
                for sample in (samples as? [HKQuantitySample]) ?? [] {
                    out[fmt.string(from: sample.startDate)] = sample.quantity.doubleValue(for: unit)
                }
                continuation.resume(returning: out)
            }
            store.execute(query)
        }
    }

    enum ImportError: Error {
        case noStore
    }
}
