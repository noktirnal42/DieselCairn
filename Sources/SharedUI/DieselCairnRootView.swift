import SwiftUI
import Combine
import CryptoKit
import UniformTypeIdentifiers
import DieselCairnCore
import DieselCairnModels

private enum AppPage: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case live = "Live telemetry"
    case diagnostics = "Diagnostics"
    case vehicle = "Vehicle profile"
    case library = "Document library"
    case letters = "Request letters"
    case flash = "Flash Studio"
    case bench = "CAN / J1708 bench"
    case hardware = "Virtual hardware"
    case adapters = "Adapters"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .overview: "gauge.with.needle"
        case .live: "waveform.path.ecg"
        case .diagnostics: "waveform.path.ecg.rectangle"
        case .vehicle: "bus"
        case .library: "books.vertical"
        case .letters: "envelope"
        case .flash: "externaldrive.badge.exclamationmark"
        case .bench: "point.3.connected.trianglepath.dotted"
        case .hardware: "cpu"
        case .adapters: "cable.connector"
        }
    }
}

@MainActor
public struct DieselCairnRootView: View {
    private let simulationTimer = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()
    @StateObject private var connection = ConnectionManager()
    @StateObject private var flashSession = FlashStudioSession()
#if os(iOS)
    @State private var navigationPath: [AppPage] = []
#else
    @State private var selection: AppPage? = .overview
#endif
    @State private var profile = VehicleProfile()
    @AppStorage("dieselcairn.vehicleProfile") private var storedProfile = ""
    @State private var profileLoaded = false

    public init() {}

    public var body: some View {
        Group {
#if os(iOS)
        NavigationStack(path: $navigationPath) {
            mobilePageContent(.overview)
                .navigationDestination(for: AppPage.self) { mobilePageContent($0) }
                .background(DieselCairnBrand.ink.ignoresSafeArea())
        }
#else
        NavigationSplitView {
            List {
                ForEach(AppPage.allCases) { page in
                    Button {
                        selection = page
                    } label: {
                        Label {
                            Text(page.rawValue)
                        } icon: {
                            Image(systemName: page.icon)
                                .foregroundStyle(selection == page ? DieselCairnBrand.accent : DieselCairnBrand.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(selection == page ? DieselCairnBrand.accent.opacity(0.14) : Color.clear)
                    .accessibilityAddTraits(selection == page ? .isSelected : [])
                }
            }
            .listStyle(.sidebar)
            .safeAreaInset(edge: .top) {
                HStack(spacing: 10) {
                    BrandMark(size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("DieselCairn").font(.system(size: 15, weight: .semibold))
                        Text("RE300 DIAGNOSTICS").font(.system(size: 9, weight: .semibold, design: .monospaced)).tracking(0.8).foregroundStyle(DieselCairnBrand.muted)
                    }
                    Spacer(minLength: 0)
                }.padding(.horizontal, 14).padding(.vertical, 10)
            }
            .navigationSplitViewColumnWidth(min: 210, ideal: 230)
        } detail: {
            pageContent(selection ?? .overview)
        }
#endif
        }
        .preferredColorScheme(.dark)
        .tint(DieselCairnBrand.accent)
        .onReceive(simulationTimer) { _ in connection.simulator.advance() }
        .onAppear {
            guard !profileLoaded else { return }
            if let data = storedProfile.data(using: .utf8), let saved = try? JSONDecoder().decode(VehicleProfile.self, from: data) {
                var restored = saved
                restored.normalizeLegacyIdentity()
                profile = restored
            }
            profileLoaded = true
        }
        .onChange(of: profile) { updated in persistProfile(updated) }
    }

#if os(iOS)
    private func mobilePageContent(_ currentPage: AppPage) -> some View {
        pageContent(currentPage)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        ForEach(AppPage.allCases) { page in
                            Button {
                                open(page)
                            } label: {
                                Label(page.rawValue, systemImage: page == currentPage ? "checkmark" : page.icon)
                            }
                        }
                    } label: {
                        Label("Sections", systemImage: "line.3.horizontal")
                            .labelStyle(.iconOnly)
                    }
                    .accessibilityLabel("Choose service section")
                }
            }
    }
#endif

    private func open(_ page: AppPage) {
#if os(iOS)
        let path: [AppPage] = page == .overview ? [] : [page]
        if navigationPath != path { navigationPath = path }
#else
        selection = page
#endif
    }

    @ViewBuilder
    private func pageContent(_ page: AppPage) -> some View {
        Group {
            switch page {
            case .overview: OverviewView(sim: connection.simulator, profile: profile)
            case .live: LiveTelemetryView(sim: connection.simulator)
            case .diagnostics: DiagnosticsView(sim: connection.simulator)
            case .vehicle: VehicleProfileView(profile: $profile)
            case .library: DocumentLibraryView(profile: profile)
            case .letters: RangeRequestLetterView(profile: profile)
            case .flash: FlashStudioView(profile: profile, simulator: connection.simulator, session: flashSession)
            case .bench: BenchSimulatorView(sim: connection.simulator)
            case .hardware: VirtualHardwareView(sim: connection.simulator)
            case .adapters:
                AdapterView(sim: connection.simulator, disconnect: connection.disconnect) { open(.hardware) }
            }
        }
        .background(DieselCairnBrand.canvas.ignoresSafeArea())
    }

    private func persistProfile(_ updated: VehicleProfile) {
        if let data = try? JSONEncoder().encode(updated), let json = String(data: data, encoding: .utf8) {
            storedProfile = json
        }
    }

}

private struct OverviewView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @ObservedObject var sim: DiagnosticSimulator
    let profile: VehicleProfile

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if horizontalSizeClass == .compact {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            SectionEyebrow(text: "VEHICLE / RE300")
                            Spacer()
                            StatusPill(text: sim.virtualAdapterConnected ? "VIRTUAL LINK" : "DISCONNECTED", color: sim.virtualAdapterConnected ? DieselCairnBrand.success : DieselCairnBrand.muted)
                        }
                        Text(profile.displayTitle)
                            .font(.system(size: 24, weight: .semibold, design: .default))
                            .lineLimit(2).minimumScaleFactor(0.82)
                        Text("PB305 SCHOOL BUS  ·  MAXXFORCE DT  ·  ALLISON 3000PTS")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(DieselCairnBrand.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                        Text(sim.virtualAdapterConnected ? "Virtual \(sim.selectedAdapter.rawValue) · isolated" : "No adapter or simulator connected")
                            .font(.caption2).foregroundStyle(DieselCairnBrand.muted)
                    }
                    .padding(.top, 8)
                } else {
                    HStack(alignment: .center, spacing: 14) {
                        VStack(alignment: .leading, spacing: 5) {
                            SectionEyebrow(text: "VEHICLE / RE300 · PB305")
                            Text(profile.displayTitle)
                                .font(.system(size: 25, weight: .semibold, design: .default))
                            Text("PB305 school bus   ·   MaxxForce DT   ·   Allison 3000PTS")
                                .font(.subheadline).foregroundStyle(DieselCairnBrand.muted)
                        }
                        Spacer(minLength: 12)
                        VStack(alignment: .trailing, spacing: 6) {
                            StatusPill(text: sim.virtualAdapterConnected ? "VIRTUAL LINK" : "DISCONNECTED", color: sim.virtualAdapterConnected ? DieselCairnBrand.success : DieselCairnBrand.muted)
                            Text(sim.virtualAdapterConnected ? "Virtual \(sim.selectedAdapter.rawValue) · isolated" : "No adapter or simulator connected").font(.caption2).foregroundStyle(DieselCairnBrand.muted)
                        }
                    }
                    .padding(.top, 8)
                }

                SurfaceCard {
                    if horizontalSizeClass == .compact {
                        VStack(alignment: .leading, spacing: 9) {
                            SectionEyebrow(text: "ENGINE SPEED")
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(sim.readings[.engineSpeed].map { Int($0.value).formatted() } ?? "—")
                                    .font(.system(size: 38, weight: .medium, design: .monospaced)).monospacedDigit()
                                Text("rpm").font(.subheadline).foregroundStyle(DieselCairnBrand.muted)
                                Spacer(minLength: 4)
                                Button { sim.toggleRunning() } label: {
                                    Label(sim.isRunning ? "Stop" : "Connect virtual", systemImage: sim.isRunning ? "stop.fill" : "play.fill")
                                }
                                .buttonStyle(.bordered).controlSize(.small).tint(DieselCairnBrand.accent)
                            }
                            Text(sim.readings[.engineSpeed].map { "SPN 190  ·  \($0.source.rawValue)" } ?? "No engine data")
                                .font(.system(size: 11, design: .monospaced)).foregroundStyle(DieselCairnBrand.muted)
                            VStack(alignment: .leading, spacing: 5) {
                                SectionEyebrow(text: "SESSION")
                                Text(sim.virtualAdapterConnected ? "Virtual adapter session" : "Waiting for connection").font(.subheadline.weight(.medium))
                            }.padding(.top, 3)
                        }
                    } else {
                        HStack(alignment: .center, spacing: 18) {
                            VStack(alignment: .leading, spacing: 8) {
                                SectionEyebrow(text: "ENGINE SPEED")
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(sim.readings[.engineSpeed].map { Int($0.value).formatted() } ?? "—")
                                        .font(.system(size: 42, weight: .medium, design: .monospaced)).monospacedDigit()
                                    Text("rpm").font(.subheadline).foregroundStyle(DieselCairnBrand.muted)
                                }
                                Text(sim.readings[.engineSpeed].map { "SPN 190  ·  \($0.source.rawValue)" } ?? "No engine data")
                                    .font(.system(size: 11, design: .monospaced)).foregroundStyle(DieselCairnBrand.muted)
                            }
                            Spacer(minLength: 12)
                            Rectangle().fill(DieselCairnBrand.border).frame(width: 1, height: 58)
                            VStack(alignment: .leading, spacing: 7) {
                                SectionEyebrow(text: "SESSION")
                                Text(sim.virtualAdapterConnected ? "Virtual adapter session" : "Waiting for connection").font(.subheadline.weight(.medium))
                                Button { sim.toggleRunning() } label: {
                                    Label(sim.isRunning ? "Stop virtual link" : "Connect virtual", systemImage: sim.isRunning ? "stop.fill" : "play.fill")
                                }
                                .buttonStyle(.bordered).controlSize(.small).tint(DieselCairnBrand.accent)
                            }
                        }
                    }
                }

                SurfaceCard {
                    HStack {
                        SectionEyebrow(text: "ENGINE DATA")
                        Spacer()
                        Text("\(sim.framesReceived) DECODED  ·  \(sim.virtualAdapterConnected ? "VIRTUAL" : "IDLE")")
                            .font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundStyle(DieselCairnBrand.muted)
                    }.padding(.bottom, 8)
                    HStack {
                        Text("PARAMETER")
                        Spacer()
                        Text("VALUE").frame(width: 132, alignment: .trailing)
                        Text("UNIT").frame(width: 62, alignment: .leading)
                    }
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundStyle(DieselCairnBrand.muted)
                    .padding(.vertical, 7)
                    Divider().overlay(DieselCairnBrand.border)
                    ForEach(RE300Parameter.allCases) { parameter in
                        let reading = sim.readings[parameter]
                        HStack(spacing: 8) {
                            Text(parameter.rawValue).font(.subheadline)
                            Spacer(minLength: 10)
                            Text(reading.map { $0.value.formatted(.number.precision(.fractionLength(0...1))) } ?? "—")
                                .font(.system(size: 13, weight: .medium, design: .monospaced)).monospacedDigit()
                                .frame(width: 132, alignment: .trailing)
                            Text(parameter.unit).font(.system(size: 11, design: .monospaced)).foregroundStyle(DieselCairnBrand.muted)
                                .frame(width: 62, alignment: .leading)
                        }
                        .padding(.vertical, 8)
                        if parameter != RE300Parameter.allCases.last { Divider().overlay(DieselCairnBrand.border) }
                    }
                }

                HStack(alignment: .top, spacing: 12) {
                    SurfaceCard {
                        SectionEyebrow(text: "TRANSMISSION · TCM")
                        Text(sim.virtualAdapterConnected && sim.selectedGear != nil ? "Gear \(sim.selectedGear!) · \(sim.selectedRange ?? "Range unavailable")" : "No TCM data").font(.title3.weight(.semibold)).padding(.top, 10)
                        Text(sim.virtualAdapterConnected ? "Virtual J1939 ETC2 status · generic profile" : "Transmission status remains blank until a virtual or physical TCM message is received.")
                            .font(.caption).foregroundStyle(DieselCairnBrand.muted).padding(.top, 4)
                    }
                    SurfaceCard {
                        SectionEyebrow(text: "FAULT SUMMARY")
                        HStack(spacing: 9) {
                            Circle().fill(sim.virtualAdapterConnected ? DieselCairnBrand.success : DieselCairnBrand.muted).frame(width: 8, height: 8)
                            Text(sim.virtualAdapterConnected ? (sim.faults.isEmpty ? "No active faults reported" : "\(sim.faults.count) active fault(s)") : "Fault status unavailable").font(.subheadline.weight(.medium))
                        }.padding(.top, 12)
                        Text(sim.virtualAdapterConnected ? "Virtual adapter · simulated frame stream" : "ECM / TCM not connected")
                            .font(.caption).foregroundStyle(DieselCairnBrand.muted).padding(.top, 3)
                    }
                }
                HStack {
                    Text(sim.virtualAdapterConnected ? "Last virtual frame  \(sim.lastUpdate.formatted(date: .omitted, time: .standard))" : "No data received")
                    Spacer()
                    Text("No live vehicle data").fontWeight(.medium)
                }.font(.system(size: 10, design: .monospaced)).foregroundStyle(DieselCairnBrand.muted)
            }
            .padding(20)
            .frame(maxWidth: 1040)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Overview")
    }
}

