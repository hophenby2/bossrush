-- 作品编号延续单 Boss 练习的编号段。五面原有三管的编号保持不变。
local C={version=1,byKey={},levels={}}
local function edition(level,ver,title,mode,ids)
    local rows={}
    local group='Cave'..level
    C.levels[level]={level=level,code=ver,group=group,title=title,mode=mode,
        stageName=ver..'@'..group,rows=rows}
    local function add(n,id,name)
        local key=ver..'_'..id
        local f={key=key,level=level,id=id,ver=ver,stage=n-1,name=name,title=name..' · '..mode}
        rows[#rows+1],C.byKey[key]=f,f
    end
    for n=1,5 do
        local prefix='第'..({'一','二','三','四','五'})[n]..'面'
        if ids[n] then add(n,ids[n],prefix..'道中') end
        add(n,ids[n+5],prefix..'关底')
    end
    add(5,ids[11],'最终隐藏 Boss')
end
edition(102,'v15','虫姬双人 1.5','Arcade / Ultra',{128,136,140,144,152,160,176,192,208,216,243})
C.levels[102].stageName='futari15@Futari15'
edition(103,'black','虫姬双人 Black Label','God',{128,136,140,144,152,160,176,192,208,216,248})
edition(104,'steam','虫姬 Steam','Ultra',{false,136,144,152,128,176,192,208,224,240,248})
return C
