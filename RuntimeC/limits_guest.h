// Force-included only in the pinned interpreter translation units.
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <assert.h>
#include <unistd.h>
#include <sys/time.h>
#include <time.h>
#include <fcntl.h>
#include <ctype.h>
#include <inttypes.h>

void *oc_alloc(size_t size);
void *oc_resize(void *ptr, size_t size);
void oc_release(void *ptr);
char *oc_duplicate(const char *s);
_Noreturn void oc_leave(int reason);
#define malloc oc_alloc
#define realloc oc_resize
#define free oc_release
#define strdup oc_duplicate
#define exit(code) oc_leave((code) == 0 ? 1 : 2)
#define abort() oc_leave(2)
#undef assert
#define assert(expr) ((expr) ? (void)0 : oc_leave(2))
#define printf(...) ((void)0)
#define fprintf(...) ((void)0)
#define puts(...) ((void)0)
