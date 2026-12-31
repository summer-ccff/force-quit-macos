import Combine
import Darwin
import Foundation
import IOKit.ps

enum ThermalCondition: Equatable {
    case nominal, fair, serious, critical, unknown
    var label: String {
        switch self {
        case .nominal: return "Normal"
        case .fair: return "Warm"
        case .serious: return "Hot"
        case .critical: return "Overheated"
        case .unknown: return "Unknown"
        }
    }
}

enum MemoryCondition: Equatable {
    case comfortable, elevated, tight
    var label: String {
        switch self {
        case .comfortable: return "Ample"
        case .elevated: return "Elevated"
        case .tight: return "Tight"
        }
    }
}

struct BatterySnapshot: Equatable {
    let percent: Int
    let isCharging: Bool
    let isCharged: Bool
}

struct SystemMetricsSnapshot: Equatable {
    let diskTotalBytes: UInt64
    let diskAvailableBytes: UInt64
    let memoryTotalBytes: UInt64
    let memoryUsedBytes: UInt64
    let uptimeSeconds: TimeInterval
    let cpuUsageFraction: Double
    let thermalCondition: ThermalCondition
    let memoryCondition: MemoryCondition
    let storageNeedsAttention: Bool
    let networkReceiveBytesPerSecond: Double
    let networkSendBytesPerSecond: Double
    let battery: BatterySnapshot?
    let capturedAt: Date

    static let empty = SystemMetricsSnapshot(
        diskTotalBytes: 0, diskAvailableBytes: 0,
        memoryTotalBytes: 0, memoryUsedBytes: 0,
        uptimeSeconds: 0, cpuUsageFraction: 0,
        thermalCondition: .unknown, memoryCondition: .comfortable,
        storageNeedsAttention: false,
        networkReceiveBytesPerSecond: 0, networkSendBytesPerSecond: 0,
        battery: nil, capturedAt: .distantPast
    )

    var diskUsedBytes: UInt64 {
        diskTotalBytes > diskAvailableBytes ? diskTotalBytes - diskAvailableBytes : 0
    }
    var diskUsageFraction: Double {
        guard diskTotalBytes > 0 else { return 0 }
        return min(1, max(0, Double(diskUsedBytes) / Double(diskTotalBytes)))
    }
    var diskAvailableFraction: Double {
        guard diskTotalBytes > 0 else { return 0 }
        return min(1, max(0, Double(diskAvailableBytes) / Double(diskTotalBytes)))
    }
    var memoryUsageFraction: Double {
        guard memoryTotalBytes > 0 else { return 0 }
        return min(1, max(0, Double(memoryUsedBytes) / Double(memoryTotalBytes)))
    }
}

struct ElectricityEstimate: Equatable {
    let assumedAverageWatts: Double
    let yuanPerKilowattHour: Double
    static let standard = ElectricityEstimate(assumedAverageWatts: 15, yuanPerKilowattHour: 0.60)
    func kilowattHours(forUptime seconds: TimeInterval) -> Double {
        max(0, assumedAverageWatts) * max(0, seconds) / 3_600_000
    }
    func cost(forUptime seconds: TimeInterval) -> Double {
        kilowattHours(forUptime: seconds) * max(0, yuanPerKilowattHour)
    }
}

enum SystemMetricsFormatter {
    static func gigabytes(_ bytes: UInt64, digits: Int = 1) -> String {
        String(format: "%.*f GB", digits, Double(bytes) / 1_000_000_000)
    }
    static func numberInGigabytes(_ bytes: UInt64, digits: Int = 1) -> String {
        String(format: "%.*f", digits, Double(bytes) / 1_000_000_000)
    }
    static func percent(_ fraction: Double) -> String { String(format: "%.0f%%", fraction * 100) }
    static func precisePercent(_ fraction: Double) -> String { String(format: "%.1f%%", fraction * 100) }
    static func uptimeCompact(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds)), days = Int(max(0, seconds)) / 86400
        let hours = (total % 86400) / 3600, minutes = (total % 3600) / 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(minutes)m" }
        return "\(minutes)m"
    }
    static func yuan(_ value: Double) -> String {
        value > 0 && value < 0.01 ? String(format: "¥%.3f", value) : String(format: "¥%.2f", value)
    }
    static func kilowattHours(_ value: Double) -> String {
        value < 0.1 ? String(format: "%.3f kWh", value) : String(format: "%.2f kWh", value)
    }
    static func networkRate(_ bytesPerSecond: Double) -> String {
        let value = max(0, bytesPerSecond)
        if value >= 1_048_576 { return String(format: "%.1f MB/s", value / 1_048_576) }
        if value >= 1024 { return String(format: "%.0f KB/s", value / 1024) }
        return String(format: "%.0f B/s", value)
    }
}

