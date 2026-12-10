-- TH02包内素材所有者。BFNT/MPN为master.lib两作共用格式，只复用字节解码，不复用TH04关卡状态。
local Raw=dofile('mod/GAME/original/pc98/assets.lua');local Sprite=dofile('mod/GAME/original/pc98/th04_sprites.lua');local Tile=dofile('mod/GAME/original/pc98/th04_background.lua');local Stage=dofile('mod/GAME/original/pc98/th02_stage.lua');local A={}
function A.read(a,name)return Raw.read(a.raw,'a1/'..name:upper())end
function A.load_patterns(a,name,first)
    if first~=nil then a.cursor=first end;local sheet=Sprite.new(A.read(a,name));assert(a.cursor+sheet.count<=512,'TH02精灵登记越过原512槽')
    for i=0,sheet.count-1 do a.slots[a.cursor+i]={sheet=sheet,image=i}end;a.cursor=a.cursor+sheet.count;return sheet
end
function A.cancel(a,index)
    if index<a.cursor and a.slots[index]then a.slots[index]=nil;if index+1==a.cursor then repeat a.cursor=a.cursor-1 until a.cursor==0 or a.slots[a.cursor-1]end end
end
function A.clean(a,first,last)for i=first,math.min(last,a.cursor-1)do A.cancel(a,i)end end
function A.pattern_size(a,index)local s=a.slots[index];if not s then return 0 end;return s.sheet.width/8*256+s.sheet.height end
function A.new(options)
    local a={raw=Raw.new(2),slots={},cursor=0,data=Stage.new(),options=options or{}}
    for _,name in ipairs({'miko.bft','miko32.bft','miko16.bft'})do A.load_patterns(a,name)end;assert(a.cursor==128,'TH02全局精灵槽分界变化');return a
end
function A.stage(a,id,rank)
    assert(id>=0 and id<=5,'TH02关卡素材号越界');for i=192,128,-1 do A.cancel(a,i)end;local prefix='stage'..id
    for _,ext in ipairs({'.bft','.bmt','.bbt'})do A.load_patterns(a,prefix..ext)end
    Stage.load(a.data,A.read(a,prefix..'.dt1'),rank,function(n)return A.pattern_size(a,n)end,a.options)
    local map=A.read(a,prefix..'.map');assert(#map==3082 and map:sub(1,10)=='MIKO_MAP  ','TH02固定16段MAP格式变化')
    local sections={};for section=0,15 do local rows={};sections[section]=rows;for row=0,7 do local columns={};rows[row]=columns;for col=0,23 do columns[col]=map:byte(11+section*192+row*24+col)end end end
    local tiles=Tile.tiles(A.read(a,prefix..'.mpn'));local palette={};for i=0,15 do palette[i]={r=tiles.palette[i*3],g=tiles.palette[i*3+1],b=tiles.palette[i*3+2]}end
    return{stage=id,data=a.data,sections=sections,tiles=tiles,palette=palette,dialog=A.read(a,prefix..'.txt')}
end
return A
