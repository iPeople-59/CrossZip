#include "CZipBridge.h"
#include <zlib.h>
uint32_t cz_crc32(const void *bytes, unsigned int length) { return (uint32_t)crc32(0, bytes, length); }
