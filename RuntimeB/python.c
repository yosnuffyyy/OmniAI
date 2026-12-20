// PocketPy guest. All importable add-ons are compiled in, with no filesystem.
#include "pocketpy.h"
#include <string.h>
#include <time.h>
typedef unsigned int U;
typedef struct { void *buffer; U count; } Vector;
#define WASI(name) __attribute__((import_module("wasi_snapshot_preview1"), import_name(name)))
WASI("fd_read") extern U receive(U, Vector *, U, U *);
WASI("fd_write") extern U send_bytes(U, Vector *, U, U *);

static char source[32770], output[32768];
static U used = 1;
static void emit(const char *text) {
    U length = strlen(text);
    if(length > sizeof(output)-used) __builtin_trap();
    memcpy(output+used,text,length);
    used += length;
}
static void flush(void) {}
clock_t clock(void) { return 0; }
time_t time(time_t *dest) { if (dest) *dest = 0; return 0; }
static void install(const char *name, const char *body) {
    if(!py_exec(body, name, EXEC_MODE, py_newmodule(name))) __builtin_trap();
}
__attribute__((export_name("_start"))) void start(void) {
    U size = 0;
    Vector in = {source,sizeof(source)-1};
    if(receive(0,&in,1,&size) || !size || size >= sizeof(source)) __builtin_trap();
    source[size] = 0;
    py_initialize();
    py_callbacks()->print = emit;
    py_callbacks()->flush = flush;
    if(source[0]&1) install("omnistats",
        "__version__ = '1.0.0'\n"
        "def mean(values):\n    return sum(values) / len(values)\n"
        "def median(values):\n    s = sorted(values)\n    n = len(s)\n    return (s[n//2]+s[(n-1)//2])/2\n"
        "def spread(values):\n    return max(values)-min(values)\n");
    if(source[0]&2) install("omnitext",
        "__version__ = '1.0.0'\n"
        "def slug(text):\n    return '-'.join(text.lower().split())\n"
        "def counts(text):\n    result = {}\n    for word in text.lower().split():\n        result[word] = result.get(word,0)+1\n    return result\n");
    if(source[0]&4) install("omniunits",
        "__version__ = '1.0.0'\n"
        "def celsius(f):\n    return (f-32)*5/9\n"
        "def fahrenheit(c):\n    return c*9/5+32\n"
        "def kilometers(miles):\n    return miles*1.609344\n");
    if(!py_exec(source+1,"<project>",EXEC_MODE,NULL)) {
        output[0] = 1;
        char *message = py_formatexc();
        if(message) emit(message);
    }
    Vector out = {output,used};
    U sent;
    if(send_bytes(1,&out,1,&sent) || sent!=used) __builtin_trap();
}

// Deny libc's optional WASI services at link time. No delegation to host descriptors.
#include <wasi/api.h>
__wasi_errno_t __wrap___wasi_fd_close(__wasi_fd_t fd) { return __WASI_ERRNO_BADF; }
__wasi_errno_t __wrap___wasi_fd_fdstat_get(__wasi_fd_t fd,__wasi_fdstat_t *p) { return __WASI_ERRNO_BADF; }
__wasi_errno_t __wrap___wasi_fd_prestat_get(__wasi_fd_t fd,__wasi_prestat_t *p) { return __WASI_ERRNO_BADF; }
__wasi_errno_t __wrap___wasi_fd_prestat_dir_name(__wasi_fd_t fd,uint8_t *p,__wasi_size_t n) { return __WASI_ERRNO_BADF; }
__wasi_errno_t __wrap___wasi_fd_seek(__wasi_fd_t fd,__wasi_filedelta_t d,__wasi_whence_t whence,__wasi_filesize_t *p) { return __WASI_ERRNO_BADF; }
__wasi_errno_t __wrap___wasi_clock_time_get(__wasi_clockid_t id,__wasi_timestamp_t precision,__wasi_timestamp_t *p) { return __WASI_ERRNO_NOSYS; }
_Noreturn void __wrap___wasi_proc_exit(__wasi_exitcode_t code) { __builtin_trap(); }
