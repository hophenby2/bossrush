-- 正式播放器执行全部已导出TH12脚本；此检查不代表实际游戏绘制或六作验收。
dofile('THlib/anm/original.lua')
local R=dofile('mod/GAME/original/12/random.lua')
local text,primary=R.adapter(R.new(12345)),R.adapter(R.new(0))
local context={primary_random=primary,text_random=text,dynamic=true,
    global_read=function(id)local camera={0,0,-600,0,300,600};return assert(camera[id-10015])end}
local count,archives=0,0
for name in io.popen([[python3 -c 'import json; print("\n".join(json.load(open("mod/GAME/original/manifest.json"))["12"]))']]):lines()do
        local data=OriginalANM.load(12,name);archives=archives+1
        for id in pairs(data.scripts)do
            local v=OriginalANM.new(12,name,id,nil,nil,text,nil,context)
            for _=1,240 do OriginalANM.step(v)end
            count=count+1
        end
end
assert(archives==44 and count==1254,'TH12原始ANM范围变化，需要重新核对导出清单')
local blank=OriginalANM.new(12,'stgenm06',82)
assert(blank.data.archive=='stgenm06'and blank.sprite_data.archive=='ascii'and blank.sprite==264,'负精灵索引应绑定ascii/264，同时保留原脚本档案')
local sprite=OriginalANM.sprite_info(blank);assert(sprite[4]==6 and sprite[5]==6,'负索引使用原始6×6精灵')
OriginalANM.sprite(blank,0);assert(blank.sprite_data==nil and OriginalANM.sprite_info(blank)==blank.data.sprites[0],'下次正索引应恢复原ANM精灵档案')
print('TH12原始ANM执行检查：'..archives..'个档案、'..count..'个脚本，各240帧；非游戏整体验收')
