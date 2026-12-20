#include "OmniWASI.h"
#include <stdio.h>
int main(int argc, char **argv) {
    uint8_t input[33026],output[32768];
    size_t size = fread(input,1,sizeof(input),stdin);
    int32_t count = (argc == 2 ? omni_python : omni_filter)(input,(uint32_t)size,output,sizeof(output));
    if (count < 0) return 1;
    return fwrite(output,1,count,stdout) == (size_t)count ? 0:1;
}
