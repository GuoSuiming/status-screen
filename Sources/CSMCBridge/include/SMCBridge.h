#ifndef SMC_BRIDGE_H
#define SMC_BRIDGE_H

#include <stdint.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

#define SMC_MAX_TEMP_SENSORS 128
#define SMC_MAX_FANS 8
#define SMC_MAX_POWER_SENSORS 32
#define HID_MAX_TEMP_SENSORS 64

typedef struct {
    char key[5];
    double value;
} SMCSensorValue;

typedef struct {
    int index;
    double actualRPM;
    double minRPM;
    double maxRPM;
    double targetRPM;
} SMCFanValue;

typedef struct {
    int smcAvailable;
    int tempCount;
    SMCSensorValue temps[SMC_MAX_TEMP_SENSORS];
    int fanCount;
    SMCFanValue fans[SMC_MAX_FANS];
    int powerCount;
    SMCSensorValue powers[SMC_MAX_POWER_SENSORS];
} SMCSnapshot;

typedef struct {
    char name[64];
    double value;
} HIDTempSensor;

typedef struct {
    int count;
    HIDTempSensor sensors[HID_MAX_TEMP_SENSORS];
} HIDTempSnapshot;

typedef struct {
    int32_t pid;
    char name[128];
    uint64_t totalTimeNs;
    uint64_t residentBytes;
    uint64_t diskReadBytes;
    uint64_t diskWriteBytes;
} ProcRawSample;

/// Initialize SMC connection and discover relevant keys once. Returns 1 on success, 0 on failure.
int smc_bridge_init(void);

/// Close SMC connection and free cached key state.
void smc_bridge_close(void);

/// Read latest temperature, fan, and power telemetry from SMC (full scan for open dashboard).
void smc_bridge_read(SMCSnapshot *out);

/// Ultra-low-power read for closed menu bar: only reads a tiny set of representative CPU/GPU temp keys & PSTR power.
void smc_bridge_read_minimal(int readTemp, int readPower, double *cpuMaxOut, double *gpuMaxOut, double *systemPowerOut);

/// Read temperature sensors from IOHIDEventSystemClient (works on Apple Silicon without root).
void hid_bridge_read_temps(HIDTempSnapshot *out);

/// Collect raw CPU time (ns) and resident memory (bytes) for all accessible user processes via libproc.
int proc_bridge_sample(ProcRawSample *buffer, int maxCount);

#ifdef __cplusplus
}
#endif

#endif // SMC_BRIDGE_H
