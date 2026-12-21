#include "OmniLinux.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static uint8_t disk[4194304], output[65536];
static char transcript[65537];

static void exchange(OCGuest *vm, const char *line, const char *expected) {
    static int stage;
    ++stage;
    int length = 0, last = 0, slices = 0;
    for (int i = 0; i < 6000; i++) {
        int n = 0;
        int r = oc_step(vm, (const uint8_t *)line, strlen(line),output,sizeof output,&n);
        last = r;
        slices++;
        if (r < 0 || n > 65536-length) break;
        memcpy(transcript+length,output,n);
        length += n;
        transcript[length] = 0;
        if (!r) {
            if (!expected) return;
            break;
        }
        line += r-1;
        if (expected && !*line && strstr(transcript,expected)) return;
    }
    fprintf(stderr,"Stage %d stopped at slice %d with status %d and %d bytes\n",stage,slices,last,length);
    exit(1);
}

int main(void) {
    memcpy(disk,oc_root(),sizeof disk);
    for (int i=0; i<2; ++i) {
        OCGuest *vm = oc_start(disk,sizeof disk);
        if (!vm || oc_snapshot(vm,disk,sizeof disk)) return 1;
        exchange(vm,"","# ");
        puts("Boot passed");
        exchange(vm,"/bin/busybox uname -sm; echo end'Omni'\n","endOmni");
        if (!strstr(transcript,"Linux riscv64")) return 2;
        if (!i) exchange(vm,"echo 'sample' > /note; echo end'Omni'\n","endOmni");
        exchange(vm,"/bin/busybox cat /note; echo end'Omni'\n","endOmni");
        if (!strstr(transcript,"sample")) return 3;
        exchange(vm,"/bin/busybox sync; /bin/busybox poweroff -f\n",NULL);
        if (!oc_snapshot(vm,disk,sizeof disk)) return 4;
        oc_destroy(vm);
    }
    puts("Embedded interpreter readback after two cold boots passed.");
}
