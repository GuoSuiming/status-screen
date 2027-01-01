#include "SMCBridge.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <pthread.h>
#include <dlfcn.h>
#include <libproc.h>
#include <mach/mach_time.h>
#include <IOKit/IOKitLib.h>
#include <CoreFoundation/CoreFoundation.h>

// MARK: - AppleSMC Struct Definitions (80 bytes exact layout)

typedef struct {
    char major;
    char minor;
    char build;
    char reserved[1];
    uint16_t release;
} SMCKeyData_vers_t;

typedef struct {
    uint16_t version;
    uint16_t length;
    uint32_t cpuPLimit;
    uint32_t gpuPLimit;
    uint32_t memPLimit;
} SMCKeyData_pLimitData_t;

typedef struct {
    uint32_t dataSize;
    uint32_t dataType;
    uint8_t dataAttributes;
} SMCKeyData_keyInfo_t;

typedef struct {
    uint32_t key;
    SMCKeyData_vers_t vers;
    SMCKeyData_pLimitData_t pLimitData;
    SMCKeyData_keyInfo_t keyInfo;
    uint8_t result;
    uint8_t status;
    uint8_t data8;
    uint32_t data32;
    uint8_t bytes[32];
} SMCKeyData_t;

typedef struct {
    uint32_t key;
    char keyStr[5];
    uint32_t dataSize;
    char dataType[5];
} CachedSMCKey;

static pthread_mutex_t g_smcMutex = PTHREAD_MUTEX_INITIALIZER;
static io_connect_t g_smcConn = 0;
static int g_smcInitialized = 0;

static CachedSMCKey g_tempKeys[SMC_MAX_TEMP_SENSORS];
static int g_tempKeyCount = 0;

static CachedSMCKey g_powerKeys[SMC_MAX_POWER_SENSORS];
static int g_powerKeyCount = 0;

static int g_fanCount = 0;

static uint32_t str2fourcc(const char *s) {
    return ((uint32_t)(uint8_t)s[0] << 24) |
           ((uint32_t)(uint8_t)s[1] << 16) |
           ((uint32_t)(uint8_t)s[2] << 8)  |
           ((uint32_t)(uint8_t)s[3]);
}

static void fourcc2str(uint32_t v, char *out) {
    out[0] = (char)((v >> 24) & 0xFF);
    out[1] = (char)((v >> 16) & 0xFF);
    out[2] = (char)((v >> 8) & 0xFF);
    out[3] = (char)(v & 0xFF);
    out[4] = '\0';
}

static kern_return_t smc_call(io_connect_t conn, SMCKeyData_t *in, SMCKeyData_t *out) {
    size_t inSz = sizeof(SMCKeyData_t);
    size_t outSz = sizeof(SMCKeyData_t);
    return IOConnectCallStructMethod(conn, 2, in, inSz, out, &outSz);
}

static int smc_get_key_info(io_connect_t conn, uint32_t key, uint32_t *sizeOut, char *typeOut) {
    SMCKeyData_t in = {0}, out = {0};
    in.key = key;
    in.data8 = 9; // kSMCGetKeyInfo
    if (smc_call(conn, &in, &out) != KERN_SUCCESS || out.result != 0) {
        return -1;
    }
    *sizeOut = out.keyInfo.dataSize;
    fourcc2str(out.keyInfo.dataType, typeOut);
    return 0;
}

static int smc_read_cached(io_connect_t conn, uint32_t key, uint32_t size, uint8_t *bytesOut) {
    SMCKeyData_t in = {0}, out = {0};
    in.key = key;
    in.keyInfo.dataSize = size;
    in.data8 = 5; // kSMCReadKey
    if (smc_call(conn, &in, &out) != KERN_SUCCESS || out.result != 0) {
        return -1;
    }
    uint32_t copyLen = size < 32 ? size : 32;
    memcpy(bytesOut, out.bytes, copyLen);
    return 0;
}

static int smc_read_raw(io_connect_t conn, uint32_t key, char *typeOut, uint32_t *sizeOut, uint8_t *bytesOut) {
    if (smc_get_key_info(conn, key, sizeOut, typeOut) != 0) return -1;
    return smc_read_cached(conn, key, *sizeOut, bytesOut);
}

