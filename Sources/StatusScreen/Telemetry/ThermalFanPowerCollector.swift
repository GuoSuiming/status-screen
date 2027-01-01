import Foundation
import CSMCBridge

final class ThermalFanPowerCollector {
    init() {
        _ = smc_bridge_init()
    }

    deinit {
        smc_bridge_close()
    }

    /// Ultra-low-power CPU & GPU temperature read via cached SMC keys (~1.1ms).
    func collectMinimal(readTemp: Bool) -> ThermalMetrics {
        var m = ThermalMetrics()
        m.thermalLevel = currentThermalLevel()
        guard readTemp else { return m }

        var cpuMax: Double = 0
        var gpuMax: Double = 0
        var dummyPwr: Double = 0
        smc_bridge_read_minimal(1, 0, &cpuMax, &gpuMax, &dummyPwr)

        if cpuMax <= 1 {
            cpuMax = fallbackHIDCPUTemp()
        }

        m.cpuMaxCelsius = cpuMax
        m.cpuAvgCelsius = cpuMax
        m.gpuMaxCelsius = gpuMax
        m.gpuAvgCelsius = gpuMax
        return m
    }

    /// Full CPU & GPU die temperature read for open dashboard.
    func collect() -> ThermalMetrics {
        var m = ThermalMetrics()
        m.thermalLevel = currentThermalLevel()

        var smc = SMCSnapshot()
        smc_bridge_read(&smc)

        var cpuTemps: [Double] = []
        var gpuTemps: [Double] = []

        if smc.smcAvailable != 0 {
            let tempCount = Int(smc.tempCount)
            withUnsafePointer(to: smc.temps) { tuplePtr in
                tuplePtr.withMemoryRebound(to: SMCSensorValue.self, capacity: Int(SMC_MAX_TEMP_SENSORS)) { arr in
                    for i in 0..<tempCount {
                        let item = arr[i]
                        let key = Self.cString(from: item.key)
                        let val = item.value
                        guard val > 5.0 && val < 125.0 else { continue }
                        if key.hasPrefix("Tp") || (key.hasPrefix("TC") && key != "TCMb" && key != "TCHP") {
                            cpuTemps.append(val)
                        } else if key.hasPrefix("Tg") || key == "TG0D" || key == "TG0P" {
                            gpuTemps.append(val)
                        }
                    }
                }
            }
        }

        if cpuTemps.isEmpty {
            let fallback = fallbackHIDCPUTemp()
            if fallback > 1 { cpuTemps.append(fallback) }
        }

        if !cpuTemps.isEmpty {
            m.cpuAvgCelsius = cpuTemps.reduce(0, +) / Double(cpuTemps.count)
            m.cpuMaxCelsius = cpuTemps.max() ?? m.cpuAvgCelsius
        }
        if !gpuTemps.isEmpty {
            m.gpuAvgCelsius = gpuTemps.reduce(0, +) / Double(gpuTemps.count)
            m.gpuMaxCelsius = gpuTemps.max() ?? m.gpuAvgCelsius
        }

        return m
    }

    private func currentThermalLevel() -> ThermalLevel {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return .nominal
        case .fair: return .fair
        case .serious: return .serious
        case .critical: return .critical
        @unknown default: return .nominal
        }
    }

    private func fallbackHIDCPUTemp() -> Double {
        var hid = HIDTempSnapshot()
        hid_bridge_read_temps(&hid)
        let count = Int(hid.count)
        var maxT: Double = 0
        withUnsafePointer(to: hid.sensors) { tuplePtr in
            tuplePtr.withMemoryRebound(to: HIDTempSensor.self, capacity: Int(HID_MAX_TEMP_SENSORS)) { arr in
                for i in 0..<count {
                    let s = arr[i]
                    let name = Self.cString64(from: s.name).lowercased()
                    if name.contains("tdie") && s.value > maxT {
                        maxT = s.value
                    }
                }
            }
        }
        return maxT
    }

    private static func cString(from tuple: (CChar, CChar, CChar, CChar, CChar)) -> String {
        withUnsafeBytes(of: tuple) { raw in
            let bytes = raw.prefix { $0 != 0 }
            return String(decoding: bytes, as: UTF8.self)
        }
    }

    private static func cString64(from tuple: (
        CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar,
        CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar,
        CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar,
        CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar,
        CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar,
        CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar,
        CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar,
        CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar
    )) -> String {
        withUnsafeBytes(of: tuple) { raw in
            let bytes = raw.prefix { $0 != 0 }
            return String(decoding: bytes, as: UTF8.self)
        }
    }
}
