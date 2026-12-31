import AppKit
import SwiftUI

enum ConceptSpec {
    static let width: CGFloat = 960
    static let height: CGFloat = 632
    static let statusSymbol = "power"
}

private enum EmberTheme {
    static let canvas = Color(hex: 0x191411)
    static let sidebar = Color(hex: 0x211A16)
    static let surface = Color(hex: 0x2B211B)
    static let raised = Color(hex: 0x352920)
    static let hover = Color(hex: 0x30251E)
    static let ink = Color(hex: 0xFFF2E2)
    static let muted = Color(hex: 0xB8A493)
    static let faint = Color(hex: 0x806E60)
    static let border = Color(hex: 0x48382E)
    static let accent = Color(hex: 0xFFB454)
    static let accentSoft = Color(hex: 0xFFB454).opacity(0.12)
    static let danger = Color(hex: 0xFF5C7A)
    static let warning = Color(hex: 0xFF7A45)
}

struct ConceptRootView: View {
    @ObservedObject var model: QuitAppsModel
    @StateObject private var metrics = SystemMetricsModel()
    @State private var showMore = ProcessInfo.processInfo.environment["FQ_SHOW_MORE"] == "1"
    @FocusState private var searchFocused: Bool

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            main
        }
        .frame(width: ConceptSpec.width, height: ConceptSpec.height)
        .background {
            ZStack { EmberTheme.canvas; EmberDragSurface() }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color(hex: 0x44352C), lineWidth: 1))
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
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7).fill(EmberTheme.accent)
                    Image(systemName: "power").font(.system(size: 16.5, weight: .heavy)).foregroundStyle(EmberTheme.canvas)
                }.frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Force Quit").font(.system(size: 19, weight: .bold)).foregroundStyle(EmberTheme.ink)
                    Text("SYSTEM OVERVIEW").font(.system(size: 7.8, weight: .bold, design: .monospaced)).tracking(1.1).foregroundStyle(EmberTheme.accent)
                }
            }

            EmberRinglessMetric(symbol: "internaldrive", label: "Storage", value: SystemMetricsFormatter.precisePercent(s.diskUsageFraction), detail: "Used \(SystemMetricsFormatter.gigabytes(s.diskUsedBytes)) / \(SystemMetricsFormatter.gigabytes(s.diskTotalBytes))", fraction: s.diskUsageFraction, warning: s.storageNeedsAttention)
                .padding(.top, 22)
            EmberRinglessMetric(symbol: "memorychip", label: "Memory", value: SystemMetricsFormatter.precisePercent(s.memoryUsageFraction), detail: "Used \(SystemMetricsFormatter.gigabytes(s.memoryUsedBytes)) / \(SystemMetricsFormatter.gigabytes(s.memoryTotalBytes))", fraction: s.memoryUsageFraction, warning: s.memoryCondition != .comfortable)
                .padding(.top, 15)

            Rectangle().fill(EmberTheme.border).frame(height: 1).padding(.vertical, 15)

            HStack(alignment: .top, spacing: 10) {
                EmberMiniMetric(symbol: "clock", label: "Uptime", value: SystemMetricsFormatter.uptimeCompact(s.uptimeSeconds), valueColor: EmberTheme.ink)
                EmberMiniMetric(symbol: "yensign.circle", label: "Est. cost", value: cost, valueColor: EmberTheme.accent)
            }

            Text("≈ \(energy) · \(Int(estimate.assumedAverageWatts)) W · ¥\(String(format: "%.2f", estimate.yuanPerKilowattHour))/kWh")
                .font(.system(size: 9.2)).monospacedDigit().foregroundStyle(EmberTheme.muted).lineLimit(1).minimumScaleFactor(0.82)
                .padding(.top, 8)
                .help("Estimated cost — not a wall-power measurement")

            Button { showMore.toggle() } label: {
                HStack {
                    Image(systemName: "slider.horizontal.3").font(.system(size: 10.5, weight: .semibold))
                    Text(showMore ? "Hide details" : "More status").font(.system(size: 11.5, weight: .semibold))
                    Spacer()
                    Image(systemName: showMore ? "chevron.up" : "chevron.down").font(.system(size: 8.5, weight: .bold))
                }
                .foregroundStyle(EmberTheme.accent).padding(.horizontal, 10).frame(height: 31)
                .background(EmberTheme.accentSoft).overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(EmberTheme.accent.opacity(0.34), lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 6))
            }.buttonStyle(.plain).padding(.top, 16)

            if showMore {
                EmberMorePanel(snapshot: s).padding(.top, 10).transition(.opacity)
            }

            Spacer(minLength: 10)
            HStack(spacing: 6) {
                Circle().fill(EmberTheme.accent).frame(width: 6, height: 6)
                Text("Updates every 2s").font(.system(size: 10.2, weight: .medium)).foregroundStyle(EmberTheme.muted)
                Spacer()
                Text(Self.time(s.capturedAt)).font(.system(size: 9.8, weight: .regular, design: .monospaced)).foregroundStyle(EmberTheme.faint)
            }
        }
        .padding(.leading, 22).padding(.trailing, 20).padding(.top, 22).padding(.bottom, 19)
        .frame(width: 252, height: ConceptSpec.height, alignment: .topLeading)
        .background(EmberTheme.sidebar)
        .overlay(alignment: .trailing) { Rectangle().fill(EmberTheme.border).frame(width: 1) }
        .animation(.easeOut(duration: 0.17), value: showMore)
    }

    private var main: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text("Running").font(.system(size: 22, weight: .bold)).foregroundStyle(EmberTheme.ink)
                        Text(String(format: "%02d", model.applications.count)).font(.system(size: 10, weight: .heavy, design: .monospaced)).foregroundStyle(EmberTheme.canvas).padding(.horizontal, 6).frame(height: 19).background(EmberTheme.accent).clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                    Text("Click the × on an icon to quit only that app")
                        .font(.system(size: 11.5)).foregroundStyle(EmberTheme.muted)
                }
                Spacer(minLength: 10)
                EmberCloseButton(action: model.cancel)
            }.frame(height: 42)

            searchField.padding(.top, 15)

            Group {
                if model.applications.isEmpty {
                    EmberEmptyState(symbol: "checkmark", title: "No Running Apps", message: "Your desktop is quiet.")
                } else if model.filteredApplications.isEmpty {
                    EmberEmptyState(symbol: "magnifyingglass", title: "No results for “\(model.query)”", message: "Try another app name.", actionTitle: "Clear search") { model.clearSearch(); searchFocused = true }
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                            ForEach(model.filteredApplications) { app in
                                EmberApplicationTile(application: app) { model.quit(app) }
                            }
                        }
                    }.scrollIndicators(.automatic)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(.top, 16)

            HStack(spacing: 6) {
                Circle().fill(model.applications.isEmpty ? EmberTheme.faint : EmberTheme.accent).frame(width: 6, height: 6)
                Text(model.applications.isEmpty ? "No running apps" : "\(model.applications.count) \(model.applications.count == 1 ? "app" : "apps") running")
                    .font(.system(size: 11.2, weight: .medium)).foregroundStyle(EmberTheme.muted)
                Spacer()
                Text("Direct quit · macOS still protects unsaved work")
                    .font(.system(size: 10.5)).foregroundStyle(EmberTheme.faint)
            }.frame(height: 18)
        }
        .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 19)
        .frame(width: 708, height: ConceptSpec.height, alignment: .topLeading)
    }

    private var searchField: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass").font(.system(size: 13, weight: .semibold)).foregroundStyle(searchFocused ? EmberTheme.accent : EmberTheme.faint)
            TextField("", text: $model.query, prompt: Text("Search apps").foregroundStyle(EmberTheme.faint))
                .textFieldStyle(.plain).font(.system(size: 13.5)).foregroundStyle(EmberTheme.ink).tint(EmberTheme.accent).focused($searchFocused).onSubmit { searchFocused = true }
            if !model.query.isEmpty {
                Button { model.clearSearch(); searchFocused = true } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 14)).foregroundStyle(EmberTheme.faint) }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12).frame(height: 38).background(EmberTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 8)).overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(searchFocused ? EmberTheme.accent : EmberTheme.border, lineWidth: searchFocused ? 1.5 : 1))
    }

    private static func time(_ date: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"; return f.string(from: date)
    }
}

