#ifndef SMC_H
#define SMC_H

#include <stdint.h>
#include <stdbool.h>

/// Opens a connection to the AppleSMC driver. Returns true on success.
bool smc_open(void);
void smc_close(void);

/// Total number of SMC keys exposed by this machine.
uint32_t smc_key_count(void);

/// Fills `key` (5 bytes incl. NUL) with the key at `index`.
bool smc_key_at_index(uint32_t index, char key[5]);

/// Reads a key. `type` receives the 4-char data type (5 bytes incl. NUL),
/// `bytes` receives up to 32 bytes of raw data, `size` the data length.
bool smc_read_key(const char *key, char type[5], uint8_t bytes[32], uint32_t *size);

#endif