private enum LiveDisplayMode: String, CaseIterable, Identifiable {
    case telemetry = "Telemetry"
    case dashboard = "Dashboard"
    var id: String { rawValue }
}

private struct LiveTelemetryView: View {
    @ObservedObject var sim: DiagnosticSimulator
    @State private var displayMode: LiveDisplayMode = .telemetry

    private let gridColumns = [GridItem(.adaptive(minimum: 190), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        SectionEyebrow(text: "LIVE ENGINE / POWERTRAIN")
                        Text("Engine telemetry")
                            .font(.title2.weight(.semibold))
                        Text("Animated interpretation of decoded signals · source-labeled")
                            .font(.caption)
                            .foregroundStyle(DieselCairnBrand.muted)
                    }
                    Spacer(minLength: 8)
                    StatusPill(
                        text: sim.virtualAdapterConnected ? sim.readings.values.first?.source.rawValue ?? "CONNECTED" : "NO LINK",
                        color: sim.virtualAdapterConnected ? DieselCairnBrand.success : DieselCairnBrand.muted
                    )
                }

                Picker("Live display", selection: $displayMode) {
                    ForEach(LiveDisplayMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("live-display-mode")

                if displayMode == .telemetry {
                    telemetryView
                } else {
                    dashboardView
                }
            }
            .padding(20)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Live telemetry")
    }

    private var telemetryView: some View {
        VStack(alignment: .leading, spacing: 12) {
            EngineTelemetryDiagram(sim: sim)

            LazyVGrid(columns: gridColumns, alignment: .leading, spacing: 12) {
                ForEach(RE300Parameter.allCases) { parameter in
                    TelemetryMetricCard(parameter: parameter, reading: sim.readings[parameter])
                }
            }

            SurfaceCard {
                HStack {
                    SectionEyebrow(text: "STREAM PROVENANCE")
                    Spacer()
                    Text("\(sim.framesReceived) DECODED")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(DieselCairnBrand.muted)
                }
                Text(sim.virtualAdapterConnected ? "The animation is driven by the current simulator/replay readings. Replace the source with a physical adapter only after the link is verified." : "Connect the isolated virtual adapter to populate the animated view. No vehicle data is implied while the link is disconnected.")
                    .font(.caption)
                    .foregroundStyle(DieselCairnBrand.muted)
            }
        }
    }

    private var dashboardView: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    DashboardGauge(value: value(.engineSpeed), maximum: 3000, label: "ENGINE SPEED", unit: "rpm", accent: DieselCairnBrand.accent)
                        .frame(maxWidth: .infinity)
                    dashboardSideRail
                        .frame(maxWidth: .infinity)
                }
                VStack(spacing: 12) {
                    DashboardGauge(value: value(.engineSpeed), maximum: 3000, label: "ENGINE SPEED", unit: "rpm", accent: DieselCairnBrand.accent)
                    dashboardSideRail
                }
            }
            .frame(maxWidth: .infinity)
            SurfaceCard {
                SectionEyebrow(text: "POWERTRAIN STATE")
                HStack(spacing: 14) {
                    DashboardValue(
                        title: "GEAR",
                        value: sim.selectedGear.map(String.init) ?? "—",
                        unit: sim.selectedRange.map { "range \($0)" } ?? "range unavailable"
                    )
                    DashboardValue(title: "LOAD", value: formatted(.engineLoad), unit: "%")
                    DashboardValue(title: "COOLANT", value: formatted(.coolantTemperature), unit: "°C")
                }
            }
        }
    }

    private var dashboardSideRail: some View {
        VStack(spacing: 12) {
            DashboardValueCard(parameter: .engineLoad, reading: sim.readings[.engineLoad], accent: DieselCairnBrand.warning)
            DashboardValueCard(parameter: .coolantTemperature, reading: sim.readings[.coolantTemperature], accent: DieselCairnBrand.success)
            DashboardValueCard(parameter: .intakeManifoldPressure, reading: sim.readings[.intakeManifoldPressure], accent: DieselCairnBrand.accent)
        }
        .frame(maxWidth: .infinity)
    }

    private func value(_ parameter: RE300Parameter) -> Double {
        sim.readings[parameter]?.value ?? 0
    }

    private func formatted(_ parameter: RE300Parameter) -> String {
        sim.readings[parameter]?.value.formatted(.number.precision(.fractionLength(0...1))) ?? "—"
    }
}

private struct TelemetryMetricCard: View {
    let parameter: RE300Parameter
    let reading: ParameterReading?

    private var normalizedValue: Double {
        let value = reading?.value ?? 0
        switch parameter {
        case .engineSpeed: return min(max(value / 3000, 0), 1)
        case .engineLoad: return min(max(value / 100, 0), 1)
        case .coolantTemperature: return min(max((value + 40) / 160, 0), 1)
        case .engineOilTemperature: return min(max((value + 40) / 180, 0), 1)
        case .fuelRate: return min(max(value / 120, 0), 1)
        case .intakeManifoldPressure: return min(max(value / 250, 0), 1)
        case .intakeAirTemperature: return min(max((value + 40) / 160, 0), 1)
        }
    }

    var body: some View {
        SurfaceCard {
            HStack(alignment: .firstTextBaseline) {
                SectionEyebrow(text: parameter.rawValue)
                Spacer()
                Text(parameter.pgn.title).font(.caption2.monospaced()).foregroundStyle(DieselCairnBrand.muted)
            }
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(reading?.value.formatted(.number.precision(.fractionLength(0...1))) ?? "—")
                        .font(.system(size: 27, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(parameter.unit).font(.caption).foregroundStyle(DieselCairnBrand.muted)
                }
                .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 4)
                Text(reading?.source.rawValue ?? "NO DATA")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundStyle(reading == nil ? DieselCairnBrand.muted : DieselCairnBrand.success)
                    .lineLimit(1)
            }
            ParameterBar(progress: normalizedValue, tint: parameter == .coolantTemperature ? DieselCairnBrand.warning : DieselCairnBrand.accent)
            Text(parameterDescription)
                .font(.caption2)
                .foregroundStyle(DieselCairnBrand.muted)
                .lineLimit(2)
        }
        .frame(minHeight: 150, alignment: .top)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(parameter.rawValue), \(reading?.value.formatted(.number.precision(.fractionLength(0...1))) ?? "no data") \(parameter.unit)")
    }

    private var parameterDescription: String {
        switch parameter {
        case .engineSpeed: "Crankshaft speed from EEC1 · SPN 190"
        case .engineLoad: "Load at current speed from EEC2 · SPN 92"
        case .coolantTemperature: "Coolant thermal state from ET1 · SPN 110"
        case .engineOilTemperature: "Lubricant thermal state from ET1 · SPN 175"
        case .fuelRate: "Fuel delivery rate from LFE1 · SPN 183"
        case .intakeManifoldPressure: "Charge-air pressure from IM1"
        case .intakeAirTemperature: "Intake/ambient thermal state"
        }
    }
}

