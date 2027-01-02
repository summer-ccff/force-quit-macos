import AppKit
import SwiftUI

enum ConceptSpec {
    static let width: CGFloat = 1040
    static let height: CGFloat = 680
    static let minWidth: CGFloat = 920
    static let minHeight: CGFloat = 650
    static let statusSymbol = "power"
    static let windowBackground = NSColor(srgbRed: 0.110, green: 0.110, blue: 0.118, alpha: 1)
}

private enum DeskTheme {
    static let canvas = Color(hex: 0x1C1C1E)
    static let sidebar = Color(hex: 0x232325)
    static let surface = Color(hex: 0x2C2C2E)
    static let raised = Color(hex: 0x3A3A3C)
    static let hover = Color(hex: 0x323236)
    static let ink = Color(hex: 0xF5F5F7)
    static let muted = Color(hex: 0xA1A1A6)
    static let faint = Color(hex: 0x6E6E73)
    static let border = Color(hex: 0x48484A)
    static let accent = Color(hex: 0x0A84FF)
    static let accentSoft = Color(hex: 0x0A84FF).opacity(0.12)
    static let danger = Color(hex: 0xFF453A)
    static let warning = Color(hex: 0xFF9F0A)
}

struct ConceptRootView: View {
    @ObservedObject var model: QuitAppsModel
    @StateObject private var metrics = SystemMetricsModel()
    @State private var showMore = ProcessInfo.processInfo.environment["FQ_SHOW_MORE"] == "1"
    @FocusState private var searchFocused: Bool

    var body: some View {
        ZStack {
            DeskTheme.canvas
            HStack(spacing: 0) {
                sidebar
                main
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DeskTheme.canvas)
        .ignoresSafeArea(.container, edges: .top)
        .environment(\.colorScheme, .dark)
        .onAppear {
            model.loadApplications()
            DispatchQueue.main.async { searchFocused = true }
        }
        .onExitCommand { model.cancel() }
    }

    private var sidebar: some View {
        let s = metrics.snapshot
        let estimate = ElectricityEstimate.standard
        let energy = SystemMetricsFormatter.kilowattHours(estimate.kilowattHours(forUptime: s.uptimeSeconds))
        let cost = SystemMetricsFormatter.yuan(estimate.cost(forUptime: s.uptimeSeconds))

        return VStack(alignment: .leading, spacing: 0) {
            DeskMetric(symbol: "internaldrive", label: "Storage", value: SystemMetricsFormatter.precisePercent(s.diskUsageFraction), detail: "Used \(SystemMetricsFormatter.gigabytes(s.diskUsedBytes)) / \(SystemMetricsFormatter.gigabytes(s.diskTotalBytes))", fraction: s.diskUsageFraction, warning: s.storageNeedsAttention).padding(.top, 38)
            DeskMetric(symbol: "memorychip", label: "Memory", value: SystemMetricsFormatter.precisePercent(s.memoryUsageFraction), detail: "Used \(SystemMetricsFormatter.gigabytes(s.memoryUsedBytes)) / \(SystemMetricsFormatter.gigabytes(s.memoryTotalBytes))", fraction: s.memoryUsageFraction, warning: s.memoryCondition != .comfortable).padding(.top, 16)

            Rectangle().fill(DeskTheme.border).frame(height: 1).padding(.vertical, 16)
            HStack(spacing: 10) {
                DeskMiniMetric(symbol: "clock", label: "Uptime", value: SystemMetricsFormatter.uptimeCompact(s.uptimeSeconds), tint: DeskTheme.ink)
                DeskMiniMetric(symbol: "yensign.circle", label: "Est. cost", value: cost, tint: DeskTheme.accent)
            }
            Text("≈ \(energy) · \(Int(estimate.assumedAverageWatts)) W · ¥\(String(format: "%.2f", estimate.yuanPerKilowattHour))/kWh")
                .font(.system(size: 9.5)).monospacedDigit().foregroundStyle(DeskTheme.muted).lineLimit(1).minimumScaleFactor(0.82).padding(.top, 9)
                .help("Estimated electricity cost — not a wall-power measurement")

            Button { showMore.toggle() } label: {
                HStack {
                    Image(systemName: "slider.horizontal.3").font(.system(size: 11, weight: .semibold))
                    Text(showMore ? "Hide details" : "More details").font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Image(systemName: showMore ? "chevron.up" : "chevron.down").font(.system(size: 9, weight: .bold))
                }.foregroundStyle(DeskTheme.accent).padding(.horizontal, 11).frame(height: 32)
                .background(DeskTheme.accentSoft).overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(DeskTheme.accent.opacity(0.34), lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 6))
            }.buttonStyle(.plain).padding(.top, 18)

            if showMore { DeskMorePanel(snapshot: s).padding(.top, 10).transition(.opacity) }
            Spacer(minLength: 10)
            HStack(spacing: 6) {
                Circle().fill(DeskTheme.accent).frame(width: 6, height: 6)
                Text("Updates every 2s").font(.system(size: 10.5, weight: .medium)).foregroundStyle(DeskTheme.muted)
                Spacer()
                Text(Self.clock(s.capturedAt)).font(.system(size: 10, design: .monospaced)).foregroundStyle(DeskTheme.faint)
            }
        }
        .padding(.leading, 24).padding(.trailing, 21).padding(.top, 6).padding(.bottom, 18)
        .frame(width: 252)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(DeskTheme.sidebar)
        .overlay(alignment: .trailing) { Rectangle().fill(DeskTheme.border).frame(width: 1) }
        .animation(.easeOut(duration: 0.17), value: showMore)
    }

