// Fixed OmniCode text guest. One request on stdin, one response on stdout.
// No paths, environment, imports beyond WASI Preview 1 fd_read/fd_write.
typedef unsigned int U;
typedef unsigned char Byte;
#define LIMIT 32768
static Byte input[LIMIT + 260], output[LIMIT + 1];
#ifdef __wasm__
typedef struct { Byte *buffer; U count; } Vector;
#define WASI(name) __attribute__((import_module("wasi_snapshot_preview1"), import_name(name)))
WASI("fd_read") extern U receive(U, Vector *, U, U *);
WASI("fd_write") extern U send_bytes(U, Vector *, U, U *);
static int transfer(U writing, Byte *bytes, U size) {
    Vector vec = {bytes, size};
    U count = 0;
    U error = writing ? send_bytes(1, &vec, 1, &count) : receive(0, &vec, 1, &count);
    return error || count > size ? -1 : (int)count;
}
#else
#include <unistd.h>
static int transfer(U writing, Byte *bytes, U size) {
    return writing ? (int)write(1,bytes,size) : (int)read(0,bytes,size);
}
#endif

static U number(Byte *out, U value) {
    U count = value >= 10 ? number(out, value / 10) : 0;
    out[count] = '0' + value % 10;
    return count + 1;
}
static int same(const Byte *a, const Byte *b, U length) {
    for (U i=0;i<length;i++) if (a[i]!=b[i]) return 0;
    return 1;
}
static U filter(Byte mode, Byte *arg, U length, Byte *data, U size) {
    U n=0, lines=0, words=0, inside=0;
    for (U i=0;i<size;i++) {
        Byte c=data[i];
        if(c=='\n') lines++;
        U nonspace = !(c==' ' || (c>=9 && c<=13));
        if(nonspace && !inside) words++;
        inside=nonspace;
    }
    if (mode=='l' || mode=='w' || mode=='b' || mode=='a') {
        if(mode=='l'||mode=='a') n+=number(output+n,lines);
        if(mode=='a') output[n++]=' ';
        if(mode=='w'||mode=='a') n+=number(output+n,words);
        if(mode=='a') output[n++]=' ';
        if(mode=='b'||mode=='a') n+=number(output+n,size);
        output[n++]='\n';
        return n;
    }
    U limit=0;
    if(mode=='h'||mode=='t') {
        if(length>4) return 0;
        for(U i=0;i<length;i++) {
            if(arg[i]<'0'||arg[i]>'9') return 0;
            limit=10*limit+arg[i]-'0';
        }
    }
    U total=lines+(size && data[size-1]!='\n');
    U row=0,prev=0,prevlen=0;
    for(U start=0;start<size;) {
        U end=start;
        while(end<size && data[end]!='\n') end++;
        U len=end-start;
        int keep = mode=='c' || (mode=='h'&&row<limit) || (mode=='t'&&row+limit>=total);
        if(mode=='g' && length<=len) {
            for(U j=start;j<=end-length;j++) {
                if(same(data+j,arg,length)) {keep=1;break;}
            }
        }
        if(mode=='u') keep=!row || len!=prevlen || !same(data+start,data+prev,len);
        prev=start;
        prevlen=len;
        if(end<size) end++;
        if(keep) for(U j=start;j<end;j++) output[n++]=data[j];
        start=end;
        row++;
    }
    return n;
}

#ifdef __wasm__
__attribute__((export_name("_start"))) void start(void)
#else
int main(void)
#endif
{
    U size=0;
    while(size<sizeof(input)) {
        int amount=transfer(0,input+size,sizeof(input)-size);
        if(amount<=0) break;
        size+=(U)amount;
    }
    U split=1;
    while(split<size && input[split]!='\n') split++;
    if(split<size && split<=257 && size-split-1<=LIMIT) {
        U n=filter(input[0],input+1,split-1,input+split+1,size-split-1);
        U offset=0;
        while(offset<n) {
            int amount=transfer(1,output+offset,n-offset);
            if(amount<=0) break;
            offset+=(U)amount;
        }
    }
#ifndef __wasm__
    return 0;
#endif
}