private struct DashboardValueCard: View {
    let parameter: RE300Parameter
    let reading: ParameterReading?
    let accent: Color

    var body: some View {
        SurfaceCard {
            HStack(alignment: .center, spacing: 10) {
                Circle().fill(accent.opacity(0.18)).frame(width: 30, height: 30).overlay(Image(systemName: "waveform.path.ecg").font(.caption).foregroundStyle(accent))
                VStack(alignment: .leading, spacing: 3) {
                    SectionEyebrow(text: parameter.rawValue)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(reading?.value.formatted(.number.precision(.fractionLength(0...1))) ?? "—").font(.title3.monospacedDigit())
                        Text(parameter.unit).font(.caption).foregroundStyle(DieselCairnBrand.muted)
                    }
                }
                Spacer()
            }
        }
    }
}

private struct DashboardValue: View {
    let title: String
    let value: String
    let unit: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionEyebrow(text: title)
            Text(value).font(.title3.monospacedDigit())
            Text(unit).font(.caption2).foregroundStyle(DieselCairnBrand.muted).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ParameterBar: View {
    let progress: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(DieselCairnBrand.ink)
                Capsule().fill(tint).frame(width: proxy.size.width * progress)
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }
}

private struct DashboardGauge: View {
    let value: Double
    let maximum: Double
    let label: String
    let unit: String
    let accent: Color

    private var progress: Double { min(max(value / maximum, 0), 1) }

    /// Fraction of the circle's circumference where the gauge arc starts/ends, matching the `trim` below.
    private let arcStart: Double = 0.13
    private let arcEnd: Double = 0.87

    /// Position of a gradation along the arc, in the same coordinate space as the arc/ring (a square of side `diameter`, centered at the origin).
    private func gradationOffset(fraction: Double, diameter: CGFloat) -> CGSize {
        let turns = arcStart + (arcEnd - arcStart) * fraction
        // `rotationEffect(.degrees(90))` below rotates the whole arc (and thus this label math) by a quarter turn clockwise.
        let angle = (turns * 2 * .pi) + (.pi / 2)
        // Labels sit just outside the stroke: half the stroke width plus a small gap.
        let radius = (diameter / 2) + 9 + 12
        return CGSize(width: cos(angle) * radius, height: sin(angle) * radius)
    }

    var body: some View {
        SurfaceCard {
            SectionEyebrow(text: label)
            GeometryReader { proxy in
                let diameter = min(proxy.size.width, proxy.size.height) - 60
                ZStack {
                    Circle()
                        .trim(from: arcStart, to: arcEnd)
                        .stroke(DieselCairnBrand.ink, style: StrokeStyle(lineWidth: 18, lineCap: .round))
                        .frame(width: diameter, height: diameter)
                        .rotationEffect(.degrees(90))
                    Circle()
                        .trim(from: arcStart, to: arcStart + ((arcEnd - arcStart) * progress))
                        .stroke(accent, style: StrokeStyle(lineWidth: 18, lineCap: .round))
                        .frame(width: diameter, height: diameter)
                        .rotationEffect(.degrees(90))
                    VStack(spacing: 3) {
                        Text(value.formatted(.number.precision(.fractionLength(0))))
                            .font(.system(size: 48, weight: .medium, design: .monospaced))
                            .monospacedDigit()
                        Text(unit).font(.caption).foregroundStyle(DieselCairnBrand.muted)
                    }
                    ForEach(Array(stride(from: 0.0, through: 1.0, by: 0.25)), id: \.self) { fraction in
                        Text((maximum * fraction).formatted(.number.precision(.fractionLength(0))))
                            .font(.caption2.monospaced())
                            .foregroundStyle(DieselCairnBrand.muted)
                            .offset(gradationOffset(fraction: fraction, diameter: diameter))
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .frame(minHeight: 280)
        }
    }
}

private struct EngineTelemetryDiagram: View {
    @ObservedObject var sim: DiagnosticSimulator

    var body: some View {
        SurfaceCard {
            HStack {
                SectionEyebrow(text: "ENGINE CUTAWAY · ANIMATED")
                Spacer()
                Text(sim.scenario.rawValue.uppercased()).font(.system(size: 9, weight: .semibold, design: .monospaced)).foregroundStyle(DieselCairnBrand.accent)
            }
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                let rpm = sim.readings[.engineSpeed]?.value ?? 0
                let phase = context.date.timeIntervalSinceReferenceDate * max(0.35, min(rpm / 550.0, 4.0))
                GeometryReader { proxy in
                    ZStack {
                        RoundedRectangle(cornerRadius: 12).fill(DieselCairnBrand.ink)
                        EngineBlockGraphic(phase: phase, coolant: sim.readings[.coolantTemperature]?.value ?? 0, pressure: sim.readings[.intakeManifoldPressure]?.value ?? 0)
                            .padding(12)
                        HStack(alignment: .bottom) {
                            DiagramLegend(label: "AIR", value: sim.readings[.intakeManifoldPressure]?.value.formatted(.number.precision(.fractionLength(0))) ?? "—", unit: "kPa", color: DieselCairnBrand.accent)
                            Spacer()
                            DiagramLegend(label: "THERMAL", value: sim.readings[.coolantTemperature]?.value.formatted(.number.precision(.fractionLength(0))) ?? "—", unit: "°C", color: DieselCairnBrand.warning)
                        }
                        .padding(14)
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                }
                .frame(height: 150)
            }
        }
    }
}

private struct EngineBlockGraphic: View {
    let phase: Double
    let coolant: Double
    let pressure: Double

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            let pistonTravel = CGFloat((sin(phase) + 1) * 0.5)
            ZStack {
                RoundedRectangle(cornerRadius: 8).stroke(DieselCairnBrand.muted.opacity(0.35), lineWidth: 1).frame(width: width * 0.84, height: height * 0.45).offset(y: height * 0.05)
                HStack(spacing: width * 0.035) {
                    ForEach(0..<4, id: \.self) { index in
                        VStack(spacing: 0) {
                            Capsule().fill(DieselCairnBrand.accent.opacity(0.25)).frame(width: width * 0.12, height: height * 0.38)
                            RoundedRectangle(cornerRadius: 3).fill(DieselCairnBrand.accent).frame(width: width * 0.105, height: height * 0.055).offset(y: -height * 0.22 + (height * 0.18 * pistonTravel))
                            Rectangle().fill(DieselCairnBrand.muted.opacity(0.6)).frame(width: 2, height: height * 0.18).offset(y: -height * 0.22 + (height * 0.18 * pistonTravel))
                        }
                        .rotationEffect(.degrees(Double(index) * 2 - 3))
                    }
                }
                .offset(y: height * 0.07)
                Capsule().fill(DieselCairnBrand.accent.opacity(0.65)).frame(width: width * 0.7, height: 4).offset(y: -height * 0.31)
                Capsule().fill(DieselCairnBrand.success.opacity(0.65)).frame(width: width * 0.7, height: 5).offset(y: height * 0.34)
                Image(systemName: "wind").foregroundStyle(DieselCairnBrand.accent).offset(x: -width * 0.42, y: -height * 0.17)
                Image(systemName: "drop.fill").foregroundStyle(DieselCairnBrand.success).offset(x: width * 0.42, y: height * 0.15)
                Text("ECM → EEC1 / EEC2 / ET1 / IM1").font(.caption2.monospaced()).foregroundStyle(DieselCairnBrand.muted).offset(y: height * 0.48)
            }
            .frame(width: width, height: height)
        }
    }
}

private struct DiagramLegend: View {
    let label: String
    let value: String
    let unit: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption2.monospaced()).foregroundStyle(color)
            Text("\(value) \(unit)").font(.caption.monospacedDigit())
        }
    }
}

private struct DiagnosticsView: View {
    @ObservedObject var sim: DiagnosticSimulator
    @State private var faultSPN = "110"
    @State private var faultFMI: Int = 0
    @State private var faultStatus: String?

