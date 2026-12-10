#define REFUGE_LIBRARY
#include "refuge_kernel.cpp"
#include <cassert>
using namespace refuge;
Row circle(int id,double x,double y,double r){
 Row row{};row.v[1]=id;row.v[3]=0;row.v[4]=x;row.v[5]=y;row.v[6]=row.v[7]=r;row.v[11]=1;return row;
}
int main(){
 assert(Driver::roomPenalty(2)>50*Driver::roomPenalty(10));
 assert(Driver::roomPenalty(5)>Driver::roomPenalty(10));
 assert(Driver::roomPenalty(10)>Driver::roomPenalty(15));
 assert(Driver::roomPenalty(20)==0&&Driver::roomPenalty(40)==0);
 assert(std::isfinite(Driver::roomPenalty(0)));
 // 20像素以上不再奖励更远的空地；细缝连续受罚，不靠提高择位优先级。
 for(double halfWidth:{2.,5.}){
  Capture c(33);c.margin=1;
  for(int t=0;t<=120;++t){c.starts.push_back(c.rows.size());
   for(int side:{-1,1}){Row wall{};wall.v[1]=side+2;wall.v[3]=2;
    wall.v[4]=side*(halfWidth+1);wall.v[6]=1;wall.v[7]=1000;wall.v[11]=1;c.rows.push_back(wall);}
  }c.starts.push_back(c.rows.size());Driver d;d.margin=1;playerMotion=PlayerMotion(33);
  assert(c.life({0,0},0,60)==60);
  assert(d.landingControlTier(c,{0,0},0,60)==(halfWidth==2?1:0));
  auto choice=d.relocationDeparture(c,{0,-10},playerMotion.route({0,-10},{0,0}),0,120);
  assert(choice.start>=0); // 窄区不可操作时降为退路，不能直接删除唯一可行通道。
 }
 {Capture c(33);c.margin=1;for(int t=0;t<=120;++t)c.starts.push_back(0);c.starts.push_back(0);
  Driver d;playerMotion=PlayerMotion(33);
  assert(d.landingControlTier(c,{184,-208},0,60)==0);
  auto near=playerMotion.route({0,0},{4,0}),far=playerMotion.route({0,0},{40,0});
  assert(d.relocationCost(c,{0,0},far,0,60)>d.relocationCost(c,{0,0},near,0,60));
 } // 空场板角仍容得下一帧实际修正；越界输入的钳位不制造假危险。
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
 {Capture c(33);c.margin=1;
  for(int t=0;t<=120;++t){c.starts.push_back(c.rows.size());
   for(int side:{-1,1}){Row r{};r.v[1]=side+2;r.v[3]=2;r.v[4]=side*12;
    r.v[6]=2;r.v[7]=100;r.v[11]=1;r.v[17]=4;c.rows.push_back(r);}}
  c.starts.push_back(c.rows.size());Driver d;d.margin=1;
  assert(std::abs(d.relocationCost(c,{0,0},{{0,0}},0,60)-d.relocationCost(c,{8,0},{{8,0}},0,60))<1e-12);
 } // 静态通道的真实净宽不随站位偏心改变，不能借空间项强制在安全区内居中。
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
 {Capture c(33);c.margin=1;
  for(int t=0;t<=120;++t){c.starts.push_back(c.rows.size());c.rows.push_back(circle(1,20,-16-2.*t,2));}
  c.starts.push_back(c.rows.size());Driver d;
  auto path=playerMotion.route(p,{20,-176});
  int shortStart=d.stopDeparture(c,p,path,0,120,15,1);
  int mediumStart=d.stopDeparture(c,p,path,0,120,60,1);
  assert(shortStart>60&&mediumStart>=0&&mediumStart<20);
  assert(c.life(path.back(),mediumStart+int(path.size()),60)==60);
 } // 推迟起步后必须仍保留所选60帧落脚，不能改成只检查15帧。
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
   assert(p.x==std::min(80,2*(t+1))&&p.y==-176);
  }
  assert(d.collisions==0&&d.marginCollisions==0&&d.late==0);
  for(const auto&e:d.events)assert(!e.executed);
 } // 模糊预警可以提前准备，但不能中断40帧的已定动作，也不能把未执行计划计作操作。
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