private struct CPUTicks {
    let user: UInt64, system: UInt64, idle: UInt64, nice: UInt64
    var active: UInt64 { user + system + nice }
    var total: UInt64 { active + idle }
}

private struct NetworkCounters { let received: UInt64; let transmitted: UInt64 }

final class SystemMetricsModel: ObservableObject {
    @Published private(set) var snapshot = SystemMetricsSnapshot.empty
    private var timer: Timer?
    private var previousCPU: CPUTicks?
    private var previousNetwork: NetworkCounters?
    private var previousSampleDate: Date?
    private var lastCPUUsage = 0.0

    init(refreshInterval: TimeInterval = 2) {
        previousCPU = Self.readCPUTicks()
        previousNetwork = Self.readNetworkCounters()
        previousSampleDate = Date()
        usleep(120_000)
        refresh()
        let newTimer = Timer(timeInterval: refreshInterval, repeats: true) { [weak self] _ in self?.refresh() }
        newTimer.tolerance = 0.2
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }
    deinit { timer?.invalidate() }

    func refresh() {
        let now = Date()
        let disk = Self.sampleDisk()
        let memory = Self.sampleMemory()
        let network = sampledNetworkRates(now: now)
        let storageAlert = disk.total > 0 && (Double(disk.available) / Double(disk.total) < 0.10 || disk.available < 20_000_000_000)
        snapshot = SystemMetricsSnapshot(
            diskTotalBytes: disk.total, diskAvailableBytes: disk.available,
            memoryTotalBytes: memory.total, memoryUsedBytes: memory.used,
            uptimeSeconds: Self.sampleUptime(), cpuUsageFraction: sampledCPUUsage(),
            thermalCondition: Self.sampleThermalCondition(), memoryCondition: memory.condition,
            storageNeedsAttention: storageAlert,
            networkReceiveBytesPerSecond: network.received, networkSendBytesPerSecond: network.transmitted,
            battery: Self.sampleBattery(), capturedAt: now
        )
    }

    private func sampledCPUUsage() -> Double {
        guard let current = Self.readCPUTicks() else { return lastCPUUsage }
        defer { previousCPU = current }
        guard let previous = previousCPU else {
            let value = current.total > 0 ? Double(current.active) / Double(current.total) : 0
            lastCPUUsage = min(1, max(0, value)); return lastCPUUsage
        }
        let active = current.active >= previous.active ? current.active - previous.active : 0
        let idle = current.idle >= previous.idle ? current.idle - previous.idle : 0
        if active + idle > 0 { lastCPUUsage = min(1, max(0, Double(active) / Double(active + idle))) }
        return lastCPUUsage
    }

    private func sampledNetworkRates(now: Date) -> (received: Double, transmitted: Double) {
        guard let current = Self.readNetworkCounters() else { return (0, 0) }
        defer { previousNetwork = current; previousSampleDate = now }
        guard let previous = previousNetwork, let oldDate = previousSampleDate else { return (0, 0) }
        let elapsed = max(0.05, now.timeIntervalSince(oldDate))
        let rx = current.received >= previous.received ? current.received - previous.received : 0
        let tx = current.transmitted >= previous.transmitted ? current.transmitted - previous.transmitted : 0
        return (Double(rx) / elapsed, Double(tx) / elapsed)
    }