static int smc_decode(const char *type, uint32_t sz, const uint8_t *b, double *outVal) {
    if (strcmp(type, "flt ") == 0 && sz == 4) {
        float f = 0.0f;
        memcpy(&f, b, 4);
        *outVal = (double)f;
        return 1;
    }
    if (strcmp(type, "sp78") == 0 && sz == 2) {
        int16_t raw = (int16_t)(((uint16_t)b[0] << 8) | (uint16_t)b[1]);
        *outVal = (double)raw / 256.0;
        return 1;
    }
    if (strcmp(type, "fpe2") == 0 && sz == 2) {
        uint16_t raw = (uint16_t)(((uint16_t)b[0] << 8) | (uint16_t)b[1]);
        *outVal = (double)raw / 4.0;
        return 1;
    }
    if (strcmp(type, "ui8 ") == 0 && sz >= 1) {
        *outVal = (double)b[0];
        return 1;
    }
    if (strcmp(type, "ui16") == 0 && sz >= 2) {
        *outVal = (double)(((uint16_t)b[0] << 8) | (uint16_t)b[1]);
        return 1;
    }
    if (strcmp(type, "ui32") == 0 && sz >= 4) {
        uint32_t v = ((uint32_t)b[0] << 24) | ((uint32_t)b[1] << 16) |
                     ((uint32_t)b[2] << 8) | (uint32_t)b[3];
        *outVal = (double)v;
        return 1;
    }
    if (strcmp(type, "ioft") == 0 && sz == 8) {
        uint64_t v = 0;
        memcpy(&v, b, 8);
        *outVal = (double)v / 65536.0;
        return 1;
    }
    return 0;
}

static int is_interesting_temp_key(const char *k) {
    if (k[0] != 'T') return 0;
    // CPU die / cores: Tp**, TC**
    if (k[1] == 'p' || k[1] == 'C') return 1;
    // GPU die / cores: Tg**, TG**
    if (k[1] == 'g' || k[1] == 'G') return 1;
    // SoC / DRAM / PMU / NAND / Battery / Ambient / Charger
    if (k[1] == 'S' || k[1] == 'P' || k[1] == 'H' || k[1] == 'B' || k[1] == 'M' || k[1] == 'A') return 1;
    return 0;
}

static int is_interesting_power_key(const char *k) {
    if (k[0] != 'P') return 0;
    const char *known[] = {
        "PSTR", "PDTR", "PHPC", "PHPS", "PHPM", "PBAT", "PBLR",
        "PCPC", "PCPG", "PCPR", "PC0R", "PG0R", "PCPT", "PMPM",
        NULL
    };
    for (int i = 0; known[i] != NULL; i++) {
        if (strcmp(k, known[i]) == 0) return 1;
    }
    return 0;
}

static double read_single_double(io_connect_t conn, const char *keyStr, int *ok) {
    char type[5];
    uint32_t sz = 0;
    uint8_t bytes[32];
    *ok = 0;
    if (smc_read_raw(conn, str2fourcc(keyStr), type, &sz, bytes) != 0) return 0.0;
    double v = 0.0;
    if (smc_decode(type, sz, bytes, &v)) {
        *ok = 1;
        return v;
    }
    return 0.0;
}

