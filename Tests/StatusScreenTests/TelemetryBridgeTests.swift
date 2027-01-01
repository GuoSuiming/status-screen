import Testing
import Foundation
import CSMCBridge

@Suite("Hardware Telemetry & Low-Power Bridge Tests")
struct TelemetryBridgeTests {
    @Test("AppleSMC initializes and reads full + minimal telemetry")
    func testSMCBridgeFullAndMinimalRead() {
        let ok = smc_bridge_init()
        #expect(ok == 1)

        var snap = SMCSnapshot()
        smc_bridge_read(&snap)
        #expect(snap.smcAvailable == 1)
        #expect(snap.tempCount > 0)
        #expect(snap.powerCount > 0)

        var cpuMax: Double = 0
        var gpuMax: Double = 0
        var sysPwr: Double = 0
        smc_bridge_read_minimal(1, 1, &cpuMax, &gpuMax, &sysPwr)
        #expect(cpuMax > 10.0 && cpuMax < 120.0)
        #expect(gpuMax > 10.0 && gpuMax < 120.0)
        #expect(sysPwr >= 0.0)
    }

    @Test("IOHIDEventSystemClient fallback returns thermal sensors")
    func testHIDBridgeTemperatures() {
        var hid = HIDTempSnapshot()
        hid_bridge_read_temps(&hid)
        #expect(hid.count > 0)
    }

    @Test("libproc fast process sampler captures current process and disk I/O counters")
    func testProcessBridgeSampler() {
        var buf = [ProcRawSample](repeating: ProcRawSample(), count: 1024)
        let count = proc_bridge_sample(&buf, 1024)
        #expect(count > 5)
        let myPid = getpid()
        var foundSelf = false
        var totalDiskBytes: UInt64 = 0
        for i in 0..<Int(count) {
            totalDiskBytes &+= buf[i].diskReadBytes &+ buf[i].diskWriteBytes
            if buf[i].pid == myPid {
                foundSelf = true
                #expect(buf[i].residentBytes > 0)
            }
        }
        #expect(foundSelf)
        #expect(totalDiskBytes > 0)
    }

    @Test("Minimal SMC read stays ultra-fast (< 5ms) for low battery impact")
    func testMinimalSMCLatency() {
        #expect(smc_bridge_init() == 1)
        let start = CFAbsoluteTimeGetCurrent()
        var cpuMax = 0.0, gpuMax = 0.0, pwr = 0.0
        for _ in 0..<20 {
            smc_bridge_read_minimal(1, 1, &cpuMax, &gpuMax, &pwr)
        }
        let avgMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0 / 20.0
        print(String(format: "Minimal SMC read avg: %.3f ms (CPU=%.1fC, GPU=%.1fC, PWR=%.2fW)", avgMs, cpuMax, gpuMax, pwr))
        #expect(avgMs < 5.0)
    }
}
