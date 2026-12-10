-- 原Win32动态纹理的可移植替代；布局来自原作，字形采用项目既有Noto日文字体。
local names=dofile('mod/GAME/original/12/names.lua').names
local T={}
function T.format(vm,name)
    local row=assert(names[name],'TH12原始符卡名未导出：'..tostring(name))
    local key='original12_spelltext_'..row.id
    vm.native_text_sprite={0,0,0,row.width,row.height,img=key,tex=key,path=row.path,texture_size={row.width,row.height}}
    vm.source_text=name
end
return T
