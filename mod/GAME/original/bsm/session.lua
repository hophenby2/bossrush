local music=dofile('mod/GAME/original/bsm/music.lua')
return dofile('mod/GAME/original/ph3_session.lua')({
 name='bsm',title='魔宝城',level=49,game=101,base='Resources/BSM/',
 catalog=dofile('mod/GAME/original/bsm/catalog.lua'),
 track=function(case,id)
 local name=(case.role=='road'or case.source:find('a_',1,true))and'r'or'b'
 local track=case.source:match('06b_spell07')and'b6b.ogg'or name..case.stage..'.ogg'
 if id and id>=2 and id<=14 then
  track=id==14 and'b6b.ogg'or(id%2==0 and'r'or'b')..math.floor(id/2)..'.ogg'
 end
 return track,assert(music[track])
 end
})
