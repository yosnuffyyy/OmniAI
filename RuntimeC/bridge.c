#include <stdlib.h>
#include <string.h>
#include <stdio.h>
#include <stddef.h>
#include <unistd.h>
#include <setjmp.h>
#include <inttypes.h>
#include "OmniLinux.h"
#include "cutils.h"
#include "virtio.h"
#include "machine.h"

#define DISK (4u << 20)
#define BUDGET (80u << 20)
extern const uint8_t oc_bios[], oc_kernel[], oc_image[];

typedef struct Block {
    struct Block *next, *prev;
    size_t size;
    max_align_t align;
} Block;

struct OCGuest {
    VirtMachine *machine;
    CharacterDevice console;
    BlockDevice drive;
    Block *head;
    size_t used;
    jmp_buf trap;
    int stopped, length;
    uint8_t *output;
    uint8_t disk[DISK];
};

// Swift serializes a guest. The active invocation never suspends across a C frame.
static _Thread_local OCGuest *active;
_Noreturn void oc_leave(int reason) { longjmp(active->trap, reason); }
void vm_error(const char *format, ...) { oc_leave(2); }

static void wipe(void *p, size_t n) {
    volatile unsigned char *b = p;
    while (n--) *b++ = 0;
}

void *oc_alloc(size_t n) {
    if (active->used > BUDGET - sizeof(Block) || n > BUDGET - sizeof(Block) - active->used)
        oc_leave(2);
    Block *b = malloc(sizeof(Block) + n);
    if (!b) oc_leave(2);
    b->size = n;
    b->prev = NULL;
    b->next = active->head;
    if (b->next) b->next->prev = b;
    active->head = b;
    active->used += n + sizeof(Block);
    return b + 1;
}

void oc_release(void *p) {
    if (!p) return;
    Block *b = (Block *)p - 1;
    if (b->prev) b->prev->next = b->next;
    else active->head = b->next;
    if (b->next) b->next->prev = b->prev;
    active->used -= b->size + sizeof(Block);
    wipe(p,b->size);
    free(b);
}

void *oc_resize(void *p, size_t n) {
    void *new_block = oc_alloc(n);
    if (p) {
        size_t old = ((Block *)p - 1)->size;
        memcpy(new_block,p,n < old ? n : old);
        oc_release(p);
    }
    return new_block;
}

char *oc_duplicate(const char *s) {
    size_t n = strlen(s) + 1;
    return memcpy(oc_alloc(n), s, n);
}

static int64_t sectors(BlockDevice *device) { return DISK / 512; }
static uint8_t *page(BlockDevice *device, uint64_t offset, int n) {
    if (offset >= DISK / 512 || n < 0 || n > DISK / 512 - offset) oc_leave(2);
    return ((OCGuest *)device->opaque)->disk + offset * 512;
}

static int read_disk(BlockDevice *d, uint64_t sector, uint8_t *buf, int n,
                     BlockDeviceCompletionFunc *cb, void *ctx) {
    uint8_t *src = page(d,sector,n);
    memcpy(buf,src,n * 512);
    return 0;
}

static int write_disk(BlockDevice *d, uint64_t sector, const uint8_t *buf, int n,
                      BlockDeviceCompletionFunc *cb, void *ctx) {
    uint8_t *dst = page(d,sector,n);
    memcpy(dst,buf,n * 512);
    return 0;
}

static void emit(void *ctx, const uint8_t *bytes, int n) {
    OCGuest *g = ctx;
    if (!g->output || n < 0 || n > 65536 - g->length) oc_leave(2);
    memcpy(g->output + g->length, bytes, n);
    g->length += n;
}

const uint8_t *oc_root(void) { return oc_image; }

void oc_destroy(OCGuest *g) {
    if (!g) return;
    active = g;
    while (g->head) oc_release(g->head + 1);
    active = NULL;
    wipe(g,sizeof(*g));
    free(g);
}

OCGuest *oc_start(const uint8_t *disk, int size) {
    if (!disk || size != DISK || active) return NULL;
    OCGuest *g = calloc(1,sizeof(*g));
    if (!g) return NULL;
    active = g;
    if (setjmp(g->trap)) { oc_destroy(g); return NULL; }
    memcpy(g->disk,disk,DISK);
    g->drive = (BlockDevice){sectors,read_disk,write_disk,g};
    g->console = (CharacterDevice){g,emit,NULL};
    VirtMachineParams p = {0};
    p.vmc = &riscv_machine_class;
    p.machine_name = "riscv64";
    p.ram_size = 64u << 20;
    p.rtc_real_time = 1;
    p.console = &g->console;
    p.drive_count = 1;
    p.tab_drive[0].block_dev = &g->drive;
    p.cmdline = "console=hvc0 root=/dev/vda rw init=/bin/sh quiet";
    p.files[VM_FILE_BIOS] = (VMFileEntry){NULL,(uint8_t *)oc_bios,53786};
    p.files[VM_FILE_KERNEL] = (VMFileEntry){NULL,(uint8_t *)oc_kernel,3946740};
    g->machine = p.vmc->virt_machine_init(&p);
    if (!g->machine || !g->machine->console_dev) oc_leave(2);
    active = NULL;
    return g;
}

int oc_step(OCGuest *g, const uint8_t *in, int count, uint8_t *out, int capacity, int *written) {
    if (!g || g->stopped || active || count < 0 || count > 512 || (!in && count)
        || !out || capacity != 65536 || !written) return -1;
    active = g;
    g->length = 0;
    g->output = out;
    int result = -1;
    switch (setjmp(g->trap)) {
    case 0: {
        VirtMachine *m = g->machine;
        VIRTIODevice *c = m->console_dev;
        int n = 0;
        if (count && virtio_console_can_write_data(c)) {
            int available = virtio_console_get_write_len(c);
            if (available <= 0) oc_leave(2);
            n = available < count ? available : count;
            if (virtio_console_write_data(c,in,n) != n) oc_leave(2);
        }
        // The timer API rounds sub-millisecond waits to zero. Yield on quiet
        // slices too, so a sleeping CPU cannot exhaust its slices before IRQ.
        int delay = virt_machine_get_sleep_duration(m,1);
        if (!n) usleep(delay ? 1000 : 250);
        virt_machine_interp(m,250000);
        result = n + 1;
        break;
    }
    case 1: g->stopped = 1; result = 0; break;
    default: g->stopped = -1; result = -1; break;
    }
    *written = g->length;
    g->output = NULL;
    active = NULL;
    return result;
}

int oc_snapshot(OCGuest *g, uint8_t *out, int size) {
    if (!g || g->stopped != 1 || !out || size != DISK) return 0;
    memcpy(out,g->disk,DISK);
    return 1;
}