    private var parsedSPN: UInt32? {
        guard let value = UInt32(faultSPN), value <= 0x7_FFFF else { return nil }
        return value
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SectionEyebrow(text: "Engine · ECM · Transmission · TCM")
                SurfaceCard {
                    HStack(spacing: 12) {
                        Image(systemName: "info.circle.fill").font(.title2).foregroundStyle(DieselCairnBrand.accent)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(sim.virtualAdapterConnected ? "Virtual adapter session" : "No active session").font(.headline)
                            Text("Fault status, module identity, and freeze-frame records are source-labeled. Live vehicle clearing is unavailable until a supported target service is verified.").font(.subheadline).foregroundStyle(.white.opacity(0.62))
                        }
                    }
                }
                SurfaceCard {
                    HStack { Text("Active fault codes").font(.headline); Spacer(); StatusPill(text: sim.virtualAdapterConnected ? "\(sim.faults.count) VIRTUAL" : "NO LINK", color: sim.virtualAdapterConnected ? DieselCairnBrand.success : DieselCairnBrand.muted) }
                    Divider().overlay(.white.opacity(0.1)).padding(.vertical, 10)
                    VStack(alignment: .leading, spacing: 12) {
                        if !sim.virtualAdapterConnected {
                            Label("Not connected", systemImage: "cable.connector.slash").font(.headline)
                            Text("Connect the isolated virtual bench to receive simulated faults. Vehicle data will remain separate.").font(.caption).foregroundStyle(.white.opacity(0.55))
                        } else if sim.faults.isEmpty {
                            Label("No active faults reported", systemImage: "checkmark.seal.fill").font(.headline).foregroundStyle(DieselCairnBrand.success)
                        }
                        ForEach(sim.faults) { fault in faultRow(fault, state: "ACTIVE") }
                        if !sim.previouslyActiveFaults.isEmpty {
                            Text("PREVIOUSLY ACTIVE").font(.caption.weight(.bold)).tracking(1).foregroundStyle(DieselCairnBrand.muted).padding(.top, 5)
                            ForEach(sim.previouslyActiveFaults) { fault in faultRow(fault, state: "STORED") }
                        }
                    }.frame(maxWidth: .infinity, minHeight: 120, alignment: .leading)
                }
                SurfaceCard {
                    SectionEyebrow(text: "FAULT-CODE TEST FIXTURE")
                    Text("Send a synthetic J1939 DM1 trouble code through the isolated simulator. SPN is the component or signal; FMI describes the detected failure mode.")
                        .font(.caption).foregroundStyle(.white.opacity(0.58)).padding(.top, 5)
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .bottom, spacing: 12) {
                            faultInputs
                            faultActions
                        }.fixedSize(horizontal: true, vertical: false)
                        VStack(alignment: .leading, spacing: 12) {
                            faultInputs
                            faultActions
                        }
                    }.padding(.top, 12)
                    if let parsedSPN {
                        Text("Definition · \(J1939FaultCatalog.spnName(parsedSPN)) — \(J1939FaultCatalog.fmiDescription(UInt8(faultFMI)))")
                            .font(.caption).foregroundStyle(.white.opacity(0.78)).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                    } else {
                        Text("Enter an SPN from 0 through 524287.").font(.caption).foregroundStyle(DieselCairnBrand.warning).padding(.top, 8)
                    }
                    if let faultStatus { Text(faultStatus).font(.caption.monospaced()).foregroundStyle(DieselCairnBrand.accent).padding(.top, 6) }
                    Label("Live vehicle clear commands are not implemented. Save the fault report and follow the target-specific service procedure before clearing ECM or TCM history.", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(DieselCairnBrand.warning).padding(.top, 10)
                }
                SurfaceCard {
                    SectionEyebrow(text: "Current data stream")
                    ForEach(RE300Parameter.allCases) { parameter in
                        HStack {
                            Text(parameter.rawValue)
                            Spacer()
                            if sim.virtualAdapterConnected, let reading = sim.readings[parameter] {
                                Text("\(reading.value.formatted(.number.precision(.fractionLength(0...1)))) \(parameter.unit)").monospacedDigit().foregroundStyle(.white.opacity(0.75))
                            }
                        }.font(.subheadline).padding(.vertical, 9)
                        if parameter != RE300Parameter.allCases.last { Divider().overlay(.white.opacity(0.08)) }
                    }
                }
            }.padding(26).frame(maxWidth: 900).frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Diagnostics")
    }

    private var faultInputs: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text("SPN · 0–524287").font(.caption).foregroundStyle(DieselCairnBrand.muted)
                TextField("SPN", text: $faultSPN)
                    .textFieldStyle(.roundedBorder)
#if os(iOS)
                    .keyboardType(.numberPad)
#endif
            }.frame(maxWidth: 140, alignment: .leading)
            Stepper("FMI \(faultFMI)", value: $faultFMI, in: 0...31)
                .frame(maxWidth: 155)
        }
    }

    private var faultActions: some View {
        HStack(spacing: 10) {
            Button("Send test fault") {
                do {
                    guard let parsedSPN else { throw VirtualBusError.invalidFrame }
                    let fault = try sim.sendSyntheticFault(spn: parsedSPN, fmi: UInt8(faultFMI))
                    faultStatus = "SIMULATOR received \(fault.code)"
                } catch { faultStatus = error.localizedDescription }
            }
            .buttonStyle(.borderedProminent)
            .tint(DieselCairnBrand.actionFill)
            .disabled(!sim.virtualAdapterConnected || parsedSPN == nil)
            Button("Clear simulator faults", role: .destructive) {
                sim.clearSimulatorFaults()
                faultStatus = "Synthetic fault list cleared · SIMULATOR"
            }
            .buttonStyle(.bordered)
            .disabled(!sim.virtualAdapterConnected)
        }
    }

    private func faultRow(_ fault: DiagnosticFault, state: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(fault.code).font(.headline.monospaced())
                StatusPill(text: state, color: state == "ACTIVE" ? DieselCairnBrand.warning : DieselCairnBrand.muted)
                Spacer()
                if let occurrenceCount = fault.occurrenceCount { Text("OC \(occurrenceCount)").font(.caption.monospaced()).foregroundStyle(DieselCairnBrand.muted) }
            }
            Text(fault.description).font(.subheadline).foregroundStyle(.white.opacity(0.8))
            Text("\(fault.module) · J1939 DM1/DM2").font(.caption2).foregroundStyle(.white.opacity(0.48))
        }.frame(maxWidth: .infinity, alignment: .leading).padding(10).background(.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct VehicleProfileView: View {
    @Binding var profile: VehicleProfile
    @State private var decoding = false
    @State private var decodeMessage: String?
    @State private var decodeSucceeded = false
    @State private var confirmVINSend = false

    private let fieldColumns = [GridItem(.adaptive(minimum: 220), alignment: .leading)]
    private var vinLength: Int { VINDecoder.unformattedVIN(profile.vin).count }
    private var vinCanDecode: Bool { (try? VINDecoder.validatedVIN(profile.vin)) != nil }
    private var vinHint: String {
        if vinLength == 0 { return "Enter the 17-character VIN from the vehicle label." }
        if vinLength != 17 { return "VIN must contain 17 characters. This entry has \(vinLength)." }
        if !vinCanDecode { return VINDecodeError.invalidCharacters.localizedDescription }
        return "Look up basic vehicle details using NHTSA vPIC."
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SurfaceCard {
                    HStack(spacing: 12) {
                        BrandMark(size: 40)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("RE300 · PB305 school bus").font(.headline)
                            Text("Profile saved locally on this device").font(.caption).foregroundStyle(DieselCairnBrand.muted)
                        }
                        Spacer()
                    }
                }
                SurfaceCard {
                    SectionEyebrow(text: "VEHICLE IDENTITY")
                    LazyVGrid(columns: fieldColumns, alignment: .leading, spacing: 12) {
                        profileField("VIN · 17 characters", text: $profile.vin, identifier: "vehicle-vin")
                            .autocorrectionDisabled()
#if os(iOS)
                            .textInputAutocapitalization(.characters)
#endif
                        profileField("Model year", text: $profile.year)
                    }
                    HStack(alignment: .top, spacing: 12) {
                        Button { confirmVINSend = true } label: {
                            Label("Decode VIN", systemImage: "barcode.viewfinder")
                        }
                        .disabled(decoding || !vinCanDecode)
                        .confirmationDialog("Send VIN to NHTSA vPIC?", isPresented: $confirmVINSend, titleVisibility: .visible) {
                            Button("Send VIN and decode") { Task { await decodeVIN() } }
                            Button("Cancel", role: .cancel) { }
                        } message: {
                            Text("DieselCairn will send this VIN and model year to the public NHTSA VIN decoder over HTTPS. The result only fills basic vehicle details; module IDs and calibrations still need to be verified.")
                        }
                        if decoding {
                            ProgressView("Looking up VIN with NHTSA…").controlSize(.small)
                        } else if let decodeMessage {
                            Text(decodeMessage).font(.caption).foregroundStyle(decodeSucceeded ? DieselCairnBrand.success : DieselCairnBrand.warning).fixedSize(horizontal: false, vertical: true)
                        } else {
                            Text(vinHint).font(.caption)
                                .foregroundStyle(!vinCanDecode && vinLength > 0 ? DieselCairnBrand.warning : DieselCairnBrand.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }.padding(.vertical, 4)
                    Divider()
                    LazyVGrid(columns: fieldColumns, alignment: .leading, spacing: 12) {
                        profileField("Make", text: $profile.make)
                        profileField("Series badge", text: $profile.model)
                        profileField("Owner / factory model number", text: $profile.vinDecodedModel)
                        profileField("NHTSA-reported model code", text: $profile.vinReportedModel)
                        profileField("NHTSA series", text: $profile.vinDecodedSeries)
                        profileField("NHTSA transmission style", text: $profile.vinTransmissionStyle)
                        profileField("Former fleet operator · owner reported", text: $profile.fleetOperator)
                        profileField("Fleet number · owner reported", text: $profile.fleetNumber)
                    }
                    Text("RE300 is the rear-engine series badge; PB305 is the school-bus model number. Confirm the factory label and VIN result together.")
                        .font(.caption).foregroundStyle(DieselCairnBrand.muted).padding(.top, 8)
                }
                SurfaceCard {
                    SectionEyebrow(text: "ENGINE / ECM IDENTIFIERS")
                    LazyVGrid(columns: fieldColumns, alignment: .leading, spacing: 12) {
                        profileField("Engine", text: $profile.engine)
                        profileField("Block casting mark · not serial", text: $profile.engineBlockCastingMark)
                        profileField("Engine serial number", text: $profile.engineSerial)
                        profileField("ECM serial / part number", text: $profile.engineECMSerial)
                        profileField("ECM calibration ID / code", text: $profile.engineCalibrationID)
                    }.padding(.top, 10)
                    Text("The visible block mark 18502 is recorded as a casting mark only. It does not identify the individual engine; use the engine serial/data plate for that.")
                        .font(.caption).foregroundStyle(DieselCairnBrand.muted).padding(.top, 8)
                }
                SurfaceCard {
                    SectionEyebrow(text: "TRANSMISSION / TCM IDENTIFIERS")
                    LazyVGrid(columns: fieldColumns, alignment: .leading, spacing: 12) {
                        profileField("Allison series · owner reported", text: $profile.transmissionSeries)
                        profileField("Transmission model · owner reported", text: $profile.transmissionModel)
                        profileField("Transmission serial number", text: $profile.transmissionSerial)
                        profileField("TCM serial / part number", text: $profile.tcmSerial)
                        profileField("TCM calibration ID / CIN", text: $profile.transmissionCalibrationID)
                    }.padding(.top, 10)
                    Text("Owner reports an Allison 3000 Series 3000PTS. Confirm the transmission nameplate and TCM identity before selecting target-specific procedures or calibrations.")
                        .font(.caption).foregroundStyle(DieselCairnBrand.muted).padding(.top, 10)
                }
                SurfaceCard {
                    SectionEyebrow(text: "SERVICE NOTES")
                    TextEditor(text: $profile.notes)
                        .accessibilityLabel("Service notes")
                        .frame(minHeight: 100)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .background(.black.opacity(0.16), in: RoundedRectangle(cornerRadius: 8))
                        .padding(.top, 8)
                }
                SurfaceCard {
                    Label("VIN decoding fills basic vehicle fields when NHTSA has submitted data. Verify fields against vehicle labels and module reports before building a flash project.", systemImage: "checkmark.shield")
                        .font(.caption).foregroundStyle(DieselCairnBrand.muted)
                    Text("Decode source: \(profile.vinDecodeSource)").font(.caption2).foregroundStyle(DieselCairnBrand.muted).padding(.top, 6).textSelection(.enabled)
                }
            }
            .padding(20)
            .frame(maxWidth: 920)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Vehicle profile")
        .onChange(of: profile.vin) { _ in decodeMessage = nil }
        .onChange(of: profile.year) { _ in
            if !decodeSucceeded { decodeMessage = nil }
        }
    }

    private func profileField(_ label: String, text: Binding<String>, identifier: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.caption.weight(.medium)).foregroundStyle(DieselCairnBrand.muted)
            TextField(label, text: text, prompt: Text(""))
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(label)
                .accessibilityIdentifier(identifier ?? label)
        }
    }

    @MainActor private func decodeVIN() async {
        guard let requestVIN = try? VINDecoder.validatedVIN(profile.vin) else { return }
        let requestYear = profile.year
        decoding = true
        decodeSucceeded = false
        decodeMessage = nil
        defer { decoding = false }
        do {
            let decoded = try await VINDecoder.decode(
                requestVIN,
                modelYear: Int(requestYear.trimmingCharacters(in: .whitespacesAndNewlines))
            )
            guard (try? VINDecoder.validatedVIN(profile.vin)) == requestVIN, profile.year == requestYear else { return }
            let reportedModelCode = decoded.model.trimmingCharacters(in: .whitespacesAndNewlines)
            let confirmedModelCode = profile.vinDecodedModel.trimmingCharacters(in: .whitespacesAndNewlines)
            let modelCodeMismatch = !reportedModelCode.isEmpty && !confirmedModelCode.isEmpty &&
                reportedModelCode.caseInsensitiveCompare(confirmedModelCode) != .orderedSame
            if !reportedModelCode.isEmpty { profile.vinReportedModel = reportedModelCode }
            if modelCodeMismatch {
                profile.vinDecodeSource = "Owner-confirmed \(confirmedModelCode) retained; NHTSA reports \(reportedModelCode) · verify VIN and factory label · \(decoded.source)"
                decodeMessage = "Model-code mismatch: VIN reports \(reportedModelCode); retained \(confirmedModelCode). Verify VIN characters 4–5 and the factory label."
                decodeSucceeded = false
            } else {
                if !decoded.modelYear.isEmpty { profile.year = decoded.modelYear }
                if !decoded.make.isEmpty { profile.make = decoded.make }
                if !reportedModelCode.isEmpty { profile.vinDecodedModel = reportedModelCode }
                if !decoded.series.isEmpty { profile.vinDecodedSeries = decoded.series }
                if !decoded.transmissionStyle.isEmpty { profile.vinTransmissionStyle = decoded.transmissionStyle }
                if !decoded.engine.isEmpty { profile.engine = decoded.engine }
                profile.vinDecodeSource = decoded.source
                decodeMessage = "VIN fields updated · \([reportedModelCode, decoded.series].filter { !$0.isEmpty }.joined(separator: " / ")) · verify physical bus and module data"
                decodeSucceeded = true
            }
        } catch {
            guard (try? VINDecoder.validatedVIN(profile.vin)) == requestVIN, profile.year == requestYear else { return }
            decodeMessage = error.localizedDescription
        }
    }
}