    private var main: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 9) {
                        Text("Applications").font(.system(size: 25, weight: .bold)).foregroundStyle(DeskTheme.ink)
                        Text(String(format: "%02d", model.applications.count)).font(.system(size: 10, weight: .heavy, design: .monospaced)).foregroundStyle(DeskTheme.canvas).padding(.horizontal, 7).frame(height: 20).background(DeskTheme.accent).clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                    Text("Choose an app, then use Quit to close it.").font(.system(size: 12)).foregroundStyle(DeskTheme.muted)
                }
                Spacer(minLength: 12)
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 13, weight: .semibold)).foregroundStyle(searchFocused ? DeskTheme.accent : DeskTheme.faint)
                    TextField("", text: $model.query, prompt: Text("Search apps").foregroundStyle(DeskTheme.faint)).textFieldStyle(.plain).font(.system(size: 13.5)).foregroundStyle(DeskTheme.ink).tint(DeskTheme.accent).focused($searchFocused).onSubmit { searchFocused = true }
                    if !model.query.isEmpty { Button { model.clearSearch(); searchFocused = true } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(DeskTheme.faint) }.buttonStyle(.plain) }
                }.padding(.horizontal, 12).frame(width: 292, height: 38).background(DeskTheme.surface).overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(searchFocused ? DeskTheme.accent : DeskTheme.border, lineWidth: searchFocused ? 1.5 : 1))
            }.frame(height: 48)

            Group {
                if model.applications.isEmpty { DeskEmptyState(symbol: "checkmark", title: "No Running Apps", message: "Your desktop is quiet.") }
                else if model.filteredApplications.isEmpty { DeskEmptyState(symbol: "magnifyingglass", title: "No results for “\(model.query)”", message: "Try another app name.", actionTitle: "Clear search") { model.clearSearch(); searchFocused = true } }
                else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(model.filteredApplications) { app in DeskAppRow(application: app) { model.quit(app) } }
                        }
                    }.scrollIndicators(.automatic)
                    .background(DeskTheme.surface).clipShape(RoundedRectangle(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(DeskTheme.border, lineWidth: 1))
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(.top, 17)

            HStack(spacing: 6) {
                Spacer()
                Text("Quit requests are sent normally · Unsaved work stays protected").font(.system(size: 10.8)).foregroundStyle(DeskTheme.faint)
            }.frame(height: 18).padding(.top, 12)
        }
        .padding(.leading, 28).padding(.trailing, 27).padding(.top, 14).padding(.bottom, 17)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private static func clock(_ date: Date) -> String { let f = DateFormatter(); f.dateFormat = "HH:mm:ss"; return f.string(from: date) }
}

private struct DeskMetric: View {
    let symbol: String, label: String, value: String, detail: String, fraction: Double, warning: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) { Image(systemName: symbol).font(.system(size: 10.5, weight: .semibold)); Text(label).font(.system(size: 10.5, weight: .semibold)).tracking(0.35) }.foregroundStyle(warning ? DeskTheme.warning : DeskTheme.muted)
            HStack(alignment: .firstTextBaseline) { Text(value).font(.system(size: 29, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(DeskTheme.ink).contentTransition(.numericText()); Spacer(); Text(detail).font(.system(size: 9.5)).monospacedDigit().foregroundStyle(DeskTheme.muted).lineLimit(1).minimumScaleFactor(0.8) }
            GeometryReader { proxy in ZStack(alignment: .leading) { Rectangle().fill(DeskTheme.border); Rectangle().fill(warning ? DeskTheme.warning : DeskTheme.accent).frame(width: max(2, proxy.size.width * fraction)) } }.frame(height: 4).animation(.easeInOut(duration: 0.3), value: fraction)
        }
    }
}

