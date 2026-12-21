#pragma once
#include <stdint.h>

typedef struct OCGuest OCGuest;
const uint8_t *oc_root(void);
OCGuest *oc_start(const uint8_t *disk, int size);
// One bounded slice. Returns consumed bytes plus one, zero on power off, negative on error.
int oc_step(OCGuest *vm, const uint8_t *input, int count, uint8_t *out, int capacity, int *written);
int oc_snapshot(OCGuest *vm, uint8_t *out, int size);
void oc_destroy(OCGuest *vm);