int smc_bridge_init(void) {
    pthread_mutex_lock(&g_smcMutex);
    if (g_smcInitialized && g_smcConn != 0) {
        pthread_mutex_unlock(&g_smcMutex);
        return 1;
    }

    io_service_t svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!svc) {
        pthread_mutex_unlock(&g_smcMutex);
        return 0;
    }

    io_connect_t conn = 0;
    kern_return_t kr = IOServiceOpen(svc, mach_task_self(), 0, &conn);
    IOObjectRelease(svc);
    if (kr != KERN_SUCCESS || conn == 0) {
        pthread_mutex_unlock(&g_smcMutex);
        return 0;
    }

    g_smcConn = conn;
    g_tempKeyCount = 0;
    g_powerKeyCount = 0;
    g_fanCount = 0;

    // Fan count
    int ok = 0;
    double fnum = read_single_double(conn, "FNum", &ok);
    if (ok && fnum >= 0 && fnum <= SMC_MAX_FANS) {
        g_fanCount = (int)fnum;
    }

    // Enumerate #KEY once and cache temperature & power keys
    double totalKeysD = read_single_double(conn, "#KEY", &ok);
    if (ok && totalKeysD > 0 && totalKeysD < 20000) {
        int totalKeys = (int)totalKeysD;
        for (int i = 0; i < totalKeys; i++) {
            SMCKeyData_t in = {0}, out = {0};
            in.data8 = 8; // kSMCGetKeyFromIndex
            in.data32 = (uint32_t)i;
            if (smc_call(conn, &in, &out) != KERN_SUCCESS || out.result != 0) continue;

            char kstr[5];
            fourcc2str(out.key, kstr);

            if (is_interesting_temp_key(kstr) && g_tempKeyCount < SMC_MAX_TEMP_SENSORS) {
                char type[5];
                uint32_t sz = 0;
                uint8_t bytes[32];
                if (smc_read_raw(conn, out.key, type, &sz, bytes) == 0) {
                    double v = 0.0;
                    if (smc_decode(type, sz, bytes, &v) && v > 5.0 && v < 125.0) {
                        CachedSMCKey *entry = &g_tempKeys[g_tempKeyCount++];
                        entry->key = out.key;
                        memcpy(entry->keyStr, kstr, 5);
                        entry->dataSize = sz;
                        memcpy(entry->dataType, type, 5);
                    }
                }
            } else if (is_interesting_power_key(kstr) && g_powerKeyCount < SMC_MAX_POWER_SENSORS) {
                char type[5];
                uint32_t sz = 0;
                uint8_t bytes[32];
                if (smc_read_raw(conn, out.key, type, &sz, bytes) == 0) {
                    double v = 0.0;
                    if (smc_decode(type, sz, bytes, &v) && v >= -250.0 && v <= 500.0) {
                        CachedSMCKey *entry = &g_powerKeys[g_powerKeyCount++];
                        entry->key = out.key;
                        memcpy(entry->keyStr, kstr, 5);
                        entry->dataSize = sz;
                        memcpy(entry->dataType, type, 5);
                    }
                }
            }
        }
    }

    g_smcInitialized = 1;
    pthread_mutex_unlock(&g_smcMutex);
    return 1;
}

void smc_bridge_close(void) {
    pthread_mutex_lock(&g_smcMutex);
    if (g_smcConn != 0) {
        IOServiceClose(g_smcConn);
        g_smcConn = 0;
    }
    g_smcInitialized = 0;
    g_tempKeyCount = 0;
    g_powerKeyCount = 0;
    g_fanCount = 0;
    pthread_mutex_unlock(&g_smcMutex);
}

void smc_bridge_read(SMCSnapshot *out) {
    if (!out) return;
    memset(out, 0, sizeof(SMCSnapshot));

    if (!g_smcInitialized) {
        if (!smc_bridge_init()) return;
    }

    pthread_mutex_lock(&g_smcMutex);
    if (g_smcConn == 0) {
        pthread_mutex_unlock(&g_smcMutex);
        return;
    }
    out->smcAvailable = 1;

    // Read cached temperature keys
    uint8_t bytes[32];
    for (int i = 0; i < g_tempKeyCount; i++) {
        CachedSMCKey *k = &g_tempKeys[i];
        if (smc_read_cached(g_smcConn, k->key, k->dataSize, bytes) == 0) {
            double v = 0.0;
            if (smc_decode(k->dataType, k->dataSize, bytes, &v) && v > 5.0 && v < 125.0) {
                SMCSensorValue *sv = &out->temps[out->tempCount++];
                memcpy(sv->key, k->keyStr, 5);
                sv->value = v;
            }
        }
    }

    // Read fans
    for (int f = 0; f < g_fanCount && f < SMC_MAX_FANS; f++) {
        char kAc[5], kMn[5], kMx[5], kTg[5];
        snprintf(kAc, sizeof(kAc), "F%dAc", f);
        snprintf(kMn, sizeof(kMn), "F%dMn", f);
        snprintf(kMx, sizeof(kMx), "F%dMx", f);
        snprintf(kTg, sizeof(kTg), "F%dTg", f);

        int okAc = 0, okMn = 0, okMx = 0, okTg = 0;
        double ac = read_single_double(g_smcConn, kAc, &okAc);
        double mn = read_single_double(g_smcConn, kMn, &okMn);
        double mx = read_single_double(g_smcConn, kMx, &okMx);
        double tg = read_single_double(g_smcConn, kTg, &okTg);

        if (okAc || okMx) {
            SMCFanValue *fv = &out->fans[out->fanCount++];
            fv->index = f;
            fv->actualRPM = okAc ? ac : 0.0;
            fv->minRPM = okMn ? mn : 0.0;
            fv->maxRPM = okMx ? mx : 0.0;
            fv->targetRPM = okTg ? tg : 0.0;
        }
    }

    // Read cached power keys
    for (int i = 0; i < g_powerKeyCount; i++) {
        CachedSMCKey *k = &g_powerKeys[i];
        if (smc_read_cached(g_smcConn, k->key, k->dataSize, bytes) == 0) {
            double v = 0.0;
            if (smc_decode(k->dataType, k->dataSize, bytes, &v) && v >= -250.0 && v <= 500.0) {
                SMCSensorValue *sv = &out->powers[out->powerCount++];
                memcpy(sv->key, k->keyStr, 5);
                sv->value = v;
            }
        }
    }

    pthread_mutex_unlock(&g_smcMutex);
}

