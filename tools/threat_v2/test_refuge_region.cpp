#define REFUGE_LIBRARY
#include "refuge_kernel.cpp"
#include <cassert>
using namespace refuge;
Row circle(int id,double x,double y,double r){
 Row row{};row.v[1]=id;row.v[3]=0;row.v[4]=x;row.v[5]=y;row.v[6]=row.v[7]=r;row.v[11]=1;return row;
}
int main(){
 {auto makeRoom=[](int rearWidth,bool rotate){RoomRows free{};
   for(int y=0;y<roomSide;++y)for(int x=0;x<roomSide;++x){
    int dx=(rotate?y:x)-roomCenter,dy=(rotate?x:y)-roomCenter;
    if(std::abs(dx)<=1||(dy>=6&&std::abs(dx)<=rearWidth))free[y]|=uint64_t(1)<<x;
   }return free;
  };
  // 3像素窄口后即使连接大空地，口内也只能支配眼前的窄域。
  assert(directRoomArea(makeRoom(4,false))==60);
  assert(directRoomArea(makeRoom(20,false))==60);
  assert(directRoomArea(makeRoom(20,true))==60);
  RoomRows oneSide{};for(int y=0;y<roomSide;++y)oneSide[y]=(uint64_t(1)<<21)-1;
  assert(directRoomArea(oneSide)==400); // 单侧弹墙旁依旧可原地等，不要求退离墙。
  auto full=oneSide;for(auto&row:full)row=(uint64_t(1)<<roomSide)-1;
  assert(directRoomArea(full)==400);
  // 路径对齐掩码与候选区域采用同一种面积，不能在其中一条计算路径漏掉窄口限制。
  Capture c(33);for(int t=0;t<=120;++t)c.starts.push_back(0);c.starts.push_back(0);
  SafetyRegions atlas(c,{0,0});ControlRooms rooms(atlas);ControlRooms::Mask blocked{};
  auto free=makeRoom(20,false);
  for(int y=0;y<roomSide;++y)for(int x=0;x<roomSide;++x)if(!(free[y]&(uint64_t(1)<<x))){
   int at=y*roomSide+x;blocked[at/64]|=uint64_t(1)<<(at%64);
  }
  assert(rooms.area(blocked)==60);
  assert(usableRoomArea(roomSide,roomSide,roomCenter*roomSide+roomCenter,[&](int i){return bool(free[i/roomSide]&(uint64_t(1)<<(i%roomSide)));})==60);
 }
 {auto spread=directionPerceptionSpread({0,-2});
  assert(std::abs(spread.x-2*std::tan(pi/180))<1e-12&&spread.y==0);
  Moving m{circle(1,0,100,1),0,-2,0,spread.x,spread.y};m.row.v[3]=2;m.row.v[17]=4;
  auto near=extrapolateObserved(m,15),far=extrapolateObserved(m,120);
  assert(near.v[4]==0&&near.v[5]==70&&far.v[4]==0&&far.v[5]==-140);
  assert(far.v[18]==8*near.v[18]); // 角误差向远端展开，不能变成固定宽度平行四边形。
  Capture c(33);c.margin=1;c.preferenceFromPrediction=true;
  for(int t=0;t<=120;++t){c.starts.push_back(c.rows.size());c.rows.push_back(extrapolateObserved(m,t));}
  c.starts.push_back(c.rows.size());SafetyRegions atlas(c,{0,-176});
  assert(!atlas.blocked(atlas.index({3,100}),0,1));
  assert(atlas.blocked(atlas.index({3,70}),15,16));
  assert(!atlas.blocked(atlas.index({4,70}),15,16));
  assert(atlas.blocked(atlas.index({6,-140}),120,121));
  assert(!atlas.blocked(atlas.index({7,-140}),120,121));
  Frame actual;actual.add(far,33);assert(actual.guardedHit({6,-140},1)<0);
  auto stopped=directionPerceptionSpread({0,0});assert(stopped.x==0&&stopped.y==0);
 } // 模糊方向只改变预测安全区，真实判定与a=0中心速度不变。
 {auto spread=directionPerceptionSpread({1,-1});
  Moving m{circle(1,0,0,.5),1,-1,0,spread.x,spread.y};m.row.v[3]=2;m.row.v[17]=4;
  Capture c(33);c.preferenceFromPrediction=true;
  for(int t=0;t<=120;++t){c.starts.push_back(c.rows.size());c.rows.push_back(extrapolateObserved(m,t));}
  c.starts.push_back(c.rows.size());SafetyRegions atlas(c,{0,0});
  assert(!atlas.blocked(atlas.index({17,-13}),15,16));
  assert(atlas.blocked(atlas.index({121,-119}),120,121));
  assert(!atlas.blocked(atlas.index({122,-122}),120,121));
 } // 斜向预测保留角误差的相关方向，不能将梯形再包成横竖扩大的矩形。
 assert(Driver::areaPenalty(4)>50*Driver::areaPenalty(100));
 assert(Driver::areaPenalty(25)>Driver::areaPenalty(100));
 assert(Driver::areaPenalty(100)>Driver::areaPenalty(225));
 assert(Driver::areaPenalty(400)==0&&Driver::areaPenalty(1600)==0);
 assert(std::isfinite(Driver::areaPenalty(0)));
 {Driver::RegionCost narrow,open;
  narrow.exposure=Driver::areaPenalty(20);open.outputWork=12;
  assert(open.total()<narrow.total()); // 无输出不是绝对末位，区域面积可以反过来主导综合代价。
  auto farther=open;farther.distance=40;assert(farther.total()>open.total());
  auto lessLostOutput=open;lessLostOutput.outputWork/=8;assert(lessLostOutput.total()<open.total());
  Driver::RegionCost waiting;assert(waiting.total()==0); // 宽区域内等待不凭空增加操作或历史来弹负担。
  auto extra=open;extra.operations=1;assert(extra.total()>open.total());
  extra=open;extra.timingWork=1;assert(extra.total()>open.total());
 }
 {Capture c(33);c.margin=1;playerMotion=PlayerMotion(33);Point p{70,-176};
  for(int t=0;t<=120;++t)c.starts.push_back(0);c.starts.push_back(0);
  SafetyRegions atlas(c,p);Driver d;
  d.fireRays[1]={{0,0},{0,10},1,1,1,0,1};
  d.fireTargets.push_back({12,12,{{{0,64},121}}});
  assert(d.fireCoverage(p)==0&&d.fireCoverage({50,-176})==0);
  auto hold=d.measureRegionPlan(c,atlas,p,{p});auto plan=d.chooseRegion(c,p,0,nullptr,&atlas);
  assert(!plan.path.empty()&&std::abs(plan.path.back().x)<=13&&plan.cost<hold.cost);
  assert(std::abs(plan.cost-d.measureRegionPlan(c,atlas,p,plan.path).cost)<1e-6);
 } // 输出为0的平台区仍保留走回可输出区域的完整路径；不只比较眼前几步。
 {Capture c(33);c.margin=1;playerMotion=PlayerMotion(33);Point p{0,0};
  for(int t=0;t<=120;++t){c.starts.push_back(c.rows.size());c.rows.push_back(circle(1,-8+t,0,2));}
  c.starts.push_back(c.rows.size());SafetyRegions atlas(c,p);Driver d;std::vector<Point> path;
  for(int t=1;t<=30;++t)path.push_back({2.*t,0});
  assert(c.inputPath(p,path,0));
  assert(atlas.room15(path.front(),1,true)==0); // 弹将经过旧坐标；自机早已沿宽区域离开。
  assert(d.regionExposure(atlas,path)<.01);
 } // 附近来弹只造成极小的操作空间费用，不把将来经过旧坐标误算成路径受阻。
 {Capture c(33);c.margin=1;playerMotion=PlayerMotion(33);Point p{0,-176};
  for(int t=0;t<=120;++t){c.starts.push_back(c.rows.size());Row r=circle(1,4,0,1);r.v[3]=2;r.v[7]=1000;c.rows.push_back(r);}
  c.starts.push_back(c.rows.size());SafetyRegions atlas(c,p);ControlRooms rooms(atlas);auto mask=rooms.mask(0,p);
  assert(rooms.area(mask)==400);
  std::vector<Point> along;for(int t=1;t<=15;++t)along.push_back({p.x,p.y+2*t});
  Driver d;assert(d.regionExposure(atlas,along,p)==0);
  auto hold=d.chooseRegion(c,p,0,nullptr,&atlas);
  assert(!hold.path.empty()&&hold.path.back().x==p.x&&hold.path.back().y==p.y);
 } // 安全区可向空侧展开；移动与等待使用相同二维区域面积，不强求居中。
 {Capture c(33);c.margin=1;playerMotion=PlayerMotion(33);Point p{0,-176};
  for(int t=0;t<=120;++t)c.starts.push_back(0);c.starts.push_back(0);
  SafetyRegions atlas(c,p);Driver d;std::vector<Point> slow,fast;Point a=p,b=p;
  for(int t=0;t<9;++t){a=playerMotion.step(a,1,0,true);slow.push_back(a);}
  for(int t=0;t<4;++t){b=playerMotion.step(b,1,0,false);fast.push_back(b);}
  assert(a.x==b.x&&a.y==b.y); // 同一18像素位移，实际方向键均合法。
  assert(d.measureRegionPlan(c,atlas,p,slow).cost<d.measureRegionPlan(c,atlas,p,fast).cost);
 } // 松开低速键、再按回低速键也属于实际操作，不能因高速少持键几帧就免费切换。
 {Capture c(33);c.margin=1;playerMotion=PlayerMotion(33);
  for(int t=0;t<=120;++t)c.starts.push_back(0);c.starts.push_back(0);
  for(Point p:std::vector<Point>{{184,-208},{-184,-208},{184,192},{-184,192}}){
   SafetyRegions atlas(c,p);Driver d;std::vector<Point> path;
   for(int t=1;t<=10;++t)path.push_back({p.x+(p.x>0?-2:2)*t,p.y});
   assert(c.inputPath(p,path,0));assert(d.regionExposure(atlas,path,p)==0);
  }
 } // 空板从边缘向内移动没有面积负担；历史边界不能随路径变成虚构的墙。
 for(double halfWidth:{2.,5.}){
  Capture c(33);c.margin=1;playerMotion=PlayerMotion(33);
  for(int t=0;t<=120;++t){c.starts.push_back(c.rows.size());
   for(int side:{-1,1}){Row wall{};wall.v[1]=side+2;wall.v[3]=2;
    wall.v[4]=side*(halfWidth+1);wall.v[6]=1;wall.v[7]=1000;wall.v[11]=1;c.rows.push_back(wall);}
  }c.starts.push_back(c.rows.size());SafetyRegions atlas(c,{0,0});auto map=atlas.map(0,60);
  int center=atlas.index({0,0}),id=map.labels[center];assert(id>=0);
  assert(map.labels[atlas.index({20,0})]!=id);
  assert(atlas.correctionArea(map,id,{0,0})<400);
  assert(atlas.correctionArea(map,id,{0,0})==atlas.correctionArea(map,id,{0,100}));
 } // 区域面积不依赖指定中心点；同一长通道不同高度的修正面积一致。
 {Capture c(33);c.margin=1;for(int t=0;t<=120;++t)c.starts.push_back(0);c.starts.push_back(0);
  playerMotion=PlayerMotion(33);SafetyRegions atlas(c,{0,0});auto map=atlas.map(0,120);
  assert(map.regions.size()==1);assert(map.regions[0].size==atlas.w*atlas.h);
  assert(atlas.correctionArea(map,0,{0,0})==400&&atlas.correctionArea(map,0,{184,-208})==400);
 } // 板边不因越界输入钳位而丢失半片修正区域。
 {Capture c(33);c.margin=1;playerMotion=PlayerMotion(33);
  for(int t=0;t<=120;++t){c.starts.push_back(c.rows.size());Row wall=circle(1,0,0,2);wall.v[3]=2;wall.v[7]=1000;c.rows.push_back(wall);}
  c.starts.push_back(c.rows.size());SafetyRegions atlas(c,{-4,0});auto map=atlas.map(0,60);int id=map.labels[atlas.index({-4,0})];
  assert(atlas.correctionArea(map,id,{-4,0})==400);
  assert(atlas.correctionArea(map,id,{-20,0})==400);
 } // 单侧弹墙旁整片区域仍可用；不强迫自机居中而制造一次移动。
 {Capture c(33);c.margin=1;c.preferenceFromPrediction=true;
  for(int t=0;t<=120;++t){c.starts.push_back(c.rows.size());Row r=circle(1,0,0,2);r.v[3]=2;r.v[6]=-1;r.v[17]=4;r.v[18]=10;c.rows.push_back(r);}
  c.starts.push_back(c.rows.size());SafetyRegions atlas(c,{0,0});auto map=atlas.map(0,120);
  assert(map.regions.size()==1&&map.regions[0].size==atlas.w*atlas.h);
 } // 无效负半宽不能因方向模糊而变成真实障碍。
 {Capture c(33);c.margin=1;playerMotion=PlayerMotion(33);
  for(int t=0;t<=120;++t){c.starts.push_back(c.rows.size());
   for(int side:{-1,1}){Row r=circle(side+2,side*4,0,1);r.v[3]=2;r.v[7]=1000;c.rows.push_back(r);}}
  c.starts.push_back(c.rows.size());SafetyRegions atlas(c,{0,0});Driver d;
  std::vector<Point> narrow(9,{0,0}),open(9,{20,0});
  assert(c.life({0,0},0,60)==60); // 窄处虽无实际接触，仍不能免费等9帧。
  assert(d.regionExposure(atlas,narrow)>1);
  assert(d.regionExposure(atlas,narrow)>2.9*d.regionExposure(atlas,std::vector<Point>(3,{0,0})));
  assert(d.regionExposure(atlas,open)==0);
  for(int t=1;t<10;++t)assert(atlas.room15({0,0},t,false)>=atlas.room15({0,0},t,true));
 } // 中途等待的区域面积进入综合代价；搜索用的面积上界不能比真实连通面积更小。
 {Capture c(33);c.margin=1;playerMotion=PlayerMotion(33);Point p{2,-176};
  for(int t=0;t<=120;++t){c.starts.push_back(c.rows.size());
   for(auto spec:std::vector<std::pair<double,double>>{{-100,100},{12,8},{136,84}}){
    Row r=circle(int(c.rows.size()+1),spec.first,-100-2.*t,2);r.v[3]=2;r.v[6]=spec.second;c.rows.push_back(r);}}
  c.starts.push_back(c.rows.size());SafetyRegions atlas(c,p);Driver d;
  assert(c.life(p,0,60)==60); // 自机能靠精确站在2像素缝里不碰撞。
  assert(d.regionExposure(atlas,std::vector<Point>(15,p))==0);
  assert(d.regionExposure(atlas,std::vector<Point>(120,p))>1);
  auto plan=d.measureRegionPlan(c,atlas,p,{p});
  assert(plan.cost>3&&plan.end==121);
 } // 等待计划与移动计划覆盖同样120帧，不能漏算到达后弹墙经过窄缝的代价。
 {Capture c(33);c.margin=1;playerMotion=PlayerMotion(33);Point p{0,-176};
  for(int t=0;t<=120;++t){c.starts.push_back(c.rows.size());
   for(int i=0;i<20;++i)c.rows.push_back(circle(i+1,5,-60+16*i-2.*t,2));}
  c.starts.push_back(c.rows.size());SafetyRegions atlas(c,p);Driver d;
  assert(d.regionExposure(atlas,std::vector<Point>(120,p))==0);
 } // 单侧平行弹列旁的整片空地持续可用，不要求围绕自机对称展开。
 for(bool synchronous:{false,true}){Driver d;d.level=33;d.setupComplete=true;d.synchronousObservations=synchronous;
  for(int t=0;t<3;++t){auto r=circle(1,100+t,100+.01*t*t,2);r.v[14]=1;r.v[16]=1;
   d.observe(&r,1);double out[2];d.step(0,-176,out);}
  assert(d.velocityObservations.empty()!=synchronous);
 } // 只有同步观测后端采集方向变化；多判定时刻的混合流沿用原来的中心预测。
 {std::deque<std::pair<int,Point>> past{{0,{0,-4}},{1,{0,-2}}};
  auto spread=observedLateralSpread({0,-1},past);
  assert(spread.x==0&&spread.y==0);
  past.push_back({2,{1,-2}});spread=observedLateralSpread({0,-1},past);
  assert(std::abs(spread.x)==1&&spread.y==0);
  Moving m{circle(1,0,10,2),0,-1,0,spread.x,spread.y};auto r=extrapolateObserved(m,10);
  assert(r.v[4]==0&&r.v[5]==0);
 } // 同向加减速不能形成横向误差；实际去向变化只影响空间偏好，预测中心仍是a=0。
 {PlayerMotion motion(33);motion.rate=.99;
  auto q=motion.step({0,0},1,1);assert(q.x==1.39&&q.y==1.39);
 } // 原版先截断基础百分之一速度，再乘当帧倍率，不能反过来舍入。
 {Row r=circle(1,20,0,2);r.v[3]=2;r.v[17]=4;r.v[18]=-10;
  Frame actual,predicted;predicted.preferenceFromPrediction=true;
  actual.add(r,33);predicted.add(r,33);
  assert(actual.hit({12,0})<0&&predicted.hit({12,0})<0);
  auto a=actual.freeSpan({0,0},{1,0},1),b=predicted.freeSpan({0,0},{1,0},1);
  assert(a[1]==17&&b[1]==7);assert(a[0]==b[0]);
  auto right=predicted.freeSpan({30,0},{1,0},1);
  assert(right[0]==0); // 此处只检查模糊支持；真实碰撞仍使用中心模型。
 }
 {Row r=circle(1,10,0,2);r.v[3]=2;r.v[7]=100;r.v[17]=4;r.v[19]=80;
  Frame f;f.preferenceFromPrediction=true;f.add(r,33);
  assert(f.freeSpan({0,0},{1,0},1)[1]==7);
 } // 沿弹墙切向的速度不确定性不能压缩其法向通道。
 {Frame f;for(int role:{4,5}){Row r=circle(role,0,0,100);r.v[12]=role;f.add(r,33);}
  assert(f.shapes.empty()&&f.hit({0,0})<0);
  assert(f.freeSpan({0,0},{1,0},1)[0]==24);
 } // 自机弹与敌机受弹框只服务输出，不成为威胁自机的几何。
 {Driver d;assert(d.fireCoverage({0,-176})==-1);
  d.fireRays[1]={{0,0},{0,10},1,1,3,0,1};
  d.fireRays[2]={{40,0},{0,10},1,1,1,0,1};
  d.fireTargets.push_back({10,10,{{{0,96},121}}});
  assert(d.fireCoverage({0,-176})==.75);
  assert(d.fireCoverage({-40,-176})==.25);
  assert(d.fireCoverage({100,-176})==0);
  d.fireTargets.clear();assert(d.fireCoverage({100,-176})==-1);
 } // 用实际射线及伤害频率估算输出；没有可伤目标时不要求追Boss。
 {Driver d;d.fireRays[1]={{0,0},{0,10},1,1,1,0,1};
  d.fireTargets.push_back({1,1,{{{-10,96},3},{{10,96},1}}});
  assert(d.fireCoverage({-10,-176})==.75&&d.fireCoverage({10,-176})==.25);
 } // 目标分布保留已见位置的停留权重，不把移动Boss外推到一个未来目标点。
 {Frame f;auto vertical=f.freeSpan({0,-208},{0,1},1);
  assert(vertical[0]+vertical[1]==48);
  f.add(circle(1,0,-215,2),33);vertical=f.freeSpan({0,-208},{0,1},1);
  assert(vertical[0]+vertical[1]==48);
 } // 板边会截住向外的按键；场外的弹不能迫使已经安全的自机上爬。
 {Frame f;f.add(circle(1,5,0,1),33);auto span=f.freeSpan({0,0},{1,0},1);
  assert(std::abs(span[0]-24)<1e-8&&std::abs(span[1]-3)<1e-8);
  assert(f.operatingRoom({0,0})<span[0]+span[1]);
 } // 一侧的近弹不应把另一侧大片可用空间抹掉。
 {Frame f;Row r=circle(1,0,0,1);r.v[3]=2;r.v[6]=-1;r.v[7]=4;f.add(r,33);
  auto span=f.freeSpan({0,0},{1,0},1);assert(span[0]+span[1]==48);
 } // 无有效判定的负半宽不能在择位阶段变成虚假的弹墙。
 for(double degrees:{0.,3.,6.,15.,45.}){
  double a=degrees*pi/180;Point p{0,-176};Frame f;
  for(int side:{-1,1}){Row r{};r.v[1]=side+2;r.v[3]=2;
   r.v[4]=p.x+side*8*std::cos(a);r.v[5]=p.y+side*8*std::sin(a);
   r.v[6]=2;r.v[7]=10000;r.v[8]=degrees;r.v[11]=1;f.add(r,33);
  }
  auto span=f.freeSpan(p,{std::cos(a),std::sin(a)},1);
  double expected=12-2*(std::abs(std::cos(a))+std::abs(std::sin(a)));
  assert(std::abs(span[0]+span[1]-expected)<1e-6);
 } // 斜通道按真实法向截面计宽，不因横竖外接框而消失。
 for(double angle:{-45.,0.,45.,90.}){
  Row r{};r.v[1]=1;r.v[3]=3;r.v[7]=300;r.v[8]=angle;r.v[11]=r.v[12]=1;r.v[15]=8;
  Frame f;f.add(r,33);double a=angle*pi/180;
  Point p{100*std::cos(a)-20*std::sin(a),100*std::sin(a)+20*std::cos(a)};
  assert(std::abs(f.operatingRoom(p)-16)<1e-8&&std::abs(f.clearance(p)-16)<1e-8);
 } // 光柱旁同样20坐标的位置，不能因旋转后落进横竖外接框而被当作没有空间。
 {Frame f;f.add(circle(1,3,0,1),33);
  assert(f.guardedHit({0,0},8)<0&&std::abs(f.operatingRoom({0,0})-2)<1e-5);
 } // 八个离散偏移没有命中，不代表它们围住的整片空间没有子弹。
 Point p{0,-176};
 {Driver d;d.level=33;d.tick=30;d.margin=1;d.previousPose=p;d.setupGoal=p;
  Row now=circle(1,0,-170.5,3);now.v[14]=0;now.v[15]=-4;now.v[16]=1;
  Row previous=now;previous.v[5]+=4;
  d.history[65536]={previous,29};d.phaseStart[65536]=0;
  d.queue={p,p};d.observe(&now,1);double out[2];d.step(p.x,p.y,out);
  assert(d.imminentReplans==1&&std::hypot(out[0]-p.x,out[1]-p.y)>0);
  now.v[5]-=4;Frame next;next.add(now,33);assert(next.guardedHit({out[0],out[1]},1)<0);
 } // 已观测速度使下一步旧指令遇险时，不能等三帧队列走完再更新。
 {Capture c(33);c.margin=1;playerMotion=PlayerMotion(33);
  for(int t=0;t<=120;++t){c.starts.push_back(c.rows.size());c.rows.push_back(circle(1,20,-16-2.*t,2));}
  c.starts.push_back(c.rows.size());SafetyRegions atlas(c,p);
  for(int horizon:{15,60,120}){auto m=atlas.map(0,horizon);
   for(int i=0;i<atlas.w*atlas.h;++i)assert((m.labels[i]<0)==atlas.blocked(i,0,horizon));}
 } // HTML三档与区域生成器读取同一份逐帧占用，不另写一套显示预测。
 double referenceArea=0;
 for(double degrees:{0.,3.,6.,15.}){
  Capture c(33);c.margin=1;double a=degrees*pi/180;
  for(int t=0;t<=12;++t){c.starts.push_back(c.rows.size());
   for(int side:{-1,1}){Row r{};r.v[1]=side+2;r.v[3]=2;
    r.v[4]=p.x+side*8*std::cos(a);r.v[5]=p.y+side*8*std::sin(a);
    r.v[6]=2;r.v[7]=10000;r.v[8]=degrees;r.v[11]=1;c.rows.push_back(r);}
  }c.starts.push_back(c.rows.size());Driver d;auto region=d.stationaryRegion(c,p,0,12);
  assert(region.contains(p));double area=region.area();
  if(degrees==0)referenceArea=area;
  assert(area>referenceArea*.95&&area<referenceArea*1.05);
 } // 真实边界与固定世界范围允许少量差异；转6度不能令同宽通道面积缩水15倍。
 {Capture c(33);c.margin=1;
  for(int t=0;t<=12;++t){c.starts.push_back(c.rows.size());c.rows.push_back(circle(1,0,-140,10));}
  c.starts.push_back(c.rows.size());Driver d;auto region=d.stationaryRegion(c,p,0,12);
  assert(region.contains(p)&&region.contains({0,0})&&!region.contains({0,-140}));
  assert(region.area()>140000); // 同一分量能绕过孔洞，不能用内接矩形丢掉其上半部分。
 }
 {Event e{};e.p=p;e.maximumId=10;e.causeId=1;e.seedCell(-8,8,-184,-168);
  Frame empty;e.baseline(empty,1);assert(e.areaBefore==33*33);
  Frame part;part.add(circle(1,0,-176,3),33);e.measureArea(part,1,1);
  assert(e.maxAreaLost>0&&e.maxAreaLost<e.areaBefore);int removed=e.maxAreaLost;
  part.add(circle(2,0,-176,100),33);e.measureArea(part,1,2);
  assert(e.maxAreaLost==removed); // 不威胁旧站位的另一个ID不能借面积项加分。
  auto clear=e.occupied(empty,1,true);assert(std::count(clear.begin(),clear.end(),1)==0);
  Frame full;full.add(circle(1,0,-176,30),33);e.measureArea(full,1,3);
  assert(e.maxAreaLost==e.areaBefore); // 局部削减与完全覆盖必须是不同数值。
 }
 {Event e{};e.p=p;e.maximumId=10;e.seedCell(-8,8,-184,-168);Frame empty;
  e.baseline(empty,1);Frame f;f.add(circle(1,0,-176,100),33);e.measureArea(f,1,1);
  assert(e.maxAreaLost==0); // 尚无实际威胁者身份，不根据邻域密度凭空制造难度。
 }
 {Event e{};e.p=p;e.maximumId=10;e.depart=0;e.seedCell(-8,8,-184,-168);Frame empty;
  for(int t=1;t<12;++t)assert(e.survives(empty,1,t));int before=e.cellLive;
  Frame cut;cut.add(circle(1,0,-176,3),33);assert(e.survives(cut,1,12));
  assert(e.cellLive<before);
  for(int t=13;t<25;++t)assert(e.survives(empty,1,t));assert(e.cellLive==before);
 } // 来弹离开后可用部分恢复，不能累计删除旧格点。
 {Event e{};e.p=p;e.maximumId=1000;e.depart=0;e.seedCell(-24,24,-200,-152);Frame empty;
  for(int t=1;t<=12;++t)assert(e.survives(empty,1,t));
  Frame f;f.add(circle(1,0,-176,3),33);assert(f.guardedHit(p,1)>=0);
  assert(e.survives(f,1,13));} // 旧点被占，区域剩余部分仍可留。
 {Event e{};e.p=p;e.maximumId=10;e.depart=0;e.seedCell(-2,2,-178,-174);
  Frame f;f.add(circle(1,0,-176,5),33);assert(!e.survives(f,1,1));}
 {Event e{};e.p=p;e.maximumId=10;e.depart=0;e.seedCell(-24,24,-200,-152);Frame empty;
  assert(e.survives(empty,1,1));
  assert(!e.stationaryCell[(48+4)*e.cellW+48+4]&&e.stationaryCell[48*e.cellW+48+4]);}
 for(double speed:{.5,1.,10.}){
  Event e{};e.p=p;e.maximumId=1000;e.depart=0;e.seedCell(-24,24,-200,-152);
  for(int t=1;t<=120;++t){Frame f;
   for(int i=0;i<40;++i){f.add(circle(i+1,-8,-300+i*12+speed*t,2),33);f.add(circle(i+101,8,-300+i*12+speed*t,2),33);}
   assert(e.survives(f,1,t));
  }
 }
 {Capture c(33);c.margin=1;
  for(int t=0;t<=120;++t){c.starts.push_back(c.rows.size());
   for(int side:{-1,1}){Row wall{};wall.v[1]=side+2;wall.v[3]=2;wall.v[4]=side*8+.005*t*t;
    wall.v[6]=2;wall.v[7]=10000;wall.v[11]=1;c.rows.push_back(wall);}}
  c.starts.push_back(c.rows.size());Driver d;auto path=d.horizontalContinuation(c,{0,-176},12);
  assert(path.size()==120);Point before{0,-176};
  for(int t=1;t<=120;++t){assert(path[t-1].y==-176);assert(length(before,path[t-1])<=4.5);
   assert(c.frame(t).guardedHit(path[t-1],1)<0);if(t<=12)assert(path[t-1].x==0);before=path[t-1];}
  assert(path.back().x>60);
 }
 {
  Driver d;d.level=33;d.setupComplete=true;d.continuingGoal=true;d.goalKind=1;
  for(int k=1;k<=40;++k)d.goalTail.push_back({2.*k,-176});
  Point p{0,-176};
  for(int t=0;t<50;++t){
   Row r=circle(1,30,-146-2.*t,2);r.v[15]=-2;r.v[16]=1;d.observe(&r,1);
   double out[2];d.step(p.x,p.y,out);p={out[0],out[1]};
   if(t<12)assert(p.x==2*(t+1));
  }
  assert(d.collisions==0&&d.marginCollisions==0&&d.late==0);
  assert(p.x==24&&p.y==-176&&d.events.size()==1);
  const auto&e=d.events[0];assert(e.executed&&e.closed>=0&&e.causeId==1);
  assert(e.depart==12&&e.arrive==12&&e.p.x==e.q.x);
  assert(e.oldPose(14).x==28); // 原地停留安全，但继续原定移动会中弹。
 }
 {
  Driver d;d.level=33;d.setupComplete=true;
  Point p{0,-176};
  for(int t=0;t<50;++t){
   Row r=circle(1,80,40-2.*t,2);r.v[15]=-2;r.v[16]=1;d.observe(&r,1);
   double out[2];d.step(p.x,p.y,out);p={out[0],out[1]};
   assert(p.x==0&&p.y==-176);
  }
  assert(d.collisions==0&&d.marginCollisions==0&&d.late==0&&d.events.empty());
 } // 原地持续安全、远处有来弹，不能凭空生成一次移动。
 {
  Driver d;d.level=33;d.setupComplete=true;d.continuingGoal=true;d.goalKind=1;
  for(int k=1;k<=40;++k)d.goalTail.push_back({2.*k,-176});
  Point p{0,-176};
  for(int t=0;t<50;++t){
   Row r=circle(1,80,40-2.*t,2);r.v[15]=-2;r.v[16]=1;d.observe(&r,1);
   double out[2];d.step(p.x,p.y,out);p={out[0],out[1]};
   assert(p.x==0&&p.y==-176);
  }
  assert(d.collisions==0&&d.marginCollisions==0&&d.late==0);
  for(const auto&e:d.events)assert(!e.executed);
 } // 当前区域持续宽敞且安全，不应为了完成旧计划中的指定坐标再走80像素。
 {
  Driver d;d.level=33;d.setupComplete=true;d.continuingGoal=true;d.goalKind=1;
  for(int k=1;k<=10;++k)d.goalTail.push_back({4.,-176});
  Row wall{};wall.v[1]=1;wall.v[3]=2;wall.v[4]=30;wall.v[5]=-176;
  wall.v[6]=2;wall.v[7]=200;wall.v[11]=1;
  d.observe(&wall,1);double out[2];d.step(4,-176,out);
  assert(out[0]==4&&out[1]==-176&&!d.continuingGoal&&d.goalTail.empty());
  assert(d.collisions==0&&d.marginCollisions==0&&d.late==0&&d.events.empty());
 } // 实际到达既定落点后结束动作，不保留重复的停留队列。
 {
  Driver d;d.level=33;d.setupComplete=true;Point p{0,-176};
  for(int t=0;t<100;++t){
   if(t==30){d.queue.clear();d.continuingGoal=true;d.goalKind=1;d.goalEvent=-1;
    for(int k=1;k<=48;++k)d.goalTail.push_back({p.x,p.y+2*k});}
   std::vector<Row> rows;
   for(int i=0;i<48;++i){double a=(i+.5)*2*pi/48;
    Row r=circle(i+1,(100+.5*t)*std::cos(a),(100+.5*t)*std::sin(a),2);
    r.v[14]=.5*std::cos(a);r.v[15]=.5*std::sin(a);r.v[16]=1;rows.push_back(r);}
   for(int i=0;i<8;++i){Row r{};r.v[1]=1000+i;r.v[3]=3;r.v[4]=170;r.v[5]=-200;
    r.v[7]=64;r.v[8]=i<4?90:0;r.v[11]=r.v[12]=1;r.v[15]=4;rows.push_back(r);}
   d.observe(rows.data(),int(rows.size()));double out[2];d.step(p.x,p.y,out);p={out[0],out[1]};
  }
  assert(d.collisions==0&&d.marginCollisions==0&&d.late==0);
 } // 已经看见的环只是通道身份边界；每次重验不能重新产生12帧“新预警”。
 {
  Driver d;d.level=33;d.setupComplete=true;std::vector<Row> rows;
  for(int i=0;i<48;++i){double a=(i+.5)*2*pi/48;
   Row r=circle(i+1,176*std::cos(a),176*std::sin(a),2);
   r.v[14]=.5*std::cos(a);r.v[15]=.5*std::sin(a);r.v[16]=1;rows.push_back(r);}
  for(int i=0;i<8;++i){Row r{};r.v[1]=1000+i;r.v[3]=3;r.v[4]=170;r.v[5]=-200;
   r.v[7]=64;r.v[8]=i<4?90:0;r.v[11]=r.v[12]=1;r.v[15]=4;rows.push_back(r);}
  d.observe(rows.data(),int(rows.size()));double out[2];d.step(0,-176,out);
  assert(d.collisions==0&&d.marginCollisions==0&&d.late==0&&!d.identityDiagnostics.empty());
  assert(d.identityDiagnostics[0][4]>d.identityDiagnostics[0][5]);
  assert(out[0]==0&&out[1]==-176&&d.events.empty());
 } // 轮廓经过自机处的真实空隙时，既不产生紧急反应，也不强迫移动。
 std::cout<<"PASS 区域更新：局部削减/完全覆盖、真实威胁者筛选、恢复、欧氏移速与三档平行弹速\n";
}
