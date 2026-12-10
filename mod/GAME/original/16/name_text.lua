-- Win32动态名字纹理的项目字体替代，原始位置/大小仍由text.anm驱动。
local data=dofile('mod/GAME/original/16/names.lua')
local N={}
function N.format(v,name)
    local row=assert(data.names[name],'TH16原始符卡名未导出：'..tostring(name))
    v.text_texture={key='original16:spelltext:'..row.id,path=row.path,width=row.width,height=row.height}
    v.source_text=name;v.uv_quad={{0,0},{1,0},{0,1},{1,1}}
end
return N