void smc_bridge_read_minimal(int readTemp, int readPower, double *cpuMaxOut, double *gpuMaxOut, double *systemPowerOut) {
    if (cpuMaxOut) *cpuMaxOut = 0.0;
    if (gpuMaxOut) *gpuMaxOut = 0.0;
    if (systemPowerOut) *systemPowerOut = 0.0;

    if (!g_smcInitialized) {
        if (!smc_bridge_init()) return;
    }

    pthread_mutex_lock(&g_smcMutex);
    if (g_smcConn == 0) {
        pthread_mutex_unlock(&g_smcMutex);
        return;
    }

    uint8_t bytes[32];

    if (readTemp) {
        // Sample representative CPU (Tp*/TC0*) and GPU (Tg* on Apple Silicon, TG0D/TG0P on Intel) keys
        double maxCPU = 0.0;
        double maxGPU = 0.0;
        int cpuRead = 0;
        int gpuRead = 0;
        for (int i = 0; i < g_tempKeyCount; i++) {
            CachedSMCKey *k = &g_tempKeys[i];
            int isCPU = (k->keyStr[0] == 'T' && (k->keyStr[1] == 'p' || (k->keyStr[1] == 'C' && k->keyStr[2] != 'M' && k->keyStr[2] != 'H')));
            int isGPU = (k->keyStr[0] == 'T' && (k->keyStr[1] == 'g' || strcmp(k->keyStr, "TG0D") == 0 || strcmp(k->keyStr, "TG0P") == 0));
            if (isCPU && cpuRead < 8) {
                if (smc_read_cached(g_smcConn, k->key, k->dataSize, bytes) == 0) {
                    double v = 0.0;
                    if (smc_decode(k->dataType, k->dataSize, bytes, &v) && v > 5.0 && v < 125.0) {
                        if (v > maxCPU) maxCPU = v;
                        cpuRead++;
                    }
                }
            } else if (isGPU && gpuRead < 4) {
                if (smc_read_cached(g_smcConn, k->key, k->dataSize, bytes) == 0) {
                    double v = 0.0;
                    if (smc_decode(k->dataType, k->dataSize, bytes, &v) && v > 5.0 && v < 125.0) {
                        if (v > maxGPU) maxGPU = v;
                        gpuRead++;
                    }
                }
            }
            if (cpuRead >= 8 && gpuRead >= 4) break;
        }
        if (cpuMaxOut) *cpuMaxOut = maxCPU;
        if (gpuMaxOut) *gpuMaxOut = maxGPU;
    }

    if (readPower) {
        for (int i = 0; i < g_powerKeyCount; i++) {
            CachedSMCKey *k = &g_powerKeys[i];
            if (strcmp(k->keyStr, "PSTR") == 0) {
                if (smc_read_cached(g_smcConn, k->key, k->dataSize, bytes) == 0) {
                    double v = 0.0;
                    if (smc_decode(k->dataType, k->dataSize, bytes, &v) && v >= 0.0 && v <= 500.0) {
                        if (systemPowerOut) *systemPowerOut = v;
                    }
                }
                break;
            }
        }
    }

    pthread_mutex_unlock(&g_smcMutex);
}