    private static func readCPUTicks() -> CPUTicks? {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let host = mach_host_self()
        let result = host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &count, &info, &infoCount)
        mach_port_deallocate(mach_task_self_, host)
        guard result == KERN_SUCCESS, let info else { return nil }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride)) }
        let ticks = UnsafeRawPointer(info).assumingMemoryBound(to: UInt32.self)
        let stride = Int(CPU_STATE_MAX)
        var user: UInt64 = 0, system: UInt64 = 0, idle: UInt64 = 0, nice: UInt64 = 0
        for cpu in 0..<Int(count) {
            let base = cpu * stride
            user += UInt64(ticks[base + Int(CPU_STATE_USER)])
            system += UInt64(ticks[base + Int(CPU_STATE_SYSTEM)])
            idle += UInt64(ticks[base + Int(CPU_STATE_IDLE)])
            nice += UInt64(ticks[base + Int(CPU_STATE_NICE)])
        }
        return CPUTicks(user: user, system: system, idle: idle, nice: nice)
    }

    private static func readNetworkCounters() -> NetworkCounters? {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0, let first else { return nil }
        defer { freeifaddrs(first) }
        var rx: UInt64 = 0, tx: UInt64 = 0
        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let current = pointer {
            let interface = current.pointee
            let flags = Int32(interface.ifa_flags)
            let name = String(cString: interface.ifa_name)
            if (flags & IFF_UP) != 0, (flags & IFF_LOOPBACK) == 0, name.hasPrefix("en"),
               let address = interface.ifa_addr, address.pointee.sa_family == UInt8(AF_LINK), let data = interface.ifa_data {
                let stats = data.assumingMemoryBound(to: if_data.self).pointee
                rx += UInt64(stats.ifi_ibytes); tx += UInt64(stats.ifi_obytes)
            }
            pointer = interface.ifa_next
        }
        return NetworkCounters(received: rx, transmitted: tx)
    }

    private static func sampleThermalCondition() -> ThermalCondition {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return .nominal
        case .fair: return .fair
        case .serious: return .serious
        case .critical: return .critical
        @unknown default: return .unknown
        }
    }

    private static func sampleBattery() -> BatterySnapshot? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let item = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  item[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = item[kIOPSCurrentCapacityKey] as? Int,
                  let maximum = item[kIOPSMaxCapacityKey] as? Int, maximum > 0 else { continue }
            return BatterySnapshot(percent: Int(round(Double(current) / Double(maximum) * 100)),
                                   isCharging: item[kIOPSIsChargingKey] as? Bool ?? false,
                                   isCharged: item[kIOPSIsChargedKey] as? Bool ?? false)
        }
        return nil
    }

    private static func sampleUptime() -> TimeInterval {
        var boot = timeval(); var size = MemoryLayout<timeval>.stride
        var mib: [Int32] = [CTL_KERN, KERN_BOOTTIME]
        let result = mib.withUnsafeMutableBufferPointer { sysctl($0.baseAddress, UInt32($0.count), &boot, &size, nil, 0) }
        if result == 0, boot.tv_sec > 0 {
            let date = Date(timeIntervalSince1970: TimeInterval(boot.tv_sec) + TimeInterval(boot.tv_usec) / 1_000_000)
            return max(0, Date().timeIntervalSince(date))
        }
        return ProcessInfo.processInfo.systemUptime
    }

    private static func sampleDisk() -> (total: UInt64, available: UInt64) {
        let url = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
        if let v = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey]) {
            let total = UInt64(max(0, v.volumeTotalCapacity ?? 0)), available = UInt64(max(0, v.volumeAvailableCapacity ?? 0))
            if total > 0 { return (total, min(total, available)) }
        }
        if let a = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory()),
           let total = (a[.systemSize] as? NSNumber)?.uint64Value,
           let free = (a[.systemFreeSize] as? NSNumber)?.uint64Value, total > 0 { return (total, min(total, free)) }
        return (0, 0)
    }

    private static func sampleMemory() -> (total: UInt64, used: UInt64, condition: MemoryCondition) {
        let total = ProcessInfo.processInfo.physicalMemory
        guard total > 0 else { return (0, 0, .comfortable) }
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let host = mach_host_self()
        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(host, HOST_VM_INFO64, $0, &count) }
        }
        mach_port_deallocate(mach_task_self_, host)
        guard result == KERN_SUCCESS else { return (total, 0, .comfortable) }
        let page = UInt64(vm_kernel_page_size)
        let used = min(total, (UInt64(stats.active_count) + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) &* page)
        let usedFraction = Double(used) / Double(total)
        let compressedFraction = Double(UInt64(stats.compressor_page_count) &* page) / Double(total)
        let condition: MemoryCondition = (usedFraction >= 0.90 || compressedFraction >= 0.20) ? .tight : ((usedFraction >= 0.78 || compressedFraction >= 0.12) ? .elevated : .comfortable)
        return (total, used, condition)
    }
}