private struct DeskMiniMetric: View {
    let symbol: String, label: String, value: String, tint: Color
    var body: some View { VStack(alignment: .leading, spacing: 4) { HStack(spacing: 4.5) { Image(systemName: symbol).font(.system(size: 10, weight: .semibold)); Text(label).font(.system(size: 10.3, weight: .semibold)) }.foregroundStyle(DeskTheme.muted); Text(value).font(.system(size: 19, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.8).contentTransition(.numericText()) }.padding(.horizontal, 10).frame(maxWidth: .infinity, alignment: .leading).frame(height: 67).background(DeskTheme.surface).overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(DeskTheme.border, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 7)) }
}

private struct DeskMorePanel: View {
    let snapshot: SystemMetricsSnapshot
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            row("CPU", SystemMetricsFormatter.percent(snapshot.cpuUsageFraction), snapshot.cpuUsageFraction > 0.8 ? DeskTheme.warning : DeskTheme.ink)
            row("Thermal", snapshot.thermalCondition.label, snapshot.thermalCondition == .nominal ? DeskTheme.accent : DeskTheme.warning)
            row("Memory", snapshot.memoryCondition.label, snapshot.memoryCondition == .comfortable ? DeskTheme.accent : DeskTheme.warning)
            row("Storage", snapshot.storageNeedsAttention ? "Low space" : "Normal", snapshot.storageNeedsAttention ? DeskTheme.warning : DeskTheme.accent)
            row("Network", "↓ \(SystemMetricsFormatter.networkRate(snapshot.networkReceiveBytesPerSecond))  ↑ \(SystemMetricsFormatter.networkRate(snapshot.networkSendBytesPerSecond))", DeskTheme.ink)
            if let b = snapshot.battery { row("Battery", "\(b.percent)% · \(b.isCharging ? "Charging" : b.isCharged ? "Full" : "On battery")", DeskTheme.ink) }
        }.padding(11).background(DeskTheme.raised).overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(DeskTheme.border, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 7))
    }
    private func row(_ label: String, _ value: String, _ color: Color) -> some View { HStack(spacing: 8) { Text(label).font(.system(size: 10.4, weight: .medium)).foregroundStyle(DeskTheme.muted); Spacer(minLength: 4); Text(value).font(.system(size: 10.8, weight: .semibold)).monospacedDigit().foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.75) } }
}

private struct DeskAppRow: View {
    let application: RunningApplicationItem
    let quit: () -> Void
    @State private var rowHover = false
    @State private var buttonHover = false
    var body: some View {
        HStack(spacing: 13) {
            Group { if let icon = application.icon { Image(nsImage: icon).resizable().interpolation(.high).antialiased(true).scaledToFit() } else { Image(systemName: "app.dashed").resizable().scaledToFit().padding(7).foregroundStyle(DeskTheme.faint) } }.frame(width: 46, height: 46)
            VStack(alignment: .leading, spacing: 3) {
                Text(application.name).font(.system(size: 15.5, weight: .semibold)).foregroundStyle(DeskTheme.ink).lineLimit(1)
                HStack(spacing: 6) { Circle().fill(DeskTheme.accent).frame(width: 5, height: 5); Text("PID \(application.id)").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundStyle(DeskTheme.muted) }
            }
            Spacer(minLength: 12)
            Button(action: quit) {
                HStack(spacing: 6) { Image(systemName: "xmark").font(.system(size: 9.5, weight: .heavy)); Text("Quit").font(.system(size: 11.5, weight: .semibold)) }
                    .foregroundStyle(buttonHover ? Color.white : DeskTheme.ink)
                    .frame(width: 72, height: 32)
                    .background(buttonHover ? DeskTheme.danger : DeskTheme.raised)
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(buttonHover ? DeskTheme.danger : DeskTheme.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 7))
            }.buttonStyle(.plain).onHover { buttonHover = $0 }.help("Quit \(application.name)").accessibilityLabel("Quit \(application.name)")
        }
        .padding(.horizontal, 15).frame(height: 68)
        .background(rowHover ? DeskTheme.hover : DeskTheme.surface)
        .overlay(alignment: .bottom) { Rectangle().fill(DeskTheme.border).frame(height: 1).padding(.leading, 73) }
        .contentShape(Rectangle()).onHover { rowHover = $0 }
        .animation(.easeOut(duration: 0.12), value: rowHover).animation(.easeOut(duration: 0.1), value: buttonHover)
    }
}

private struct DeskEmptyState: View {
    let symbol: String, title: String, message: String; var actionTitle: String? = nil; var action: (() -> Void)? = nil
    var body: some View { VStack(spacing: 8) { Image(systemName: symbol).font(.system(size: 28)).foregroundStyle(DeskTheme.faint); Text(title).font(.system(size: 15.5, weight: .semibold)).foregroundStyle(DeskTheme.ink); Text(message).font(.system(size: 12)).foregroundStyle(DeskTheme.muted); if let actionTitle, let action { Button(actionTitle, action: action).buttonStyle(.plain).font(.system(size: 12, weight: .semibold)).foregroundStyle(DeskTheme.accent).padding(.top, 3) } } }
}
