-- Graphics and one-shot sounds submitted by the user's original client.
-- All lookups consult the active LuaSTG resource pool, including on retry.
local tiles={[3]=8,[7]=3,[8]=8,[10]=8,[12]=8,[13]=8,[15]=8,[16]=8,[17]=8,[18]=8,
    [19]=8,[20]=8,[21]=8,[23]=8,[27]=2,[28]=4,[29]=8,[33]=8}
local count={[3]=9,[4]=4,[5]=8}
local function group(name,kind,game)
    if game==3 then
        if name=='mob' and kind==10 then return 4,1 end
        if name=='b' and kind==52 then return 8,1 end
    end
    if name=='b' then return tiles[kind] or 1,kind==28 and 3 or 1 end
    if name=='pilot' then return 8,3 end
    if name=='boss' then return 4,3 end
    if name=='mob' then
        if count[kind] then return count[kind],1 end
        return 4,3
    end
    return 1,1
end
local Field=Class(object,{
    init=function(o,media,row)
        o.layer,o.group,o.bound,o.colli=LAYER.BG+.5,GROUP.GHOST,false,false
        o.field=media.image('field',row.stage-1)
        if row.role=='spell' then o.spell=media.image('spell',row.stage-1) end
        o.media=media
    end,
    render=function(o)
        -- Static stage and spell layers. Keep the playfield aspect ratio.
        local function layer(img,alpha)
            local w,h=GetTextureSize(img)
            local scale=math.max(384/w,448/h)
            SetImageState(img,'',Color(alpha,255,255,255))
            Render(img,0,0,0,scale,scale)
            SetImageState(img,'',Color(255,255,255,255))
        end
        SetImageState('white','',Color(255,8,8,16))
        RenderRect('white',-192,192,-224,224)
        SetImageState('white','',Color(255,255,255,255))
        layer(o.field,175)
        if o.spell then layer(o.spell,115) end
        o.media.stats.fields=o.media.stats.fields+1
    end
})
return function(game)
    local path=('Resources/LenEn/Le%02d/media/'):format(game.game)
    local prefix=('lenen-%d-'):format(game.game)
    local M={stats={fields=0,mobs=0,bosses=0,shots=0,lasers=0,sounds=0,players=0,items=0}}
    M.enemyDeath=game.game==3 and 33 or 32
    M.damageUnit=115.5/(game.game==3 and 10020 or 9300)
    local function sheet(name,index)
        local id=name..index
        local key=prefix..id
        local w,h=group(name,index,game.game)
        if not CheckRes('tex',key) then
            LoadTexture(key,path..id..'.png')
            local x,y=GetTextureSize(key)
            if w==1 and h==1 then LoadImage(key,key,0,0,x,y)
            else
                -- A few source sheets have padding or a short bottom row.
                local dx,dy=math.floor(x/w+.5),math.floor(y/h+.5)
                for i=0,w*h-1 do
                    local sx,sy=i%w*dx,math.floor(i/w)*dy
                    LoadImage(key..'-'..i,key,sx,sy,math.min(dx,x-sx),math.min(dy,y-sy))
                end
            end
        end
        return key,w*h
    end
    function M.image(name,index,frame)
        local key,n=sheet(name,index)
        if n==1 then return key end
        return key..'-'..((frame or 0)%n)
    end
    function M.portrait(team)
        return game.game==3 and team*2 or team
    end
    function M.field(row)return New(Field,M,row)end
    function M.sound(i,gain)
        local id='se'..i
        local key=prefix..id
        if not CheckRes('snd',key) then LoadSound(key,path..id..'.wav')end
        PlaySound(key,math.min(255,gain)/255,0)
        M.stats.sounds=M.stats.sounds+1
    end
    function M.sounds(frame)
        for i=0,(game.game==3 and 58 or 53) do
            local gain=frame.sound[i]
            if gain>0 and i~=(game.game==3 and 23 or 22) then
                M.sound(i,gain)
            end
        end
    end
    function M.shot(o,b)
        if o.kind~=b.kind or o.color~=b.color then
            o.kind,o.color=b.kind,b.color
            o.sprite=M.image('b',b.kind,math.max(b.color,0))
        end
        o.rotation,o.size=-math.deg(b.rotation),b.scale
        o.alpha,o.blend=math.min(255,math.max(0,b.alpha)),b.blend
        o.hide=b.scale==0 or b.alpha<=0 or b.color<0
        o.media=M
    end
    function M.draw(o)
        local blend=(o.blend==2 or o.blend==3) and 'mul+add' or ''
        SetImageState(o.sprite,blend,Color(o.alpha,255,255,255))
        Render(o.sprite,o.x,o.y,o.rotation,o.size,o.size)
        SetImageState(o.sprite,'',Color(255,255,255,255))
        M.stats.shots=M.stats.shots+1
    end
    function M.mob(o,v)
        local kind=v.kind
        local row=((count[kind] or game.game==3 and kind==10) and 0 or v.row)*4
        local interval=kind==3 and 5 or kind==6 and 15 or 10
        local frame=math.floor(v.age/interval)%(kind==5 and 6 or count[kind] or 4)
        o.sprite=M.image('mob',kind,row+frame)
        o.size=kind==6 and .9 or count[kind] and 1 or 1.15
        o.rotation=kind==5 and -math.deg(v.angle) or 0
    end
    function M.boss(row,second)
        local id=row.stage-1
        if game.game==3 then
            -- Stage 4 uses a distinct pair for each team. Stage 5 and Extra
            -- bring back the bosses of stages 3 and 1 for the mid-battle.
            if row.stage==4 then
                local pair=({{3,8},{9,10},{11,12},{3,8}})[row.character+1]
                local other=row.slot>=3 and row.slot<6
                id=pair[other~=second and 2 or 1]
            elseif row.mid and row.stage==5 then id=2
            elseif row.mid and row.stage==7 then id=0 end
        elseif game.game==1 then
            if row.mid and row.stage>=6 then id=id-1
            elseif row.stage==3 and row.character==1 then id=7 end
        elseif row.mid and row.stage==7 then id=7
        elseif row.mid and row.stage==6 then id=4
        elseif second and row.stage==5 then id=8 end
        sheet('boss',id)
        return id
    end
    return M
end
