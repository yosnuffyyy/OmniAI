#pragma once
#include <stdint.h>
// The module and linear memory limits are fixed at build time.
int32_t omni_filter(const uint8_t *request, uint32_t size, uint8_t *output, uint32_t capacity);
int32_t omni_python(const uint8_t *request, uint32_t size, uint8_t *output, uint32_t capacity);
