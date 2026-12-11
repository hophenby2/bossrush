-- 原MIDI的系统DLS合成音轨和原WAV音效；循环位置使用原始pulse换算。
local data=dofile('mod/GAME/original/ssg/music.lua');local A=dofile('mod/GAME/original/ssg/api.lua')
local Audio={};local count=A.ffi.new('int[1]')
local function sound(e,id)
 local name=e.name..':sound:'..id
 if not e.sound_keys[id]then local pool=GetResourceStatus();SetResourceStatus(e.pool);LoadSound(name,string.format('Resources/SSG/sound/%02d.wav',id));e.sound_keys[id]=name;SetResourceStatus(pool)end
 return name
end
local function play(e,id,x)
 local pan=math.max(-1,math.min(1,(x/64-320)/192))
 PlaySound(sound(e,id),1,pan);e.sound_plays=e.sound_plays+1
end
function Audio.music(e,id)
 if e.music_id==id then return end
 if e.music_key then StopMusic(e.music_key)end;e.music_id=id;e.music_key=nil
 if id<0 then return end
 local row=assert(data[id],'秋霜玉BGM编号越界');local key=e.name..':music:'..id
 if not e.music_keys[id]then
  local pool=GetResourceStatus();SetResourceStatus(e.pool)
  musicList[key]={row.finish,row.finish-row.start,path=row.path}
  LoadMusic(key,row.path,row.finish,row.finish-row.start);e.music_keys[id]=key
  SetResourceStatus(pool)
 end
 PlayMusic(key);e.music_key=key
end
function Audio.start(e)
 e.audio=Audio;e.sound_keys,e.sound_loops,e.music_keys={},{},{};e.sound_plays=0
 local _,music=EnumRes('bgm');for _,key in pairs(music)do StopMusic(key)end
 Audio.music(e,tonumber(e.lib.BRSSG_State()[0].music))
end
function Audio.step(e)
 local events=e.lib.BRSSG_Sounds(count)
 for i=0,count[0]-1 do local v=events[i];local kind,id=tonumber(v.kind),tonumber(v.id)
  if kind==0 then play(e,id,tonumber(v.x));if v.loop~=0 then e.sound_loops[id]=tonumber(v.x)end
  elseif kind==1 then local key=e.sound_keys[id];if key then StopSound(key)end;e.sound_loops[id]=nil
  elseif kind==2 then e.music_fade=nil;Audio.music(e,id)
  end
 end
 for id,x in pairs(e.sound_loops)do if GetSoundState(sound(e,id))~='playing'then play(e,id,x)end end
 local s=e.lib.BRSSG_State()[0];Audio.music(e,tonumber(s.music))
 if e.music_key and s.music_fade>0 then SetBGMVolume(e.music_key,s.music_fade/120)end
end
function Audio.stop(e)
 for _,key in pairs(e.sound_keys or{})do StopSound(key);RemoveResource(e.pool,5,key)end
 for _,key in pairs(e.music_keys or{})do StopMusic(key);RemoveResource(e.pool,4,key);musicList[key]=nil end
 e.sound_keys,e.music_keys,e.sound_loops={},{},{}
end
return Audio
