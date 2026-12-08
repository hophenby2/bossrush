#define REFUGE_LIBRARY
#include "refuge_kernel.cpp"
#include <cassert>
using namespace refuge;
Row circle(int id,double x,double y,double r){
 Row row{};row.v[1]=id;row.v[3]=0;row.v[4]=x;row.v[5]=y;row.v[6]=row.v[7]=r;row.v[11]=1;return row;
}
int main(){
 Point p{0,-176};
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
  Driver d;d.level=33;d.setupComplete=true;d.continuingGoal=true;d.goalKind=1;
  for(int k=1;k<=40;++k)d.goalTail.push_back({2.*k,-176});
  Point p{0,-176};
  for(int t=0;t<50;++t){
   Row r=circle(1,80,40-2.*t,2);r.v[15]=-2;r.v[16]=1;d.observe(&r,1);
   double out[2];d.step(p.x,p.y,out);p={out[0],out[1]};
   assert(p.x==std::min(80,2*(t+1)));
  }
  assert(d.collisions==0&&d.marginCollisions==0&&d.late==0&&d.events.empty());
 } // 落点在108帧才有来弹，不应打断40帧即可完成的当前动作。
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
