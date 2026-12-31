-- Exercise all imported pages, including selectable endings. Rendering is
-- recorded as text calls here. The client tests cover actual font rendering.
local panel,field,draws
LAYER,GROUP={TOP=1},{GHOST=1}
stage={current_stage={}}
object,task,ui={},{},{}
function Class(_,methods) return methods end
function New(class,...)
    local o={render=class.render}
    class.init(o,...)
    panel=o
    return o
end
function object.RawDel(o) o.removed=true end
function IsValid(o) return o and not o.removed end
function Color(...)return {...}end
function SetImageState()end
function RenderRect()end
function Render()end
function ui:RenderText(_,value)
    draws[#draws+1]=value
end
function KeyIsDown()return false end
local switch
function KeyIsPressed(name)return name==(switch or 'shoot')end

for game=1,3 do
    local media={stats={}}
    function media.portrait(id)return game==3 and id*2 or id end
    function media.boss(row)return row.stage end
    function media.image(name,id)return name..id end
    function media.field()field={};return field end
    local story=dofile('mod/GAME/ports/lenen/story.lua')({game=game},media)
    local pages,scenes=0,0
    for pilot=0,math.min(game+1,3) do
        local scripts=dofile(('Resources/LenEn/Le%02d/story-%d.lua'):format(game,pilot))
        for _,chapter in ipairs(game==3 and {1,2,3,4,5,6,7,8,99} or {1,2,3,4,5,6,7,99})do
            local ending=chapter==99
            local row={character=pilot,stage=ending and 6 or chapter}
            local last=ending and game or chapter==7 and 2 or 1
            if game==3 then last=({[5]=2,[6]=0,[7]=2,[99]=2})[chapter] or 1 end
            for part=0,last do
                local entries=assert(scripts[chapter][part])
                assert(#entries>0)
                local index=1
                player={dialog=false}
                -- Enter each ending through the in-game left/right selector.
                local direction=ending and part>0 and (part==1 and 'right' or 'left') or nil
                function task.Wait()
                    assert(player.dialog and player.lenenStory and IsValid(panel) and IsValid(field))
                    draws={}
                    panel:render()
                    switch,direction=direction,nil
                    if switch then return end
                    local entry=assert(entries[index])
                    assert(draws[1]==entry[1] and draws[2]==('%d / %d'):format(index,#entries))
                    local to=#draws-(ending and 2 or 1)
                    assert(table.concat(draws,'',3,to)==table.concat(entry,'',2),'incomplete text')
                    index=index+1
                end
                story(row,ending and 0 or part,ending)
                assert(index==#entries+1 and not player.dialog and not player.lenenStory)
                assert(not IsValid(panel) and not IsValid(field))
                pages,scenes=pages+#entries,scenes+1
            end
        end
    end
    assert(scenes==({51,72,80})[game] and media.stats.dialogues==scenes)
    assert(pages==({593,1090,1727})[game])
    print(game,scenes,pages)
end
