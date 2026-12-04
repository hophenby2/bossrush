-- 战记科技：持久进度属于当前存档；一局内使用开局快照，不读取可变菜单存档。
local T={nodes={
    {id='n01',x=1120,y=193,big=false,name='启程',description='初始残机增加1。',effect='life',value=1,icon='life'},
    {id='n02',x=1119,y=334,big=true,name='重力适应',description='高重力的下移量减半。',effect='gravity_half',value=1,icon='bulb'},
    {id='n03',x=1000,y=260,big=false,name='雷条回复1',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n04',x=839,y=193,big=false,name='雷条回复2',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n05',x=488,y=193,big=false,name='生存本能2',description='初始残机增加1。',effect='life',value=1,icon='life'},
    {id='n06',x=512,y=352,big=false,name='火力训练1',description='自机火力增加1%。',effect='power',value=0.01,icon='power'},
    {id='n07',x=715,y=303,big=false,name='雷条回复3',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n08',x=376,y=391,big=false,name='雷条回复4',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n09',x=241,y=431,big=false,name='生存本能3',description='初始残机增加1。',effect='life',value=1,icon='life'},
    {id='n10',x=106,y=470,big=false,name='火力训练2',description='自机火力增加1%。',effect='power',value=0.01,icon='power'},
    {id='n11',x=1120,y=475,big=true,name='轻盈适应',description='反重力的上移量减半。',effect='antigravity_half',value=1,icon='bulb'},
    {id='n12',x=948,y=414,big=false,name='雷条回复5',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n13',x=863,y=526,big=false,name='生存本能4',description='初始残机增加1。',effect='life',value=1,icon='life'},
    {id='n14',x=730,y=684,big=true,name='稳固步伐',description='小心地滑的摩擦增至0.1，加速与速度上限不变。',effect='slide_brake',value=1,icon='bulb'},
    {id='n15',x=512,y=654,big=false,name='雷条回复6',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n16',x=617,y=574,big=true,name='逆风前行',description='减速慢行的0.8倍调整为0.9倍。',effect='slow_relief',value=1,icon='bulb'},
    {id='n17',x=394,y=749,big=false,name='左右反转免疫',description='左右反转无效。',effect='reverse_x_null',value=1,icon='bulb'},
    {id='n18',x=650,y=809,big=false,name='火力训练3',description='自机火力增加1%。',effect='power',value=0.01,icon='power'},
    {id='n19',x=566,y=909,big=false,name='雷条回复7',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n20',x=483,y=1024,big=false,name='雷条回复8',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n21',x=380,y=934,big=false,name='生存本能6',description='初始残机增加1。',effect='life',value=1,icon='life'},
    {id='n22',x=290,y=829,big=true,name='坚韧意志',description='一石二鸟的残机消耗由2减为1。',effect='miss_relief',value=1,icon='bulb'},
    {id='n23',x=207,y=718,big=false,name='雷条回复9',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n24',x=145,y=592,big=false,name='雷条回复10',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n25',x=267,y=536,big=true,name='节流维护',description='漏油扣除雷条的速度减半。',effect='oil_half',value=1,icon='bulb'},
    {id='n26',x=1120,y=620,big=true,name='不灭之刃',description='面对“不死”的Boss仍可造成50%伤害，使魔照常。',effect='immortal_half',value=1,icon='bulb'},
    {id='n27',x=1278,y=584,big=false,name='雷条回复11',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n28',x=1416,y=489,big=false,name='雷条回复12',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n29',x=1563,y=648,big=true,name='从容应战',description='快枪手的1.2倍调整为1.1倍。',effect='bullet_relief',value=1,icon='bulb'},
    {id='n30',x=1658,y=513,big=false,name='火力训练4',description='自机火力增加1%。',effect='power',value=0.01,icon='power'},
    {id='n31',x=1728,y=354,big=false,name='雷条回复13',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n32',x=1745,y=193,big=false,name='雷条回复14',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n33',x=1661,y=738,big=false,name='上下反转免疫',description='上下反转无效。',effect='reverse_y_null',value=1,icon='bulb'},
    {id='n34',x=1791,y=582,big=false,name='火力训练5',description='自机火力增加1%。',effect='power',value=0.01,icon='power'},
    {id='n35',x=1863,y=402,big=true,name='破敌之策',description='装甲强化的1.2倍调整为1.1倍。',effect='hp_relief',value=1,icon='bulb'},
    {id='n36',x=2002,y=430,big=true,name='凝聚火力',description='精神萎靡的0.8倍调整为0.9倍。',effect='power_relief',value=1,icon='bulb'},
    {id='n37',x=2133,y=469,big=true,name='结界穿行',description='延迟结界中自机及普通子弹的速度由0.5倍提高为0.8倍。',effect='barrier_relief',value=1,icon='bulb'},
    {id='n38',x=2031,y=707,big=false,name='火力训练6',description='自机火力增加1%。',effect='power',value=0.01,icon='power'},
    {id='n39',x=1864,y=939,big=false,name='雷条回复15',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n40',x=1785,y=1081,big=true,name='雷条回复16',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n41',x=1120,y=822,big=true,name='暗中视物',description='视野不良降低一级；lv1不再遮挡视野。',effect='visibility_relief',value=1,icon='bulb'},
    {id='n42',x=1120,y=963,big=false,name='火力训练7',description='自机火力增加1%。',effect='power',value=0.01,icon='power'},
    {id='n43',x=945,y=940,big=false,name='雷条回复17',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n44',x=1120,y=1106,big=true,name='雷条回复18',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n45',x=882,y=1065,big=true,name='破封之雷',description='Bomb封印下仍可使用手动和自动雷，消耗2雷；仅剩1雷时也可耗尽触发。',effect='bomb_unseal',value=1,icon='bulb'},
    {id='n46',x=773,y=1040,big=false,name='火力训练8',description='自机火力增加1%。',effect='power',value=0.01,icon='power'},
    {id='n47',x=1355,y=1080,big=false,name='雷条回复19',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n48',x=1316,y=938,big=false,name='雷条回复20',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n49',x=1518,y=867,big=false,name='完全反转免疫',description='完全反转无效。',effect='reverse_xy_null',value=1,icon='bulb'},
    {id='n50',x=1464,y=1039,big=true,name='火力训练9',description='自机火力增加1%。',effect='power',value=0.01,icon='power'},
    {id='n51',x=1515,y=1170,big=false,name='雷条回复21',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n52',x=1396,y=1198,big=true,name='雷条回复22',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n53',x=1260,y=1250,big=false,name='生存本能10',description='初始残机增加1。',effect='life',value=1,icon='life'},
    {id='n54',x=994,y=1238,big=true,name='火力训练10',description='自机火力增加1%。',effect='power',value=0.01,icon='power'},
    {id='n55',x=730,y=1198,big=true,name='雷条回复23',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n56',x=1225,y=289,big=false,name='雷条回复24',description='雷条回复速率增加1%。',effect='recovery',value=0.01,icon='bomb'},
    {id='n57',x=1258,y=193,big=false,name='生存本能11',description='初始残机增加1。',effect='life',value=1,icon='life'},
    {id='n58',x=1399,y=193,big=false,name='火力训练11',description='自机火力增加1%。',effect='power',value=0.01,icon='power'},
},edges={
    {'n01','n02'},
    {'n02','n03'},
    {'n03','n04'},
    {'n04','n05'},
    {'n05','n06'},
    {'n06','n07'},
    {'n07','n03'},
    {'n06','n08'},
    {'n08','n09'},
    {'n09','n10'},
    {'n02','n11'},
    {'n11','n12'},
    {'n12','n13'},
    {'n13','n14'},
    {'n14','n15'},
    {'n15','n16'},
    {'n22','n17'},
    {'n14','n18'},
    {'n18','n19'},
    {'n19','n20'},
    {'n20','n21'},
    {'n21','n22'},
    {'n22','n23'},
    {'n23','n24'},
    {'n24','n25'},
    {'n11','n26'},
    {'n26','n41'},
    {'n42','n44'},
    {'n26','n27'},
    {'n27','n28'},
    {'n28','n29'},
    {'n41','n14'},
    {'n41','n29'},
    {'n29','n30'},
    {'n30','n31'},
    {'n31','n32'},
    {'n29','n33'},
    {'n33','n34'},
    {'n34','n35'},
    {'n35','n36'},
    {'n36','n37'},
    {'n37','n38'},
    {'n38','n39'},
    {'n39','n40'},
    {'n41','n42'},
    {'n42','n43'},
    {'n44','n45'},
    {'n45','n46'},
    {'n44','n47'},
    {'n47','n48'},
    {'n48','n49'},
    {'n47','n50'},
    {'n50','n51'},
    {'n51','n52'},
    {'n47','n52'},
    {'n52','n53'},
    {'n53','n54'},
    {'n54','n55'},
    {'n02','n56'},
    {'n56','n57'},
    {'n57','n58'},
}}
T.byId={};T.neighbors={}
for _,n in ipairs(T.nodes)do n.cost=n.big and 2 or 1;T.byId[n.id]=n;T.neighbors[n.id]={}end
for _,e in ipairs(T.edges)do
    table.insert(T.neighbors[e[1]],e[2]);table.insert(T.neighbors[e[2]],e[1])
end
function T.data()
    scoredata.war_chronicle_tech=scoredata.war_chronicle_tech or {clears=0,spent=0,serial=0,nodes={},runs={}}
    return scoredata.war_chronicle_tech
end
function T.points(d) d=d or T.data();return math.floor(d.clears/5)-d.spent end
function T.editable()
    return not (WarChronicleSave and WarChronicleSave.available())
end
function T.status(id,d)
    d=d or T.data()
    if d.nodes[id]then return 'unlocked'end
    if not T.editable()then return 'locked'end
    if id=='n01'then return 'available'end
    for _,other in ipairs(T.neighbors[id])do if d.nodes[other]then return 'available'end end
    return 'locked'
end
function T.purchase(id)
    if not T.editable()then return false,'有续玩存档时不能点亮科技节点'end
    local d,n=T.data(),assert(T.byId[id])
    if T.status(id,d)~='available'then return false,'请先点亮相邻节点'end
    if T.points(d)<n.cost then return false,'科技点不足'end
    d.nodes[id]=true;d.spent=d.spent+n.cost;SaveScoreData()
    return true,'已点亮：'..n.name
end
function T.snapshot()
    local d=T.data();d.serial=d.serial+1
    local result={id=d.serial,effects={}}
    for _,n in ipairs(T.nodes)do if d.nodes[n.id]then
        result.effects[n.effect]=(result.effects[n.effect]or 0)+n.value
    end end
    SaveScoreData();return result
end
function T.copy(snapshot)
    if not snapshot then return end
    local out={id=snapshot.id,effects={}}
    for key,value in pairs(snapshot.effects)do out.effects[key]=value end
    return out
end
function T.effects(run)
    -- 仅关闭本局科技效果；科技快照的流水仍用于正常累计过关收益。
    if run and run.filters and run.filters.rules and run.filters.rules.disable_tech then return {} end
    return run and run.mode=='affixed'and run.tech and run.tech.effects or {}
end
function T.cleared(run,index)
    -- 过卡只更新局内进度，返回标题或闪退后有可恢复存档时不提前兑现收益。
    if run.mode=='affixed' then run.completed=math.max(run.completed or 0,index) end
    return 0
end
local endings={death=true,clear=true,fin=true,abandon=true,unrecoverable=true}
function T.settle(run)
    if not run.finished or not endings[run.exit_reason] or run.already_settled then return 0 end
    if run.mode~='affixed'or not run.tech then return 0 end
    -- 录像无进度收益；续玩重建只重放内存变化，磁盘写入由SaveScoreData统一阻止。
    if ext.replay.IsReplay()and not(SaveResume and SaveResume.recovering)then return 0 end
    local d=T.data();local id=tostring(run.tech.id)
    local index=run.completed or 0
    local previous=math.max(d.runs[id]or 0,run.tech_baseline or 0)
    if index<=previous then return 0 end
    local before=T.points(d);d.clears=d.clears+index-previous;d.runs[id]=index
    local earned=T.points(d)-before
    -- 结算显示实际到账，不能把存量余额或本局已花点数当作本局收益。
    run.tech_earned=(run.tech_earned or 0)+earned
    -- 由结算界面与续玩点失效标记一起提交，避免闪退把发点和结束状态拆成两次落盘。
    return earned
end
WarChronicleTech=T
return T