private struct BenchSimulatorView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject var sim: DiagnosticSimulator
    @State private var showingTraceImporter = false
    @State private var showingTraceExporter = false
    @State private var traceDocument = FlashPackageDocument()
    @State private var traceError: String?
    @State private var manualPGN = "F005"
    @State private var manualSource = "04"
    @State private var manualPriority = "6"
    @State private var manualPayload = "FE FF FF FE 20 31 20 31"
    @State private var manualFrameStatus: String?
    @State private var manualFrameError = false
    @State private var manualMID = "80"
    @State private var manualJ1587Data = "10 2A"
    @State private var j1587Status: String?
    @State private var j1587StatusIsError = false

    private var compactControls: Bool { horizontalSizeClass == .compact || dynamicTypeSize.isAccessibilitySize }
    private var modeledRates: String {
        guard sim.isRunning else { return "Stopped" }
        return compactControls ? "ECM 20 Hz\nTCM 10 Hz" : "ECM 20 Hz · TCM 10 Hz"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionEyebrow(text: "Software / firmware bench")
                        Text("Datalink simulator").font(.largeTitle.bold())
                        Text("Synthetic J1939 + J1587 traffic · isolated from the vehicle bus")
                            .font(.subheadline).foregroundStyle(DieselCairnBrand.success)
                    }
                    Spacer()
                    BrandMark(size: 46)
                }
                SurfaceCard {
                    if compactControls {
                        VStack(alignment: .leading, spacing: 10) {
                            scenarioDescription
                            scenarioPicker.pickerStyle(.menu)
                            sessionActions
                        }
                    } else {
                        HStack {
                            scenarioDescription
                            Spacer()
                            sessionActions
                        }
                        scenarioPicker.pickerStyle(.segmented).padding(.top, 12)
                    }
                    Toggle("Virtual ECM transmits DM1 fault (SPN 110 · FMI 0)", isOn: $sim.injectDemoFault).tint(DieselCairnBrand.accent).padding(.top, 8)
                }
                let metricColumns = compactControls
                    ? [GridItem(.adaptive(minimum: 145), alignment: .leading)]
                    : Array(repeating: GridItem(.flexible(), alignment: .leading), count: 3)
                LazyVGrid(columns: metricColumns, spacing: 12) {
                    BenchMetric(title: "Frames processed", value: sim.framesReceived.formatted())
                    BenchMetric(title: "Modeled rates", value: modeledRates)
                    BenchMetric(title: "Active virtual faults", value: sim.virtualAdapterConnected ? sim.faults.count.formatted() : "—")
                    BenchMetric(title: "Adapter RX / TX", value: "\(sim.adapterFramesReceived) / \(sim.adapterFramesSent)")
                    BenchMetric(title: "Transport errors", value: sim.transportErrors.formatted())
                }
                SurfaceCard {
                    SectionEyebrow(text: "J1708 / J1587 VIRTUAL LINK")
                    Text("Software fixture · 9,600 baud · 8N1 · separate from J1939 CAN")
                        .font(.caption).foregroundStyle(.white.opacity(0.58)).padding(.top, 4)
                    Text("Build a J1587 message from MID and raw PID/data bytes. DieselCairn calculates the checksum and routes it through the adapter packet codec. This does not emulate electrical signaling or prove J1708 firmware timing.")
                        .font(.caption).foregroundStyle(.white.opacity(0.58)).padding(.top, 2)
                    HStack {
                        TextField("MID hex", text: $manualMID).textFieldStyle(.roundedBorder).frame(width: 110)
                        TextField("PID/data bytes (hex)", text: $manualJ1587Data).textFieldStyle(.roundedBorder)
                    }.padding(.top, 8)
                    Stepper("Idle-high bits: \(sim.simulatedJ1708IdleBits)", value: $sim.simulatedJ1708IdleBits, in: 0...20)
                    Stepper("Priority class: \(sim.simulatedJ1708Priority)", value: $sim.simulatedJ1708Priority, in: 1...8)
                    Button("Send J1587 message to virtual link") { transmitManualJ1587() }
                        .buttonStyle(.borderedProminent).tint(DieselCairnBrand.actionFill).disabled(!sim.virtualAdapterConnected)
                    if let j1587Status {
                        Text(j1587Status).font(.caption.monospaced()).foregroundStyle(j1587StatusIsError ? DieselCairnBrand.warning : DieselCairnBrand.success)
                    }
                    if let message = sim.recentJ1587Messages.first {
                        Text("Latest SIMULATOR message · MID \(String(format: "%02X", message.mid)) · \(message.bytes.map { String(format: "%02X", $0) }.joined(separator: " "))")
                            .font(.caption.monospaced()).textSelection(.enabled)
                    } else {
                        Text("No J1587 messages received.").font(.caption).foregroundStyle(.white.opacity(0.48))
                    }
                }
                SurfaceCard {
                    SectionEyebrow(text: "MANUAL FRAME INJECTION")
                    Text("Construct and send a classic-CAN J1939 frame onto the virtual bus. It will cross the virtual adapter codec before DieselCairn sees it.")
                        .font(.caption).foregroundStyle(.white.opacity(0.58)).padding(.top, 4)
                    HStack(spacing: 8) {
                        TextField("PGN hex", text: $manualPGN).textFieldStyle(.roundedBorder).frame(minWidth: 75)
                        TextField("SA hex", text: $manualSource).textFieldStyle(.roundedBorder).frame(width: 72)
                        TextField("Prio", text: $manualPriority).textFieldStyle(.roundedBorder).frame(width: 64)
                    }.padding(.top, 8)
                    TextField("Payload bytes (hex, space separated)", text: $manualPayload).textFieldStyle(.roundedBorder).font(.system(.body, design: .monospaced))
                    Button("Send frame to virtual bus") { transmitManualFrame() }
                        .buttonStyle(.borderedProminent).tint(DieselCairnBrand.actionFill).disabled(!sim.virtualAdapterConnected)
                    if let manualFrameStatus {
                        Text(manualFrameStatus).font(.caption.monospaced()).foregroundStyle(manualFrameError ? DieselCairnBrand.warning : DieselCairnBrand.success)
                    }
                }
                SurfaceCard {
                    HStack { SectionEyebrow(text: "Recent raw frames"); Spacer(); Text("29-bit J1939 · classic CAN").font(.caption2).foregroundStyle(.white.opacity(0.5)) }
                    HStack {
                        Button("Export trace") { exportTrace() }
                            .buttonStyle(.bordered).disabled(sim.recentFrames.isEmpty)
                        Button("Replay fixture…") { showingTraceImporter = true }.buttonStyle(.bordered)
                        if sim.isReplayMode { StatusPill(text: "REPLAY", color: DieselCairnBrand.accent) }
                    }.padding(.vertical, 7)
                    if let traceError { Text(traceError).font(.caption).foregroundStyle(DieselCairnBrand.accent) }
                    if sim.recentFrames.isEmpty {
                        Text("Run the scenario to create frames.").font(.subheadline).foregroundStyle(.white.opacity(0.55)).padding(.vertical, 24)
                    } else {
                        ForEach(Array(sim.recentFrames.prefix(24).enumerated()), id: \.offset) { _, frame in
                            HStack(spacing: 10) {
                                Text(String(format: "%08X", frame.identifier)).font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(DieselCairnBrand.success).frame(width: 82, alignment: .leading)
                                Text("PGN \(frame.pgn.formatted())").font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(0.58)).frame(width: 70, alignment: .leading)
                                Text(frame.payload.map { String(format: "%02X", $0) }.joined(separator: " ")).font(.system(size: 10, design: .monospaced)).foregroundStyle(.white.opacity(0.78)).lineLimit(1)
                                Spacer(minLength: 0)
                            }.padding(.vertical, 7)
                            Divider().overlay(.white.opacity(0.07))
                        }
                    }
                }
                SurfaceCard {
                    HStack {
                        SectionEyebrow(text: "Reassembled J1939 messages")
                        Spacer()
                        Text("BAM · up to 1,785 bytes").font(.caption2).foregroundStyle(.white.opacity(0.5))
                    }
                    if sim.recentTransportMessages.isEmpty {
                        Text("No broadcast multi-packet messages received.")
                            .font(.caption).foregroundStyle(.white.opacity(0.5)).padding(.vertical, 8)
                    } else {
                        ForEach(Array(sim.recentTransportMessages.prefix(12).enumerated()), id: \.offset) { _, message in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text("PGN \(message.pgn.formatted()) · SA \(String(format: "%02X", message.sourceAddress))")
                                    Spacer()
                                    Text(message.source.rawValue)
                                }.font(.caption.weight(.semibold).monospaced()).foregroundStyle(DieselCairnBrand.success)
                                Text(message.payload.map { String(format: "%02X", $0) }.joined(separator: " "))
                                    .font(.caption2.monospaced()).foregroundStyle(.white.opacity(0.75)).textSelection(.enabled)
                            }.padding(.vertical, 7)
                            Divider().overlay(.white.opacity(0.07))
                        }
                    }
                    Text("Receive-side BAM reassembly only. Connection-managed RTS/CTS is not implemented.")
                        .font(.caption2).foregroundStyle(.white.opacity(0.45)).padding(.top, 5)
                }
                SurfaceCard {
                    Label("Hardware emulation limits", systemImage: "info.circle.fill").font(.headline).foregroundStyle(DieselCairnBrand.accent)
                    Text("This fixture tests app decoding and UI flow. It does not model MCP2515 registers, USB/MPSSE timing, BLE fragmentation, transceiver electrical faults, or real ECM/TCM programming. Those need matching emulators or bench hardware.")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.64)).padding(.top, 6)
                }
            }.padding(26).frame(maxWidth: 1000).frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("CAN / J1708 bench")
        .fileImporter(isPresented: $showingTraceImporter, allowedContentTypes: [.json], allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first else { return }
                let hasAccess = url.startAccessingSecurityScopedResource()
                defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
                let fixture = try CanTraceFixture.decode(Data(contentsOf: url))
                guard fixture.format == "DieselCairn CAN Trace", fixture.version == 1,
                      !fixture.frames.isEmpty,
                      fixture.frames.allSatisfy({ $0.identifier <= 0x1FFF_FFFF && $0.payload.count <= 8 }) else {
                    throw TraceFailure.invalid
                }
                sim.loadReplay(fixture.frames)
                traceError = nil
            } catch { traceError = error.localizedDescription }
        }
        .fileExporter(isPresented: $showingTraceExporter, document: traceDocument, contentType: .json, defaultFilename: "DieselCairn-CANTrace") { result in
            if case .failure(let error) = result { traceError = error.localizedDescription }
        }
    }

    private var scenarioDescription: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Scenario").font(.headline)
            Text("Start isolated virtual J1939 and J1708/J1587 links. Synthetic nodes emit through the virtual adapter transport before DieselCairn decodes them.")
                .font(.caption).foregroundStyle(.white.opacity(0.58))
        }
    }

    private var scenarioPicker: some View {
        Picker("Scenario", selection: $sim.scenario) {
            ForEach(SimulatorScenario.allCases) { scenario in Text(scenario.rawValue).tag(scenario) }
        }
        .labelsHidden()
    }

    private var sessionActions: some View {
        HStack {
            Button(sim.isRunning ? "Stop session" : "Start virtual session") { sim.toggleRunning() }
                .buttonStyle(.borderedProminent).tint(DieselCairnBrand.actionFill)
            Button("Reset") { sim.reset() }.buttonStyle(.bordered)
        }
    }

    private func exportTrace() {
        do {
            let frames = sim.recentFrames.sorted { $0.timestamp < $1.timestamp }
            let fixture = CanTraceFixture(scenario: sim.isReplayMode ? "Imported replay" : sim.scenario.rawValue, frames: frames)
            traceDocument = FlashPackageDocument(data: try fixture.encoded())
            traceError = nil
            showingTraceExporter = true
        } catch { traceError = error.localizedDescription }
    }

    private func transmitManualFrame() {
        do {
            guard let pgn = UInt32(manualPGN.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "0x", with: "", options: .caseInsensitive), radix: 16),
                  let source = UInt8(manualSource.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "0x", with: "", options: .caseInsensitive), radix: 16),
                  let priority = UInt8(manualPriority),
                  let bytes = parseHexBytes(manualPayload), bytes.count <= 8 else {
                throw VirtualBusError.invalidFrame
            }
            let frame = try sim.sendManualFrame(pgn: pgn, sourceAddress: source, priority: priority, payload: bytes)
            manualFrameStatus = "Transmitted \(String(format: "%08X", frame.identifier)) · PGN \(frame.pgn) · \(bytes.count) bytes"
            manualFrameError = false
        } catch {
            manualFrameStatus = error.localizedDescription
            manualFrameError = true
        }
    }

    private func transmitManualJ1587() {
        do {
            guard let mid = UInt8(manualMID.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "0x", with: "", options: .caseInsensitive), radix: 16) else {
                throw J1587Error.invalidFrame
            }
            let tokens = manualJ1587Data.split(whereSeparator: { $0.isWhitespace || $0 == "," })
            guard tokens.count <= 19 else { throw J1587Error.tooLong }
            var data: [UInt8] = []
            for token in tokens {
                guard let byte = UInt8(token.replacingOccurrences(of: "0x", with: "", options: .caseInsensitive), radix: 16) else {
                    throw J1587Error.invalidFrame
                }
                data.append(byte)
            }
            let message = try sim.sendManualJ1587(mid: mid, data: data)
            j1587Status = "J1587 SIMULATOR · MID \(String(format: "%02X", message.mid)) · \(message.bytes.count) bytes incl. checksum"
            j1587StatusIsError = false
        } catch {
            j1587Status = error.localizedDescription
            j1587StatusIsError = true
        }
    }

    private func parseHexBytes(_ text: String) -> [UInt8]? {
        let components = text.split(whereSeparator: { $0.isWhitespace || $0 == "," })
        guard components.count <= 8 else { return nil }
        var bytes: [UInt8] = []
        for token in components {
            guard let byte = UInt8(token.replacingOccurrences(of: "0x", with: "", options: .caseInsensitive), radix: 16) else { return nil }
            bytes.append(byte)
        }
        return bytes
    }

    private enum TraceFailure: LocalizedError {
        case invalid
        var errorDescription: String? { "This file is not a supported DieselCairn CAN trace." }
    }
}

