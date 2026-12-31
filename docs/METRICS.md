# System metric definitions

Force Quit samples these values every two seconds. Everything is read locally; the app does not launch helper processes or make network requests.

## Storage

- Target: the volume containing the user's home directory, normally the boot APFS container.
- API: `URL.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey])`.
- Used space: `total capacity − volumeAvailableCapacity`.
- Fallback: `FileManager.attributesOfFileSystem` using `.systemSize` and `.systemFreeSize`.
- Warning: less than 10% free or less than 20 GB available.

Capacities are displayed in decimal GB, matching common Finder and Disk Utility conventions. APFS snapshots, purgeable space, and system-volume layout can make different tools report slightly different values.

## Memory

- Total: `ProcessInfo.physicalMemory`.
- Used pages: `active_count + wire_count + compressor_page_count` from `host_statistics64(HOST_VM_INFO64)`.
- Used bytes: used pages × `vm_kernel_page_size`, capped at physical memory.
- Condition thresholds (a lightweight heuristic, not a private system score):
  - `Elevated`: used ≥ 78%, or compressed pages ≥ 12%.
  - `Tight`: used ≥ 90%, or compressed pages ≥ 20%.
  - Otherwise `Ample`.

Memory accounting varies by macOS release. Cache and reclaimable pages explain small differences from the totals shown in Activity Monitor.

## Uptime

- Primary source: `sysctl kern.boottime` gives the wall-clock boot time. The current time minus boot time is the uptime.
- Sleep and lid-closed time are included because this is elapsed time since boot.
- Fallback: `ProcessInfo.systemUptime`.

## Estimated electricity cost

Public macOS APIs do not expose total wall-socket power to a regular app, so this value is explicitly an estimate:

```text
estimated energy (kWh) = assumed average watts × uptime seconds ÷ 3,600,000
estimated cost        = estimated energy × tariff per kWh
```

Version 1.0.0 uses fixed example assumptions:

- average power: 15 W
- tariff: ¥0.60/kWh

Actual power varies with the chip, workload, display, peripherals, sleep state, and local tariff. Use a metered smart plug when an accurate measurement is required. Do not treat this value as billing data.

## CPU

- API: `host_processor_info(PROCESSOR_CPU_LOAD_INFO)`.
- For every core, `USER + SYSTEM + NICE` ticks are active ticks and `IDLE` ticks are idle ticks.
- Initial value: two quick samples calculate active ticks divided by all ticks.
- Later samples: `Δactive ÷ (Δactive + Δidle)` using the difference from the previous cumulative counters.
- Values are clamped to 0…1 and displayed as a whole percentage.

CPU utilization is instantaneous and changes quickly. A brief spike shortly after a heavy task starts is expected.

## Thermal state

- API: `ProcessInfo.processInfo.thermalState`.
- Values: `nominal / fair / serious / critical`, displayed as `Normal / Warm / Hot / Overheated`.
- This is the system's qualitative thermal-pressure signal. It is not a temperature in Celsius or Fahrenheit and does not represent fan RPM.

## Network

- API: `getifaddrs`.
- Scope: UP, non-loopback physical interfaces whose names start with `en`.
- Counters: `if_data.ifi_ibytes` and `ifi_obytes`.
- Rate: difference from the previous cumulative counters divided by the actual elapsed sample time.
- The first sample has no history and reports 0 B/s.

Limiting counters to `en*` avoids double-counting VPN, loopback, bridge, and AirDrop traffic. A Mac using a non-`en*` physical interface name may show a lower network value. This is a known limitation of 1.0.0.

## Battery

- API: IOKit Power Sources.
- Only `kIOPSInternalBatteryType` is accepted. The app reads current/max capacity, charging, and charged flags.
- Mac mini, Mac Studio, Mac Pro, and other Macs without an internal battery return no battery value, so the row is hidden automatically.

## Refresh and resource use

- All public metrics refresh every two seconds. The timer is attached to the main RunLoop in common mode.
- The sampler uses only Foundation, Darwin, and IOKit; it starts no subprocesses.
- CPU and network are cumulative-counter deltas and need at least two samples. Other readings are taken directly on each refresh.

## Quit semantics

Clicking an app's `×` calls `NSRunningApplication.terminate()`. An app may accept, delay, or cancel the request when it has unsaved documents. Force Quit never upgrades this automatically to `forceTerminate()` and never bypasses the system save prompt.
