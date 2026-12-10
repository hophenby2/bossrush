-- TH05 stage/setup.cpp与dialog/boss_transition_body.inl；原回调身份只作Lua分派键。
local X=dofile('mod/GAME/original/pc98/th05_explosions.lua');local U={}
local function near(at)return at-0xae10 end
local function far(at)return 0x25270000+at-0x15270 end
U.null_near,U.null_far=0x192e,0x1ae11930
U.names={[0]='sara','louise','alice','mai_yuki','yumeko','shinki','exalice'}
U.bosses={
    sara={update=far(0x1d66f),foreground=near(0x140c4),background=near(0x10a17),fill=near(0xbef4)},
    louise={update=far(0x1dd40),foreground=near(0x14163),background=near(0x10a7f),fill=near(0x14aaa)},
    alice={update=far(0x1e996),foreground=near(0x14354),background=near(0x10b0b),fill=near(0xc41e)},
    mai_yuki={update=far(0x17fdb),foreground=near(0x1081d),background=near(0x10b97),fill=near(0xbf24)},
    yumeko={update=far(0x1f782),foreground=near(0x14422),background=near(0x10c29),fill=near(0xc42c)},
    shinki={update=far(0x1b6db),foreground=near(0x13066),background=near(0x11411),fill=near(0xc68a)},
    exalice={update=far(0x1a24a),foreground=near(0x11cad),background=near(0x11666),fill=near(0xc68a)},
}
U.midbosses={
    [0]={update=far(0x15b9b),render=near(0xdae1),frame=2500,hp=1000,sprite=200,y=1536},
    {update=far(0x15deb),render=near(0xdba1),frame=2750,hp=1400,sprite=202,y=-512},
    {update=far(0x1bd02),render=near(0x13106),frame=5750,hp=1400,sprite=208,y=-512},
    {update=far(0x1620f),render=near(0xdc28),frame=3900,hp=1100,sprite=208,y=-512},
    {update=far(0x168f2),render=near(0xdd8f),frame=4800,hp=1550,sprite=212,y=-512},
    {update=U.null_far,render=U.null_near,frame=30000},
    {update=far(0x165b6),render=near(0xdd2a),frame=5800,hp=3000,sprite=220,y=-256},
}
function U.reset_boss(b,c,explosions)
    c.boss_update,c.boss_fg_render,c.boss_custombullets_render=U.null_far,U.null_near,U.null_near
    b.phase,b.mode,b.phase_state,b.phase_frame,b.vx,b.vy,b.damage=0,0,0,0,0,0,0;X.reset(explosions);c.boss_phase_timed_out=1
end
function U.stage(id,mid,b,b2,c,explosions,out)
    assert(U.names[id],'TH05关卡号越界');local info=U.midbosses[id];mid.update_func,mid.render_func,mid.frames_until=info.update,info.render,info.frame
    if info.hp then mid.x,mid.px,mid.y,mid.py,mid.hp,mid.sprite=3072,3072,info.y,info.y,info.hp,info.sprite;if id==6 then mid.angle=64 else mid.vx,mid.vy=0,id==0 and 0 or 8 end end
    U.reset_boss(b,c,explosions);b.x,b.px,b.y,b.py=3072,3072,1024,1024
    if id==3 or id==4 then b.x,b.px=1536,1536;b2.x,b2.px,b2.y,b2.py=id==3 and 4608 or 3072,id==3 and 4608 or 3072,1024,1024 end
    local name=U.names[id];local boss=U.bosses[name];c.boss_bg_render_func,c.boss_update_func,c.boss_fg_render_func,c.boss_backdrop_colorfill=boss.background,boss.update,boss.foreground,boss.fill;b.sprite=180;c.boss_hitbox_rx,c.boss_hitbox_ry=384,384
    if id==0 then c.boss_sprite_left,c.boss_sprite_right,c.boss_sprite_stay=186,184,180 elseif id==2 then c.boss_sprite_left,c.boss_sprite_right,c.boss_sprite_stay=188,186,180 elseif id==3 then b2.sprite=180 end
    c.stage_render,c.stage_invalidate=id==1 and near(0x118ec)or U.null_near,id==1 and near(0x116cd)or U.null_near
    if id~=5 then out('load_bfnt',string.format('st%02d.bmt',id))end
    if id~=6 then out('load_cdg',{slot=16,name=string.format('st%02dbk.cdg',id)});if id==5 then out('load_cdg',{slot=17,name='st05bk2.cdg'})end end
    c.bb_boss_seg=assert(out('load_bb',string.format('st%02d.bb',id==6 and 3 or id)))
    if id==4 then c.boss_state[0],c.boss_state[1]=({20,10,6,6})[c.rank+1],({48,32,24,24})[c.rank+1]end
end
function U.std_update(c,out)
    if c.std_update==c.std_update_done then return false end
    if c.scroll_speed==0 and c.page_back==1 then
        out('dialog_animate',0);c.std_update=c.std_update_done;c.bg_render_not_bombing,c.boss_update,c.boss_fg_render,c.overlay1=c.boss_bg_render_func,c.boss_update_func,c.boss_fg_render_func,c.overlay_boss_bgm_func;return true
    end;c.total_std_frames=(c.total_std_frames+1)%65536;return false
end
return U
