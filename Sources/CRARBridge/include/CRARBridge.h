#ifndef CRARBRIDGE_H
#define CRARBRIDGE_H
#include <stdint.h>
#include <stddef.h>
typedef int (*cz_rar_callback)(void *context, uint64_t bytes);
void *cz_rar_open(const char *path, const char *password, cz_rar_callback callback, void *context, int *error);
void cz_rar_close(void *archive);
size_t cz_rar_count(void *archive);
const char *cz_rar_name(void *archive, size_t index);
uint64_t cz_rar_size(void *archive, size_t index);
double cz_rar_mtime(void *archive, size_t index);
int cz_rar_kind(void *archive, size_t index);
int cz_rar_extract(void *archive, size_t index, int fd, cz_rar_callback callback, void *context);
#endif