private struct EmberRinglessMetric: View {
    let symbol: String; let label: String; let value: String; let detail: String; let fraction: Double; let warning: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(warning ? EmberTheme.warning : EmberTheme.muted)
                Text(label).font(.system(size: 10.5, weight: .semibold)).tracking(0.4).foregroundStyle(warning ? EmberTheme.warning : EmberTheme.muted)
                Spacer()
                Text(detail).font(.system(size: 9.4)).monospacedDigit().foregroundStyle(EmberTheme.muted).lineLimit(1).minimumScaleFactor(0.82)
            }
            Text(value).font(.system(size: 28, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(EmberTheme.ink).contentTransition(.numericText())
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Rectangle().fill(EmberTheme.border)
                    Rectangle().fill(warning ? EmberTheme.warning : EmberTheme.accent).frame(width: max(2, proxy.size.width * fraction))
                }
            }.frame(height: 4).animation(.easeInOut(duration: 0.35), value: fraction)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(label).accessibilityValue("\(value)，\(detail)")
    }
}

private struct EmberMiniMetric: View {
    let symbol: String; let label: String; let value: String; let valueColor: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4.5) {
                Image(systemName: symbol).font(.system(size: 10, weight: .semibold)).foregroundStyle(EmberTheme.muted)
                Text(label).font(.system(size: 10.2, weight: .semibold)).foregroundStyle(EmberTheme.muted)
            }
            Text(value).font(.system(size: 18, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(valueColor).lineLimit(1).minimumScaleFactor(0.8).contentTransition(.numericText())
        }
        .padding(.horizontal, 10).frame(maxWidth: .infinity, alignment: .leading).frame(height: 67)
        .background(EmberTheme.surface).overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(EmberTheme.border, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 7))
    }
}

