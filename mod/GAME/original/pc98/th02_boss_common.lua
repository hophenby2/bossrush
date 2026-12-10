-- TH02所有Boss/道中Boss共用的原BSS；字段按源程序复用，不在换Boss时整表清零。
local S={}
function S.new()
    local s={pos={[0]={x=0,y=0},[1]={x=0,y=0}},phase_frame=0,damage=0,killed=0,patnum=0,
        b6e=0,b6f=0,group=0,b71=0,b72=0,angle_1e510=32,pillar_frames_new=0,
        shot_target_left=0,shot_target_top=0,lightning_frame=0,spark_accel_x=0,b6b=0,sigma_frame=0,word_20686=0,stones={}}
    for i=0,4 do s.stones[i]={flag=0,damage=0,unknown=0,patnum=0,left=0,top=0,mid_pos={[0]={x=0,y=0},[1]={x=0,y=0}}}end;return s
end
function S.reset(s)
    for i=0,4 do local e=s.stones[i];e.damage,e.flag,e.unknown=0,0,0 end
    s.phase_frame,s.killed,s.damage,s.b6b,s.sigma_frame,s.word_20686=0,0,0,0,0,0
end
return S
