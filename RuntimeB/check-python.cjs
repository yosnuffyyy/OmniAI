const assert = require("node:assert/strict");
const fs = require("node:fs");
const guest = new WebAssembly.Module(fs.readFileSync("RuntimeB/python.wasm"));
assert.deepEqual(WebAssembly.Module.imports(guest).map(i=>[i.module,i.name,i.kind]).sort(),[
  ["wasi_snapshot_preview1","fd_read","function"],["wasi_snapshot_preview1","fd_write","function"]
]);
function invoke(src, mask=0) {
  const request = Buffer.concat([Buffer.from([mask]), Buffer.from(src)]);
  if (process.argv[2]) {
    const {stdout,stderr,status,error} = require("node:child_process").spawnSync(
      process.argv[2],["python"],{input:request,timeout:8000});
    assert.ifError(error);
    assert.equal(status,0,stderr.toString());
    return [stdout[0],stdout.subarray(1).toString()];
  }
  let reply;
  const instance = new WebAssembly.Instance(guest, {wasi_snapshot_preview1:{
    fd_read(fd,ptr,n,count) {
      assert.equal(fd,0); assert.equal(n,1);
      const view = Buffer.from(instance.exports.memory.buffer);
      assert(request.length <= view.readUInt32LE(ptr+4));
      request.copy(view,view.readUInt32LE(ptr));
      view.writeUInt32LE(request.length,count);
      return 0;
    },
    fd_write(fd,ptr,n,count) {
      assert.equal(fd,1); assert.equal(n,1);
      const view = Buffer.from(instance.exports.memory.buffer);
      const size=view.readUInt32LE(ptr+4), start=view.readUInt32LE(ptr);
      reply = Buffer.from(view.subarray(start,start+size));
      view.writeUInt32LE(size,count);
      return 0;
    }
  }});
  instance.exports._start();
  return [reply[0],reply.subarray(1).toString()];
}
assert.deepEqual(invoke("print(sum(range(6)))"),[0,"15\n"]);
assert.deepEqual(invoke("import omnistats\nprint(omnistats.spread([1,7,2]))",1),[0,"6\n"]);
assert.deepEqual(invoke("import omnitext\nprint(omnitext.slug('Hi There'))",2),[0,"hi-there\n"]);
assert.deepEqual(invoke("import omniunits\nprint(int(omniunits.fahrenheit(0)))",4),[0,"32\n"]);
for(const src of ["import omnistats","import os","import socket","open('sample.txt')","print("]) {
  assert.equal(invoke(src)[0],1,src);
}
console.log("Guest imports, output, bundled packages and denied access passed.");
if (process.argv[2]) {
  const result = require("node:child_process").spawnSync(process.argv[2],["python"],{
    input:Buffer.from("\x00while True:\n    pass"),timeout:8000
  });
  assert.ifError(result.error);
  assert.equal(result.status,1,result.stderr.toString());
  assert.match(result.stderr.toString(), /instruction limit exceeded/);
  assert.deepEqual(invoke("print(42)"),[0,"42\n"]);
  console.log("Instruction cap and clean restart passed.");
}