// MARK: - IOHIDEventSystemClient Temperature Fallback / Supplement

typedef CFTypeRef (*IOHIDEventSystemClientCreateFn)(CFAllocatorRef);
typedef void (*IOHIDEventSystemClientSetMatchingFn)(CFTypeRef, CFDictionaryRef);
typedef CFArrayRef (*IOHIDEventSystemClientCopyServicesFn)(CFTypeRef);
typedef CFTypeRef (*IOHIDServiceClientCopyPropertyFn)(CFTypeRef, CFStringRef);
typedef CFTypeRef (*IOHIDServiceClientCopyEventFn)(CFTypeRef, int64_t, int32_t, int64_t);
typedef double (*IOHIDEventGetFloatValueFn)(CFTypeRef, int32_t);

static pthread_mutex_t g_hidMutex = PTHREAD_MUTEX_INITIALIZER;
static int g_hidLoaded = 0;
static IOHIDEventSystemClientCreateFn fn_hidCreate = NULL;
static IOHIDEventSystemClientSetMatchingFn fn_hidSetMatch = NULL;
static IOHIDEventSystemClientCopyServicesFn fn_hidCopyServices = NULL;
static IOHIDServiceClientCopyPropertyFn fn_hidCopyProp = NULL;
static IOHIDServiceClientCopyEventFn fn_hidCopyEvent = NULL;
static IOHIDEventGetFloatValueFn fn_hidGetFloat = NULL;
static CFTypeRef g_hidClient = NULL;

static void hid_ensure_loaded(void) {
    if (g_hidLoaded) return;
    g_hidLoaded = 1;
    void *h = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY);
    if (!h) return;
    fn_hidCreate = (IOHIDEventSystemClientCreateFn)dlsym(h, "IOHIDEventSystemClientCreate");
    fn_hidSetMatch = (IOHIDEventSystemClientSetMatchingFn)dlsym(h, "IOHIDEventSystemClientSetMatching");
    fn_hidCopyServices = (IOHIDEventSystemClientCopyServicesFn)dlsym(h, "IOHIDEventSystemClientCopyServices");
    fn_hidCopyProp = (IOHIDServiceClientCopyPropertyFn)dlsym(h, "IOHIDServiceClientCopyProperty");
    fn_hidCopyEvent = (IOHIDServiceClientCopyEventFn)dlsym(h, "IOHIDServiceClientCopyEvent");
    fn_hidGetFloat = (IOHIDEventGetFloatValueFn)dlsym(h, "IOHIDEventGetFloatValue");

    if (fn_hidCreate && fn_hidSetMatch) {
        g_hidClient = fn_hidCreate(kCFAllocatorDefault);
        if (g_hidClient) {
            int pageVal = 0xff00;
            int usageVal = 5;
            CFNumberRef page = CFNumberCreate(kCFAllocatorDefault, kCFNumberIntType, &pageVal);
            CFNumberRef usage = CFNumberCreate(kCFAllocatorDefault, kCFNumberIntType, &usageVal);
            const void *keys[2] = { CFSTR("PrimaryUsagePage"), CFSTR("PrimaryUsage") };
            const void *vals[2] = { page, usage };
            CFDictionaryRef match = CFDictionaryCreate(
                kCFAllocatorDefault, keys, vals, 2,
                &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks
            );
            fn_hidSetMatch(g_hidClient, match);
            CFRelease(match);
            CFRelease(page);
            CFRelease(usage);
        }
    }
}

