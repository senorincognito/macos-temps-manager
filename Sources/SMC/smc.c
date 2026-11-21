#include "smc.h"
#include <IOKit/IOKitLib.h>
#include <string.h>

#define KERNEL_INDEX_SMC   2
#define SMC_CMD_READ_BYTES 5
#define SMC_CMD_READ_INDEX 8
#define SMC_CMD_READ_KEYINFO 9

typedef struct { char major, minor, build, reserved; uint16_t release; } SMCVers;
typedef struct { uint16_t version, length; uint32_t cpuPLimit, gpuPLimit, memPLimit; } SMCPLimit;
typedef struct { uint32_t dataSize; uint32_t dataType; char dataAttributes; } SMCKeyInfo;

typedef struct {
    uint32_t   key;
    SMCVers    vers;
    SMCPLimit  pLimitData;
    SMCKeyInfo keyInfo;
    char       result;
    char       status;
    char       data8;
    uint32_t   data32;
    uint8_t    bytes[32];
} SMCParam;

static io_connect_t conn = 0;

static uint32_t fourcc(const char *s) {
    return ((uint32_t)(uint8_t)s[0] << 24) | ((uint32_t)(uint8_t)s[1] << 16) |
           ((uint32_t)(uint8_t)s[2] << 8)  |  (uint32_t)(uint8_t)s[3];
}

static void unfourcc(uint32_t v, char out[5]) {
    out[0] = (char)(v >> 24); out[1] = (char)(v >> 16);
    out[2] = (char)(v >> 8);  out[3] = (char)v; out[4] = 0;
}

static bool call(SMCParam *in, SMCParam *out) {
    size_t outSize = sizeof(SMCParam);
    kern_return_t kr = IOConnectCallStructMethod(conn, KERNEL_INDEX_SMC,
                                                 in, sizeof(SMCParam), out, &outSize);
    return kr == KERN_SUCCESS && out->result == 0;
}

bool smc_open(void) {
    if (conn) return true;
    io_service_t svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!svc) return false;
    kern_return_t kr = IOServiceOpen(svc, mach_task_self(), 0, &conn);
    IOObjectRelease(svc);
    return kr == KERN_SUCCESS;
}

void smc_close(void) {
    if (conn) { IOServiceClose(conn); conn = 0; }
}

bool smc_read_key(const char *key, char type[5], uint8_t bytes[32], uint32_t *size) {
    SMCParam in = {0}, out = {0};
    in.key = fourcc(key);
    in.data8 = SMC_CMD_READ_KEYINFO;
    if (!call(&in, &out)) return false;

    SMCKeyInfo info = out.keyInfo;
    if (info.dataSize > 32) return false;

    memset(&in, 0, sizeof in); memset(&out, 0, sizeof out);
    in.key = fourcc(key);
    in.keyInfo.dataSize = info.dataSize;
    in.data8 = SMC_CMD_READ_BYTES;
    if (!call(&in, &out)) return false;

    unfourcc(info.dataType, type);
    memcpy(bytes, out.bytes, 32);
    *size = info.dataSize;
    return true;
}

uint32_t smc_key_count(void) {
    char type[5]; uint8_t b[32]; uint32_t sz;
    if (!smc_read_key("#KEY", type, b, &sz)) return 0;
    return ((uint32_t)b[0] << 24) | ((uint32_t)b[1] << 16) | ((uint32_t)b[2] << 8) | b[3];
}

bool smc_key_at_index(uint32_t index, char key[5]) {
    SMCParam in = {0}, out = {0};
    in.data8 = SMC_CMD_READ_INDEX;
    in.data32 = index;
    if (!call(&in, &out)) return false;
    unfourcc(out.key, key);
    return true;
}
