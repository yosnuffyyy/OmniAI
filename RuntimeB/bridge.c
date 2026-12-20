#include "OmniWASI.h"
#include "wasm_export.h"
#include <pthread.h>
#ifdef OMNI_TEST_PROBE
#include <stdio.h>
#endif
#include <stdlib.h>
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
static NativeSymbol imports[] = {
    {"fd_read", (void*)read_input, "(iiii)i", NULL},
    {"fd_write", (void*)write_output, "(iiii)i", NULL}
};

static int32_t run(int python, const uint8_t *request, uint32_t size, uint8_t *output, uint32_t capacity) {
    if (!request || !output || size<(python?1:2) || size>(python?32769:33026) || capacity!=32768) return -1;
    if (pthread_mutex_lock(&lock)) return -1;
    int32_t status = -1;
    uint32_t pool_size = (python ? 16 : 2)*1024*1024;
    uint32_t image_size = python ? sizeof(python_image) : sizeof(guest_image);
    uint32_t stack_size = python ? 262144 : 32768;
    void *pool = calloc(1,pool_size);
    uint8_t *image = malloc(image_size);
    if (!pool || !image) goto done;
    RuntimeInitArgs args = {0};
    args.mem_alloc_type = Alloc_With_Pool;
    args.mem_alloc_option.pool.heap_buf = pool;
    args.mem_alloc_option.pool.heap_size = pool_size;
    args.native_module_name = "wasi_snapshot_preview1";
    args.native_symbols = imports;
    args.n_native_symbols = 2;
    memcpy(image,python ? python_image : guest_image,image_size);
    char error[128] = {0};
    if (!wasm_runtime_full_init(&args)) goto done;
    wasm_module_t module = wasm_runtime_load(image,image_size,error,sizeof(error));
    if (module) {
        wasm_module_inst_t guest = wasm_runtime_instantiate(module,stack_size,0,error,sizeof(error));
        if (guest) {
            Channel io = {request,output,size,capacity,0};
            wasm_runtime_set_custom_data(guest,&io);
            wasm_exec_env_t env = wasm_runtime_create_exec_env(guest,stack_size);
            if (env) {
                wasm_function_inst_t fn = wasm_runtime_lookup_function(guest,"_start");
                uint32_t argv[2] = {0};
                wasm_runtime_set_instruction_count_limit(env,python ? 120000000 : 24000000);
                if (fn && wasm_runtime_call_wasm(env,fn,0,argv) && !io.available)
                    status = (int32_t)io.written;
#ifdef OMNI_TEST_PROBE
                if (status < 0 && wasm_runtime_get_exception(guest))
                    fprintf(stderr,"Guest stopped: %s\n",wasm_runtime_get_exception(guest));
#endif
                wasm_runtime_destroy_exec_env(env);
            }
            wasm_runtime_deinstantiate(guest);
        }
        wasm_runtime_unload(module);
    }
#ifdef OMNI_TEST_PROBE
    if (status < 0 && error[0]) fprintf(stderr,"WAMR: %s\n",error);
#endif
    wasm_runtime_destroy();
done:
    free(image);
    if (pool) {
        volatile uint8_t *bytes = pool;
        for (uint32_t i=0; i<pool_size; ++i) bytes[i] = 0;
        free(pool);
    }
    pthread_mutex_unlock(&lock);
    return status;
}

int32_t omni_filter(const uint8_t *request, uint32_t size, uint8_t *output, uint32_t capacity) {
    return run(0,request,size,output,capacity);
}

int32_t omni_python(const uint8_t *request, uint32_t size, uint8_t *output, uint32_t capacity) {
    return run(1,request,size,output,capacity);
}
