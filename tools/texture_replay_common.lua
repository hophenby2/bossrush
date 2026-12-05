-- 两种Windows引擎共用墙钟与输入；纹理内容由同一发行包解出。
local ffi=require('ffi')
ffi.cdef[[int __stdcall QueryPerformanceCounter(int64_t*);int __stdcall QueryPerformanceFrequency(int64_t*);
void* __stdcall GetCurrentThread(void);int __stdcall SetThreadPriority(void*,int);]]
local kernel=ffi.load('kernel32');local ticks,frequency=ffi.new('int64_t[1]'),ffi.new('int64_t[1]')
assert(kernel.QueryPerformanceFrequency(frequency)~=0)
assert(kernel.SetThreadPriority(kernel.GetCurrentThread(),2)~=0)
local R={data=dofile('manifest.lua'),result={ok=false}}
function R.now() assert(kernel.QueryPerformanceCounter(ticks)~=0);return tonumber(ticks[0])/tonumber(frequency[0])*1000 end
function R.save(ok,message)
    R.result.ok,R.result.error=ok,message
    local file=assert(io.open('result.json','wb'));file:write((cjson or json).encode(R.result));file:close()
end
function R.load(fn)
    local start=R.now();local count=0
    for _,row in ipairs(R.data.requests) do fn(row,count+1);count=count+1 end
    R.result.api_ms=R.now()-start;R.result.requests=count;R.result.jit=jit and jit.version
end
return R
