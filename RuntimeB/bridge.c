#include "OmniWASI.h"
#include "wasm_export.h"
#include <pthread.h>
#include <string.h>
#include "guest.inc"

typedef struct {
    const uint8_t *input;
    uint8_t *output;
    uint32_t available, capacity, written;
} Channel;

static uint32_t transfer(wasm_exec_env_t env, uint32_t fd, uint32_t vectors,
                         uint32_t n, uint32_t result, int writing) {
    wasm_module_inst_t guest = wasm_runtime_get_module_inst(env);
    Channel *io = wasm_runtime_get_custom_data(guest);
    if (!io || fd != (uint32_t)writing || n != 1 ||
        !wasm_runtime_validate_app_addr(guest,vectors,8) ||
        !wasm_runtime_validate_app_addr(guest,result,4)) return 8;
    uint32_t vec[2];
    memcpy(vec,wasm_runtime_addr_app_to_native(guest,vectors),8);
    uint32_t count = vec[1];
    if (!count || !wasm_runtime_validate_app_addr(guest,vec[0],count)) return 21;
    void *data = wasm_runtime_addr_app_to_native(guest,vec[0]);
    if (writing) {
        if (count > io->capacity - io->written) return 27;
        memcpy(io->output+io->written,data,count);
        io->written += count;
    } else {
        if (count > io->available) count = io->available;
        memcpy(data,io->input,count);
        io->input += count;
        io->available -= count;
    }
    memcpy(wasm_runtime_addr_app_to_native(guest,result),&count,4);
    return 0;
}

static uint32_t read_input(wasm_exec_env_t env,uint32_t f,uint32_t v,uint32_t n,uint32_t r) {
    return transfer(env,f,v,n,r,0);
}
static uint32_t write_output(wasm_exec_env_t env,uint32_t f,uint32_t v,uint32_t n,uint32_t r) {
    return transfer(env,f,v,n,r,1);
}

static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static _Alignas(16) uint8_t pool[2*1024*1024];
static NativeSymbol imports[] = {
    {"fd_read", (void*)read_input, "(iiii)i", NULL},
    {"fd_write", (void*)write_output, "(iiii)i", NULL}
};

int32_t omni_filter(const uint8_t *request, uint32_t size, uint8_t *output, uint32_t capacity) {
    if (!request || !output || size<2 || size>33026 || capacity!=32768) return -1;
    if (pthread_mutex_lock(&lock)) return -1;
    int32_t status = -1;
    RuntimeInitArgs args = {0};
    args.mem_alloc_type = Alloc_With_Pool;
    args.mem_alloc_option.pool.heap_buf = pool;
    args.mem_alloc_option.pool.heap_size = sizeof(pool);
    args.native_module_name = "wasi_snapshot_preview1";
    args.native_symbols = imports;
    args.n_native_symbols = 2;
    uint8_t image[sizeof(guest_image)];
    memcpy(image,guest_image,sizeof(image));
    char error[128] = {0};
    if (!wasm_runtime_full_init(&args)) goto done;
    wasm_module_t module = wasm_runtime_load(image,sizeof(image),error,sizeof(error));
    if (module) {
        wasm_module_inst_t guest = wasm_runtime_instantiate(module,32768,0,error,sizeof(error));
        if (guest) {
            Channel io = {request,output,size,capacity,0};
            wasm_runtime_set_custom_data(guest,&io);
            wasm_exec_env_t env = wasm_runtime_create_exec_env(guest,32768);
            if (env) {
                wasm_function_inst_t fn = wasm_runtime_lookup_function(guest,"_start");
                uint32_t argv[2] = {0};
                wasm_runtime_set_instruction_count_limit(env,24000000);
                if (fn && wasm_runtime_call_wasm(env,fn,0,argv) && !io.available)
                    status = (int32_t)io.written;
                wasm_runtime_destroy_exec_env(env);
            }
            wasm_runtime_deinstantiate(guest);
        }
        wasm_runtime_unload(module);
    }
    wasm_runtime_destroy();
done:
    memset(pool,0,sizeof(pool));
    pthread_mutex_unlock(&lock);
    return status;
}
