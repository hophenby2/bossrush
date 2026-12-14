-- 触控绑定的生命周期回归：热编译后，旧关卡不能被输入回调持有。
local ffi=require('ffi')
jit.opt.start('hotloop=1','hotexit=1','maxtrace=8192')
KeyState={}
IsValid=function(o)return o.valid end
TouchInputMovement=function(_,_,speed)return speed,0 end
local Touch=dofile('mod/GAME/original/native_touch.lua')
local weak={__mode='v'}
local function count(t)local n=0;for _ in pairs(t)do n=n+1 end;return n end
local function gc()collectgarbage();collectgarbage()end

-- 保留故障结构作为对照：每关独立原型的闭包会被调用守卫当作常量。
local legacy=[[
return function(carrier,state)
 return function()
  if not TouchInputMovement or not KeyState or type(KeyState.touch_x)~='number' then return end
  if state.preparing then return end
  return IsValid(carrier)
 end
end
]]
local before=setmetatable({},weak)
local function old_session(i)
 local state={preparing=false,payload=ffi.new('uint8_t[?]',262144)};local carrier={valid=true}
 before[i]=state
 local callback=assert(loadstring(legacy))()(carrier,state)
 for _=1,1000 do callback()end
end
for i=1,48 do old_session(i)end
gc();local retained=count(before)
assert(retained==48,'未复现旧闭包的JIT持有')
jit.flush();gc();assert(count(before)==0,'对照夹具还存在其他强引用')

local results={}
for _,touching in ipairs({false,true})do
 KeyState=touching and{touch_x=10,touch_y=0}or{}
 local owners=setmetatable({},weak);local carriers=setmetatable({},weak);local bindings={}
 local function session(i)
  local state={preparing=false,payload=ffi.new('uint8_t[?]',262144)};local carrier={valid=true}
  owners[i],carriers[i]=state,carrier
  -- 故意保留绑定，证明即使被JIT或外部调用方持有也不能拥有旧会话。
  local binding=dofile('mod/GAME/original/native_touch.lua').bind(carrier,128,0,224,state)
  bindings[i]=binding
  for _=1,1000 do binding(0,0,256,1)end
 end
 for i=1,48 do session(i)end
 gc();assert(count(owners)==0 and count(carriers)==0,'触控绑定仍持有旧会话或自机')
 for _,binding in ipairs(bindings)do assert(binding(0,0,256,1)==nil,'已释放会话仍能移动')end
 results[#results+1]=touching and'touch=0' or'no_touch=0'
end

-- 前置准备、移动速度和控制锁仍在有效会话上生效。
local carrier,state={valid=true},{preparing=true}
local binding=Touch.bind(carrier,128,0,224,state)
KeyState={touch_x=10,touch_y=0}
assert(binding(0,0,256,1)==nil)
state.preparing=false
local dx,dy=binding(0,0,256,1);assert(dx==256 and dy==0)
carrier.lock=true;dx,dy=binding(0,0,256,1);assert(dx==0 and dy==0)
print('触控绑定JIT回收通过 legacy='..retained..' '..table.concat(results,' '))
