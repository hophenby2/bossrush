-- TH02 src/main/units/main_05.cpp::stage_data_load；保留64字节脚本库跨关覆盖与引用别名。
local T={}
local function signed(n,bits)local top=2^bits;return n>=top/2 and n-top or n end
function T.new()
    local s={map={},formations={},scripts={},script_lengths={},lines={}}
    for index=0,39 do local code={};for offset=0,63 do code[offset]=0 end;s.scripts[index]=code end
    for col=0,48 do s.lines[col]={}end;return s
end
function T.load(s,raw,rank,pattern_size,options)
    assert(s and s.scripts and type(pattern_size)=='function','TH02关卡缺少明确的图像尺寸服务')
    local at,limit=1,#raw
    local function byte()assert(at<=limit,'TH02 DT1读取越界');local n=raw:byte(at);at=at+1;return n end
    local function word()local a,b=byte(),byte();return a+b*256 end
    local function short()return signed(word(),16)end
    local function long()local a,b=word(),word();return signed(a+b*65536,32)end
    local size=long();assert(size>=0 and size<=#raw-4,'TH02 DT1声明长度超出文件');limit=4+size
    local count=short();assert(count>=0,'TH02 DT1地图长度为负');s.map_length=count
    for i=0,count-1 do s.map[i]=byte()end
    count=short();assert(count>=0 and count<=128,'TH02 DT1编队数量越过原128槽')
    s.formation_count,s.script_count=count,0
    for i=0,count-1 do
        local f={unknown_00={short(),short()},bullet_x=short(),bullet_y=short(),patnum=short(),cels=short(),frames_per_cel=short(),kill_patnum_offset_unused=short(),
            item=byte(),unknown_11=signed(byte(),8),score=long(),hp=short(),player_collision_disabled=byte()~=0,unknown_19=signed(byte(),8),speed=short()}
        local packed=assert(pattern_size(f.patnum),'TH02 DT1图像槽缺失：'..f.patnum)
        assert(packed>=0 and packed<=65535 and packed%1==0,'TH02图像尺寸不是原WORD格式')
        f.width,f.height=math.floor(packed/256)*8,packed%256
        local speed=f.speed
        if rank==0 then speed=speed*2 elseif rank%256==2 or rank%256==3 then speed=math.floor(speed/2)end
        f.speed=signed(speed%65536,16)
        local script
        if raw:byte(at)==254 then
            byte();script=byte();assert(script<40,'TH02 DT1脚本引用越过原40槽');byte()
        else
            script=s.script_count;assert(script<40,'TH02 DT1脚本分配越过原40槽');local code=s.scripts[script];local offset=0
            repeat
                assert(offset<64,'TH02 DT1脚本越过原64字节');code[offset]=byte();offset=offset+1
            until raw:byte(at)==255
            byte();s.script_lengths[script]=offset;s.script_count=s.script_count+1
        end
        f.script_index,f.script=script,s.scripts[script];s.formations[i]=f
    end
    count=short();assert(count>=0,'TH02 DT1时间表长度为负');s.source_line_count,s.unowned_lines=count,0
    local remaining=limit-at+1
    if count*50>remaining then
        -- 上游POSITION_INDEPENDENCE.md记载：STAGE3声明270行，只有266行。
        -- 原程序余下200字节取决于DOS堆历史；显式修复只截断这段未拥有的内存，不补造敌机。
        assert(options and options.repair_unowned_lines and #raw==14025 and count==270 and remaining==266*50,
            'TH02 DT1时间表包含原文件未拥有的内存，须明确选择已知STAGE3边界修复')
        s.unowned_lines=4;count=266
    end
    s.line_count=count
    for row=0,count-1 do
        s.lines[0][row]=short()
        for col=1,48 do local n=byte();s.lines[col][row]=n==255 and-1 or n end
    end
    s.extents={decoded=#raw,file_consumed=limit,parsed=at-1};return s
end
function T.script_byte(s,slot,ip)
    local address=slot*64+ip
    assert(address>=0 and address<40*64,'TH02脚本读取越过原40×64库')
    return s.scripts[math.floor(address/64)][address%64]
end
return T