void hid_bridge_read_temps(HIDTempSnapshot *out) {
    if (!out) return;
    memset(out, 0, sizeof(HIDTempSnapshot));

    pthread_mutex_lock(&g_hidMutex);
    hid_ensure_loaded();
    if (!g_hidClient || !fn_hidCopyServices || !fn_hidCopyProp || !fn_hidCopyEvent || !fn_hidGetFloat) {
        pthread_mutex_unlock(&g_hidMutex);
        return;
    }

    CFArrayRef services = fn_hidCopyServices(g_hidClient);
    if (!services) {
        pthread_mutex_unlock(&g_hidMutex);
        return;
    }

    CFIndex count = CFArrayGetCount(services);
    for (CFIndex i = 0; i < count && out->count < HID_MAX_TEMP_SENSORS; i++) {
        CFTypeRef svc = CFArrayGetValueAtIndex(services, i);
        if (!svc) continue;
        CFTypeRef prop = fn_hidCopyProp(svc, CFSTR("Product"));
        if (!prop) continue;

        char nameBuf[64] = {0};
        if (CFGetTypeID(prop) == CFStringGetTypeID()) {
            CFStringGetCString((CFStringRef)prop, nameBuf, sizeof(nameBuf), kCFStringEncodingUTF8);
        }
        CFRelease(prop);
        if (nameBuf[0] == '\0') continue;

        // Skip calibration pseudo-sensors (tcal)
        if (strstr(nameBuf, "tcal") != NULL) continue;

        CFTypeRef event = fn_hidCopyEvent(svc, 15, 0, 0); // kIOHIDEventTypeTemperature = 15
        if (!event) continue;
        double temp = fn_hidGetFloat(event, 15 << 16);
        CFRelease(event);

        if (temp > 5.0 && temp < 125.0) {
            HIDTempSensor *s = &out->sensors[out->count++];
            strncpy(s->name, nameBuf, sizeof(s->name) - 1);
            s->name[sizeof(s->name) - 1] = '\0';
            s->value = temp;
        }
    }

    CFRelease(services);
    pthread_mutex_unlock(&g_hidMutex);
}

// MARK: - libproc Fast Process Sampler

int proc_bridge_sample(ProcRawSample *buffer, int maxCount) {
    if (!buffer || maxCount <= 0) return 0;

    int numBytes = proc_listallpids(NULL, 0);
    if (numBytes <= 0) return 0;

    int pidCapacity = numBytes / (int)sizeof(pid_t) + 64;
    pid_t *pids = (pid_t *)malloc((size_t)pidCapacity * sizeof(pid_t));
    if (!pids) return 0;

    int actualBytes = proc_listallpids(pids, pidCapacity * (int)sizeof(pid_t));
    int pidCount = actualBytes / (int)sizeof(pid_t);

    mach_timebase_info_data_t tb = {0, 0};
    mach_timebase_info(&tb);
    double toNs = (tb.denom > 0) ? ((double)tb.numer / (double)tb.denom) : 1.0;

    int written = 0;
    for (int i = 0; i < pidCount && written < maxCount; i++) {
        pid_t pid = pids[i];
        if (pid <= 0) continue;

        struct proc_taskinfo ti;
        int ret = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &ti, (int)sizeof(ti));
        if (ret != (int)sizeof(ti)) continue;

        ProcRawSample *sample = &buffer[written];
        sample->pid = pid;
        sample->totalTimeNs = (uint64_t)((double)(ti.pti_total_user + ti.pti_total_system) * toNs);
        sample->residentBytes = ti.pti_resident_size;
        sample->diskReadBytes = 0;
        sample->diskWriteBytes = 0;

        struct rusage_info_v4 ri;
        if (proc_pid_rusage(pid, RUSAGE_INFO_V4, (rusage_info_t *)&ri) == 0) {
            sample->diskReadBytes = ri.ri_diskio_bytesread;
            sample->diskWriteBytes = ri.ri_diskio_byteswritten;
        }

        sample->name[0] = '\0';
        int nameLen = proc_name(pid, sample->name, (uint32_t)sizeof(sample->name));
        if (nameLen <= 0 || sample->name[0] == '\0') {
            char pathBuf[PROC_PIDPATHINFO_MAXSIZE];
            if (proc_pidpath(pid, pathBuf, sizeof(pathBuf)) > 0) {
                const char *slash = strrchr(pathBuf, '/');
                const char *base = slash ? (slash + 1) : pathBuf;
                strncpy(sample->name, base, sizeof(sample->name) - 1);
                sample->name[sizeof(sample->name) - 1] = '\0';
            } else {
                snprintf(sample->name, sizeof(sample->name), "PID %d", pid);
            }
        }
        written++;
    }

    free(pids);
    return written;
}