private struct EmberMorePanel: View {
    let snapshot: SystemMetricsSnapshot
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            row("CPU", SystemMetricsFormatter.percent(snapshot.cpuUsageFraction), snapshot.cpuUsageFraction > 0.8 ? EmberTheme.warning : EmberTheme.ink)
            row("Thermal", snapshot.thermalCondition.label, snapshot.thermalCondition == .nominal ? EmberTheme.accent : EmberTheme.warning)
            row("Memory", snapshot.memoryCondition.label, snapshot.memoryCondition == .comfortable ? EmberTheme.accent : EmberTheme.warning)
            row("Storage", snapshot.storageNeedsAttention ? "Low space" : "Normal", snapshot.storageNeedsAttention ? EmberTheme.warning : EmberTheme.accent)
            row("Network", "↓ \(SystemMetricsFormatter.networkRate(snapshot.networkReceiveBytesPerSecond))  ↑ \(SystemMetricsFormatter.networkRate(snapshot.networkSendBytesPerSecond))", EmberTheme.ink)
            if let battery = snapshot.battery {
                row("Battery", "\(battery.percent)% · \(battery.isCharging ? "Charging" : battery.isCharged ? "Full" : "On battery")", EmberTheme.ink)
            }
        }
        .padding(11).background(EmberTheme.raised).overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(EmberTheme.border, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 7))
    }
    private func row(_ label: String, _ value: String, _ color: Color) -> some View {
        HStack(spacing: 8) {
            Text(label).font(.system(size: 10.4, weight: .medium)).foregroundStyle(EmberTheme.muted)
            Spacer(minLength: 4)
            Text(value).font(.system(size: 10.8, weight: .semibold)).monospacedDigit().foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.75)
        }
    }
}

private struct EmberApplicationTile: View {
    let application: RunningApplicationItem
    let close: () -> Void
    @State private var hovering = false
    @State private var closeHovering = false
    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .topTrailing) {
                Group {
                    if let icon = application.icon { Image(nsImage: icon).resizable().interpolation(.high).antialiased(true).scaledToFit() }
                    else { Image(systemName: "app.dashed").resizable().scaledToFit().padding(5).foregroundStyle(EmberTheme.faint) }
                }.frame(width: 44, height: 44)
                Button(action: close) {
                    ZStack {
                        Circle().fill(closeHovering ? Color.white : EmberTheme.danger)
                        Image(systemName: "xmark").font(.system(size: 8.5, weight: .heavy)).foregroundStyle(closeHovering ? EmberTheme.canvas : .white)
                    }.frame(width: 19, height: 19).frame(width: 26, height: 26).contentShape(Rectangle())
                }.buttonStyle(.plain).offset(x: 9, y: -9).onHover { closeHovering = $0 }
                    .help("Quit \(application.name)").accessibilityLabel("Quit \(application.name)")
            }.frame(width: 50, height: 48, alignment: .center)
            VStack(alignment: .leading, spacing: 3) {
                Text(application.name).font(.system(size: 14.5, weight: .semibold)).foregroundStyle(EmberTheme.ink).lineLimit(1)
                HStack(spacing: 5) {
                    Circle().fill(EmberTheme.accent).frame(width: 5, height: 5)
                    Text("Running · PID \(application.id)").font(.system(size: 9.8, weight: .medium, design: .monospaced)).foregroundStyle(EmberTheme.muted).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if hovering { Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .bold)).foregroundStyle(closeHovering ? EmberTheme.danger : EmberTheme.faint).padding(.trailing, 2) }
        }
        .padding(.horizontal, 13).frame(maxWidth: .infinity, alignment: .leading).frame(height: 72)
        .background(hovering ? EmberTheme.hover : EmberTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 9)).overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(hovering ? EmberTheme.accent.opacity(0.62) : EmberTheme.border, lineWidth: 1))
        .onHover { hovering = $0 }.animation(.easeOut(duration: 0.12), value: hovering).animation(.easeOut(duration: 0.1), value: closeHovering)
    }
}

private struct EmberCloseButton: View {
    let action: () -> Void; @State private var hovering = false
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(hovering ? EmberTheme.ink : EmberTheme.muted).frame(width: 30, height: 30)
                .background(hovering ? EmberTheme.raised : EmberTheme.surface).overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(EmberTheme.border, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 6))
        }.buttonStyle(.plain).onHover { hovering = $0 }.help("Close window")
    }
}

private struct EmberEmptyState: View {
    let symbol: String; let title: String; let message: String; var actionTitle: String? = nil; var action: (() -> Void)? = nil
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 26)).foregroundStyle(EmberTheme.faint)
            Text(title).font(.system(size: 14.5, weight: .semibold)).foregroundStyle(EmberTheme.ink)
            Text(message).font(.system(size: 11.5)).foregroundStyle(EmberTheme.muted)
            if let actionTitle, let action { Button(actionTitle, action: action).buttonStyle(.plain).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(EmberTheme.accent) }
        }
    }
}

private struct EmberDragSurface: NSViewRepresentable {
    func makeNSView(context: Context) -> EmberDragView { EmberDragView() }
    func updateNSView(_ nsView: EmberDragView, context: Context) {}
}
private final class EmberDragView: NSView {
    override var mouseDownCanMoveWindow: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
}