private struct BenchMetric: View {
    let title: String
    let value: String
    var body: some View {
        SurfaceCard {
            VStack(alignment: .leading, spacing: 8) {
                Text(title.uppercased())
                    .font(.caption2.weight(.semibold).monospaced())
                    .tracking(0.65)
                    .foregroundStyle(DieselCairnBrand.muted)
                Text(value)
                    .font(.system(.callout, design: .rounded).weight(.bold).monospacedDigit())
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .topLeading)
        }
    }
}

private struct FlashStudioView: View {
    let profile: VehicleProfile
    @ObservedObject var simulator: DiagnosticSimulator
    @ObservedObject var session: FlashStudioSession
    @State private var module = "Engine ECM"
    @State private var fileName = ""
    @State private var payload: Data?
    @State private var notes = ""
    @State private var operatorIdentifier = ""
    @State private var simulatorConsent = false
    @State private var importError: String?
    @State private var showingImporter = false
    @State private var showingExporter = false
    @State private var packageDocument = FlashPackageDocument()
    @State private var packageError: String?
    @State private var runTask: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SectionEyebrow(text: "Offline project builder · RE300")
                Text("Build an auditable project for an unverified ECM or TCM calibration file. The project records the original payload and its SHA-256 fingerprint.")
                    .foregroundStyle(.white.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
                SurfaceCard {
                    SectionEyebrow(text: "Target record")
                    Text("\(profile.year) \(profile.make) \(profile.model)").font(.headline).padding(.top, 5)
                    Text("VIN \(profile.vin.isEmpty ? "not entered" : profile.vin)").font(.caption).foregroundStyle(.white.opacity(0.6))
                    Picker("Module", selection: $module) { Text("Engine ECM").tag("Engine ECM"); Text("Transmission TCM").tag("Transmission TCM") }.pickerStyle(.segmented).padding(.top, 8)
                    Text(module == "Engine ECM" ? "ECM ID: \(profile.engineECMSerial.isEmpty ? "not recorded" : profile.engineECMSerial)  ·  Cal: \(profile.engineCalibrationID.isEmpty ? "not recorded" : profile.engineCalibrationID)" : "TCM ID: \(profile.tcmSerial.isEmpty ? "not recorded" : profile.tcmSerial)  ·  Cal: \(profile.transmissionCalibrationID.isEmpty ? "not recorded" : profile.transmissionCalibrationID)")
                        .font(.caption).foregroundStyle(.white.opacity(0.55)).textSelection(.enabled)
                }
                SurfaceCard {
                    SectionEyebrow(text: "Source image")
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(fileName.isEmpty ? "No image selected" : fileName).font(.headline).lineLimit(1)
                            Text(payload.map { ByteCountFormatter.string(fromByteCount: Int64($0.count), countStyle: .file) } ?? "Opaque project/simulator bytes · no OEM format parser is implemented")
                                .font(.caption).foregroundStyle(.white.opacity(0.58))
                        }
                        Spacer()
                        Button("Choose file…") { showingImporter = true }
                            .buttonStyle(.borderedProminent).tint(DieselCairnBrand.actionFill)
                    }
                    if let payload {
                        Text("SHA-256  \(SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined())")
                            .font(.system(size: 10, design: .monospaced)).foregroundStyle(DieselCairnBrand.success).textSelection(.enabled)
                    }
                    if let importError { Text(importError).font(.caption).foregroundStyle(DieselCairnBrand.accent) }
                }
                SurfaceCard {
                    SectionEyebrow(text: "Build project")
                    TextField("Operator notes, source, and intended service action", text: $notes, axis: .vertical).lineLimit(3...6).textFieldStyle(.roundedBorder).padding(.top, 6)
                    Button { buildPackage() } label: { Label("Build flash project", systemImage: "shippingbox.fill") }
                        .buttonStyle(.borderedProminent).tint(DieselCairnBrand.actionFill)
                        .disabled(payload?.isEmpty ?? true).padding(.top, 6)
                    if let packageError { Text(packageError).font(.caption).foregroundStyle(DieselCairnBrand.accent) }
                }
                SurfaceCard {
                    HStack {
                        SectionEyebrow(text: "SIMULATOR REFLASH DRY RUN")
                        Spacer()
                        StatusPill(
                            text: session.authorizationState.rawValue.uppercased(),
                            color: session.authorizationState == .approved ? DieselCairnBrand.success : DieselCairnBrand.muted
                        )
                    }
                    Label("SIMULATOR — no vehicle write", systemImage: "shield.lefthalf.filled")
                        .font(.headline)
                        .foregroundStyle(DieselCairnBrand.accent)
                        .padding(.top, 6)
                    Text("This workflow records a synthetic administrative-authorization fixture for one exact module target and exercises backup, dry-run programming, readback verification, rollback, and audit logging entirely in memory. The TCM bench node is a generic fixture, not an Allison emulator. This workflow does not perform a seed/key exchange or authenticate to Navistar/Allison software.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.66))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 6)

                    if let target {
                        Text("Exact target  ·  \(target.module.displayName)  ·  \(target.moduleSerial)  ·  Cal \(target.calibrationID)")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.58))
                            .textSelection(.enabled)
                            .padding(.top, 7)
                        Text("Target identifier  ·  \(target.identifier)")
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.52))
                            .textSelection(.enabled)
                            .padding(.top, 3)
                    } else {
                        Label(targetIdentityError ?? "Exact target identity is unresolved.", systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(DieselCairnBrand.accent)
                            .padding(.top, 7)
                    }

                    Button {
                        if let target { session.recordSimulatorAuthorization(target: target) }
                    } label: {
                        Label("Record simulator authorization fixture", systemImage: "person.badge.key")
                    }
                    .buttonStyle(.bordered)
                    .disabled(target == nil || session.authorizationState == .approved)
                    .padding(.top, 8)

                    if let plan = session.programPlan {
                        Text("Plan digest  ·  \(plan.digest)")
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.52))
                            .textSelection(.enabled)
                            .padding(.top, 8)
                        ForEach(plan.steps, id: \.identifier) { step in
                            Text("• \(step.summary)")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.64))
                        }
                        ForEach(plan.risks, id: \.self) { risk in
                            Text("Risk · \(risk)")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.58))
                        }
                    } else if !session.planBlockers.isEmpty {
                        ForEach(session.planBlockers, id: \.self) { blocker in
                            Text("• \(blocker)")
                                .font(.caption)
                                .foregroundStyle(DieselCairnBrand.accent)
                        }
                    }

                    TextField("Operator identifier", text: $operatorIdentifier)
                        .textFieldStyle(.roundedBorder)
                        .padding(.top, 8)
                    Toggle("I approve the displayed simulator plan, target, payload digest, risks, and simulator-only dry run", isOn: $simulatorConsent)
                        .tint(DieselCairnBrand.accent)
                        .disabled(session.programPlan == nil)
                        .padding(.top, 6)
                    Button {
                        runSimulatorDryRun()
                    } label: {
                        Label(session.dryRunState == .running ? "Running simulator dry run…" : "Run simulator dry run", systemImage: "play.circle.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(DieselCairnBrand.actionFill)
                    .disabled(
                        target == nil
                            || payload?.isEmpty != false
                            || session.authorizationState != .approved
                            || session.programPlan == nil
                            || operatorIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || !simulatorConsent
                            || session.dryRunState == .running
                    )
                    .padding(.top, 7)

                    if !session.lastMessage.isEmpty {
                        Text(session.lastMessage)
                            .font(.caption)
                            .foregroundStyle(session.dryRunState == .completed ? DieselCairnBrand.success : .white.opacity(0.66))
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 7)
                    }

                    if let report = session.preflightReport {
                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(report.safetyGates, id: \.kind.rawValue) { gate in
                                let isPending = !gate.passed && gate.gate.status == .pending && gate.blockers.isEmpty
                                Label(
                                    gate.passed
                                        ? "Gate passed: \(gate.kind.rawValue)"
                                        : (isPending ? "Gate pending: \(gate.kind.rawValue)" : "Gate blocked: \(gate.kind.rawValue)"),
                                    systemImage: gate.passed
                                        ? "checkmark.circle.fill"
                                        : (isPending ? "clock.fill" : "xmark.octagon.fill")
                                )
                                .font(.caption)
                                .foregroundStyle(gate.passed ? DieselCairnBrand.success : (isPending ? DieselCairnBrand.muted : DieselCairnBrand.accent))
                            }
                            ForEach(report.blockers, id: \.self) { blocker in
                                Text("• \(blocker)")
                                    .font(.caption)
                                    .foregroundStyle(DieselCairnBrand.accent)
                            }
                        }
                        .padding(.top, 7)
                    }

                    if let log = session.operationLog {
                        Text("Audit  ·  \(log.finalState.rawValue)  ·  SHA-256 \(log.logDigest)")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.58))
                            .textSelection(.enabled)
                            .padding(.top, 7)
                        Text("Protocol authentication: \(log.protocolAuthenticationStatus.rawValue). \(log.protocolAuthenticationSummary)")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.58))
                            .padding(.top, 3)
                    }
                }
                SurfaceCard {
                    Label("Project is not yet an executable flash program", systemImage: "exclamationmark.triangle.fill").font(.headline).foregroundStyle(DieselCairnBrand.accent)
                    Text("No live ECM/TCM write path is implemented. Confirmed module identity, a matching authorized calibration, a documented module programming protocol, supported adapter firmware, a recovery procedure, and validated bench/vehicle tests remain unresolved. A VIN alone cannot establish calibration compatibility.")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.66)).padding(.top, 6)
                }
            }.padding(26).frame(maxWidth: 900).frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("Flash Studio")
        .onChange(of: target?.identifier) { _ in
            runTask?.cancel()
            simulatorConsent = false
            session.clearAuthorization()
        }
        .onChange(of: payload) { _ in
            runTask?.cancel()
            simulatorConsent = false
            session.invalidateSimulatorResults()
        }
        .onChange(of: operatorIdentifier) { _ in
            runTask?.cancel()
            simulatorConsent = false
            session.invalidateSimulatorAudit()
        }
        .task(id: planRequestID) {
            guard let payload, let target else { return }
            let artifact = ReflashPayload(
                fileName: fileName.isEmpty ? "payload.bin" : fileName,
                bytes: payload
            )
            await session.prepareSimulatorPlan(payload: artifact, target: target)
        }
        .onDisappear {
            runTask?.cancel()
        }
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.data], allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first else { return }
                let hasAccess = url.startAccessingSecurityScopedResource()
                defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url, options: .mappedIfSafe)
                guard !data.isEmpty else { throw ImportFailure.empty }
                guard data.count <= 64 * 1024 * 1024 else { throw ImportFailure.tooLarge }
                payload = data
                fileName = url.lastPathComponent
                importError = nil
            } catch { importError = error.localizedDescription }
        }
        .fileExporter(isPresented: $showingExporter, document: packageDocument, contentType: .json, defaultFilename: "DieselCairn-FlashProject") { result in
            if case .failure(let error) = result { packageError = error.localizedDescription }
        }
    }

    private var planRequestID: String? {
        guard let payload, let target else { return nil }
        let digest = SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined()
        return "\(target.identifier):\(digest)"
    }

    private var selectedModuleKind: ReflashModuleKind {
        module == "Transmission TCM" ? .transmissionTCM : .engineECM
    }

    private var target: ReflashTargetIdentity? {
        try? ReflashTargetIdentityBuilder.build(vehicle: profile, module: selectedModuleKind)
    }

    private var targetIdentityError: String? {
        do {
            _ = try ReflashTargetIdentityBuilder.build(vehicle: profile, module: selectedModuleKind)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func runSimulatorDryRun() {
        guard let payload, let target, let plan = session.programPlan else { return }
        let artifact = ReflashPayload(
            fileName: fileName.isEmpty ? "payload.bin" : fileName,
            bytes: payload
        )
        runTask?.cancel()
        runTask = Task {
            await session.runSimulatorDryRun(
                payload: artifact,
                target: target,
                operatorIdentifier: operatorIdentifier.trimmingCharacters(in: .whitespacesAndNewlines),
                operatorConsent: simulatorConsent,
                approvedPlanDigest: plan.digest,
                simulator: simulator
            )
        }
    }

    private func buildPackage() {
        guard let payload else { return }
        do {
            packageDocument = FlashPackageDocument(data: try FlashPackageBuilder.build(vehicle: profile, module: module, filename: fileName, payload: payload, notes: notes))
            packageError = nil
            showingExporter = true
        } catch { packageError = error.localizedDescription }
    }

    private enum ImportFailure: LocalizedError {
        case empty
        case tooLarge

        var errorDescription: String? {
            switch self {
            case .empty: "The selected source file is empty."
            case .tooLarge: "For this first builder version, source files must be 64 MB or smaller."
            }
        }
    }
}

private struct AdapterView: View {
    @ObservedObject var sim: DiagnosticSimulator
    let disconnect: () -> Void
    let openVirtualHardware: () -> Void
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SectionEyebrow(text: "Hardware pathways")
                Text("Adapter setup").font(.largeTitle.bold())
                SurfaceCard {
                    Label(sim.virtualAdapterConnected ? "Virtual adapter connected" : "No adapter connected", systemImage: sim.virtualAdapterConnected ? "checkmark.circle.fill" : "cable.connector").font(.headline).foregroundStyle(sim.virtualAdapterConnected ? DieselCairnBrand.success : DieselCairnBrand.muted)
                    Text("All live paths remain disabled until their transport, receive-only startup, bus timing, error handling, and safe write recovery are validated.")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.62)).padding(.top, 5)
                    if sim.virtualAdapterConnected {
                        Button("Stop virtual adapter", action: disconnect).buttonStyle(.bordered).padding(.top, 8)
                    } else {
                        Button(action: openVirtualHardware) {
                            Label("Open virtual hardware controls", systemImage: "cpu")
                        }.buttonStyle(.bordered).padding(.top, 8)
                    }
                }
                ForEach(AdapterPath.allCases) { path in
                    SurfaceCard {
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: path == .ble ? "dot.radiowaves.left.and.right" : "cable.connector").font(.title2).foregroundStyle(DieselCairnBrand.accent)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(path.rawValue).font(.headline)
                                Text(adapterDescription(path)).font(.subheadline).foregroundStyle(.white.opacity(0.62))
                                Text("NOT VALIDATED").font(.system(size: 9, weight: .bold, design: .rounded)).tracking(1.2).foregroundStyle(DieselCairnBrand.accent).padding(.top, 3)
                            }
                            Spacer()
                        }
                    }
                }
            }.padding(26).frame(maxWidth: 900).frame(maxWidth: .infinity, alignment: .leading)
        }.navigationTitle("Adapters")
    }

    private func adapterDescription(_ path: AdapterPath) -> String {
        switch path {
        case .stm32: "STM32 firmware bridge with external CAN controller/transceiver and a separately validated USB serial interface."
        case .arduino: "Arduino USB CDC bridge with external CAN controller/transceiver; board and SPI pin map must match the selected variant."
        case .ft232h: "FT232H MPSSE-to-SPI host for an external MCP2515 CAN controller and automotive-grade transceiver."
        case .ble: "BLE gateway path for iPhone/iPad; requires a documented GATT protocol and a compatible CAN interface."
        }
    }
}

private struct VirtualHardwareView: View {
    @ObservedObject var sim: DiagnosticSimulator
    private var selectedAdapter: Binding<VirtualAdapterDevice> {
        Binding(get: { sim.selectedAdapter }, set: { sim.selectAdapter($0) })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SectionEyebrow(text: "ISOLATED SOFTWARE BENCH")
                Text("Virtual hardware").font(.largeTitle.bold())
                Text("Model the diagnostic path from ECU node, across a virtual CAN bus, through an adapter transport, and into DieselCairn. This bench cannot access a physical CAN interface.")
                    .foregroundStyle(.white.opacity(0.65)).fixedSize(horizontal: false, vertical: true)

                SurfaceCard {
                    HStack {
                        VStack(alignment: .leading, spacing: 5) {
                            SectionEyebrow(text: "VIRTUAL CONNECTION")
                            Text(sim.virtualAdapterConnected ? "Connected · isolated" : "Stopped · no data")
                                .font(.headline).foregroundStyle(sim.virtualAdapterConnected ? DieselCairnBrand.success : DieselCairnBrand.muted)
                        }
                        Spacer()
                        Button(sim.isRunning ? "Stop" : "Connect") { sim.toggleRunning() }.buttonStyle(.borderedProminent)
                    }
                    Text("Application data is shown only while this virtual session is active. Stopping it drops the virtual link.")
                        .font(.caption).foregroundStyle(.white.opacity(0.58)).padding(.top, 6)
                }

                SurfaceCard {
                    SectionEyebrow(text: "ADAPTER DEVICE MODEL")
                    Picker("Virtual adapter device", selection: selectedAdapter) {
                        ForEach(VirtualAdapterDevice.allCases) { device in Text(device.rawValue).tag(device) }
                    }.pickerStyle(.menu).padding(.top, 8)
                    Picker("Simulated bus bitrate", selection: $sim.busBitrate) {
                        ForEach(SimulatedCANBitrate.allCases) { rate in Text(rate.label).tag(rate) }
                    }.pickerStyle(.segmented).padding(.top, 8)
                    Picker("Adapter CAN bitrate", selection: $sim.bitrate) {
                        ForEach(SimulatedCANBitrate.allCases) { rate in Text(rate.label).tag(rate) }
                    }.pickerStyle(.segmented).padding(.top, 8)
                    Text("The current virtual host link uses DieselCairn protocol v1 framing (COBS + CRC-16). The selected device profile controls the bench's declared hardware type; this software does not execute that board's firmware or emulate MCU registers, USB, BLE RF, SPI timing, or CAN transceiver silicon.")
                        .font(.caption).foregroundStyle(.white.opacity(0.58)).padding(.top, 7)
                }

                SurfaceCard {
                    SectionEyebrow(text: "VIRTUAL ADAPTER DEVICE CONTROLS")
                    Toggle("Adapter MCU powered", isOn: $sim.adapterMCUPowered).tint(DieselCairnBrand.accent).padding(.top, 8)
                    Toggle("CAN controller online", isOn: $sim.canControllerPowered).tint(DieselCairnBrand.accent)
                    Toggle("CAN transceiver connected", isOn: $sim.transceiverConnected).tint(DieselCairnBrand.accent)
                    Toggle("J1708 transceiver connected", isOn: $sim.j1708TransceiverConnected).tint(DieselCairnBrand.accent)
                    Toggle("Adapter firmware running", isOn: $sim.adapterFirmwareRunning).tint(DieselCairnBrand.accent)
                    Text("Turning off the selected protocol's virtual hardware stage blocks that channel. These controls alter software state only; there is no physical simulator node attached yet.")
                        .font(.caption).foregroundStyle(.white.opacity(0.58)).padding(.top, 6)
                }

                SurfaceCard {
                    SectionEyebrow(text: "ECU / TCM NODES")
                    Toggle("MaxxForce engine ECU node", isOn: $sim.ecuNodeOnline).tint(DieselCairnBrand.accent).padding(.top, 8)
                    Toggle("Transmission TCU test node (generic ETC2 profile)", isOn: $sim.tcmNodeOnline).tint(DieselCairnBrand.accent)
                    Toggle("J1587 virtual source node", isOn: $sim.j1587SimulatorNodeOnline).tint(DieselCairnBrand.accent)
                    Stepper("Virtual current gear: \(sim.simulatedGear)", value: $sim.simulatedGear, in: 1...6).padding(.top, 5)
                    Toggle("Engine ECU transmits simulated DM1 fault", isOn: $sim.injectDemoFault).tint(DieselCairnBrand.accent)
                    Text("The transmission test node sends a generic ETC2 frame with a user-selected sample gear. This does not claim Allison TCM compatibility, identify your transmission, or prove that sixth range is supported. VIN-specific calibration, proprietary commands, and flash behavior are not modeled.")
                        .font(.caption).foregroundStyle(.white.opacity(0.58)).padding(.top, 7)
                }

                SurfaceCard {
                    SectionEyebrow(text: "BUS / POWER FAULT INJECTION")
                    HStack { Text("Virtual supply voltage"); Spacer(); Text("\(sim.simulatedSupplyVoltage, specifier: "%.1f") V").monospacedDigit() }
                    Slider(value: $sim.simulatedSupplyVoltage, in: 9...16, step: 0.1).tint(DieselCairnBrand.accent)
                    HStack { Text("Virtual bus load"); Spacer(); Text("\(sim.simulatedBusLoad, specifier: "%.0f") %").monospacedDigit() }
                    Slider(value: $sim.simulatedBusLoad, in: 0...100, step: 1).tint(DieselCairnBrand.accent)
                    Toggle("CAN bus termination present", isOn: $sim.terminationEnabled).tint(DieselCairnBrand.accent)
                    Toggle("Inject adapter transport frame loss", isOn: $sim.injectTransportErrors).tint(DieselCairnBrand.accent)
                    Toggle("Inject J1708 echo collision", isOn: $sim.injectJ1708Collision).tint(DieselCairnBrand.accent)
                    Text("These are software fault controls. The current model does not calculate analog bus voltage, waveform/reflections, arbitration timing, EMC/noise, physical bus-off recovery, or power supply transients.")
                        .font(.caption).foregroundStyle(.white.opacity(0.58)).padding(.top, 7)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), alignment: .leading)], spacing: 12) {
                    BenchMetric(title: "Bus frames", value: sim.recentFrames.count.formatted())
                    BenchMetric(title: "Adapter RX", value: sim.adapterFramesReceived.formatted())
                    BenchMetric(title: "Transport errors", value: sim.transportErrors.formatted())
                }
                SurfaceCard {
                    Label("Simulation fidelity", systemImage: "info.circle.fill").font(.headline).foregroundStyle(DieselCairnBrand.accent)
                    Text("This exercises generated J1939 frames, the virtual adapter packet codec and CRC check, the frame parser, and DieselCairn's shared decoder. It is a protocol/software integration bench—not an ECU firmware emulator, an electrical CAN simulator, or evidence of compatibility with your bus.")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.64)).padding(.top, 6)
                }
            }.padding(26).frame(maxWidth: 900).frame(maxWidth: .infinity, alignment: .leading)
        }.navigationTitle("Virtual hardware")
    }
}
