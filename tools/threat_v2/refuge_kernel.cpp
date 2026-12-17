// 实际判定与规划分开。观测模型只影响预测安全区与像素费用。
// schema4 的全部正式形状；无缺省圆形。编译为独立离线工具，原发弹逻辑不变。
#include <algorithm>
#include <array>
#include <cmath>
#include <complex>
#include <cstdint>
#include <cstring>
#include <cstdlib>
#include <deque>
#include <memory>
#include <fstream>
#include <iostream>
#include <iomanip>
#include <limits>
#include <map>
#include <queue>
#include <stdexcept>
#include <string>
#include <tuple>
#include <unordered_map>
#include <unordered_set>
#include <vector>
#include <zlib.h>
#if defined(REFUGE_ROOM) && defined(__AVX2__) && (defined(__GNUC__) || defined(__clang__)) && !defined(REFUGE_SCALAR)
#include <immintrin.h>
#endif
namespace refuge {
constexpr double pi=3.14159265358979323846;
struct Row {double v[20];};
struct Point {double x,y;};
#ifdef REFUGE_ROOM
#include "refuge_patterns.hpp"
#endif
// schema 3：激光行的 aux3 位 8 标记末两列为停判时间。旧行末两列仍是坐标。
inline bool beamTiming(const double *v){
 return (v[12]==1 || v[12]==3) && v[17]>=8 &&
        (v[3]==1 || v[3]==3 || v[3]==4 || v[3]==11 || v[3]==12);
}
// 普通矩形弹的 aux3 位 16 表示末两列是停判、恢复的相对帧数。
// 停判中 aux2=2 表示 aux0/1 保留停判前最后一次观测的速度。
// 带时钟且 aux2<0 时，-aux2 是已知同向漂移速率，aux0/1 是正常速度。
inline bool bulletTiming(const double *v){
 return v[12]==0 && v[3]==2 && (v[17]==16 || v[17]==20) &&
        v[18]>=0 && v[19]>v[18] && (v[18]>0)==(v[11]==1);
}
struct Moving {
 Row row;
 double vx=0,vy=0,vr=0,uncertaintyX=0,uncertaintyY=0;
 Point jitter{};
 bool steadyVelocity=false;
 double fullUntil=0,until=0;
 bool expired(int k)const{return until>0 && k>=until;}
 int pauseAt=0,resumeAt=0;
 Point drift{};
 bool paused(int k)const{return resumeAt && k>=pauseAt && k<resumeAt;}
 Point linearDelta(int k)const{
  Point d{vx*k,vy*k};
  if(resumeAt && k>=pauseAt){
   // 停判当帧已经漂移，恢复当帧已经走第一步正常速度。
   int steps=std::min(k+1,resumeAt)-std::max(1,pauseAt);
   d.x+=(drift.x-vx)*steps;d.y+=(drift.y-vy)*steps;
  }
  return d;
 }
#ifdef REFUGE_ROOM
 ObservedArc arc{};
 LearnedPath learned{};
 Point flow{};
 double flowTurn=0, growth=0;
#endif
};
constexpr double directionErrorDegrees=1.;
Point directionPerceptionSpread(Point velocity){
 // 目测方向的固定小角度误差：横向误差随外推距离增长，扫掠区为梯形。
 // 当前速度确定外推中心，方向不确定性只作用于外圈。
 double slope=std::tan(directionErrorDegrees*pi/180);
 return {-velocity.y*slope,velocity.x*slope};
}
Point observedLateralSpread(Point velocity,const std::deque<std::pair<int,Point>>&samples){
 double speed=std::hypot(velocity.x,velocity.y),largest=0;
 Point normal=speed>0?Point{-velocity.y/speed,velocity.x/speed}:Point{0,0};
 for(const auto&s:samples)largest=std::max(largest,std::abs(s.second.x*normal.x+s.second.y*normal.y));
 return {normal.x*largest,normal.y*largest};
}
Moving observedMotion(const Row&r,const Row*previous,double dt){
 Moving m{r};
 if(beamTiming(r.v)){
  m.row.v[17]-=8;
  m.fullUntil=r.v[18];m.until=r.v[19];
  m.row.v[18]=r.v[4];m.row.v[19]=r.v[5];
 }
 // 速度只来自同一对象当前观测。分部变化、断采后均不得沿用旧速度。
 const auto *v=r.v;
 const bool adjacent=previous && dt==1 && previous->v[3]==v[3] && previous->v[12]==v[12];
 if(adjacent){
  m.vx=v[4]-previous->v[4];m.vy=v[5]-previous->v[5];
  m.vr=std::remainder(v[8]-previous->v[8],360.);
  if(v[3]==11 && m.vr!=0){
   // 宽光束记录的是矩形中心。分离本帧转动造成的圆弧位移，得到光源的瞬时平移。
   const double a=v[8]*pi/180,b=previous->v[8]*pi/180;
   m.vx-=v[6]*(std::cos(a)-std::cos(b));
   m.vy-=v[6]*(std::sin(a)-std::sin(b));
  }
  if(std::hypot(m.vx,m.vy)>32)m.vx=m.vy=0;
 }
 // aux2 在预警中表示剩余帧数，不能将剩一帧的预警误读为普通弹速度。
 if(v[12]==0 && v[3]<=2 && v[16]==1){m.vx=v[14];m.vy=v[15];}
 if(bulletTiming(v)){
  m.row.v[17]-=16;
  m.pauseAt=int(v[18]);m.resumeAt=int(v[19]);
  if(v[16]<0){
   m.vx=v[14];m.vy=v[15];
   double speed=std::hypot(m.vx,m.vy);
   if(speed>0)m.drift={-v[16]*m.vx/speed,-v[16]*m.vy/speed};
  }else if(!m.pauseAt){
   // 未预告的横移只从连续观测取得。
   if(adjacent)m.drift={m.vx,m.vy};
   m.vx=v[16]==2?v[14]:0;m.vy=v[16]==2?v[15]:0;
  }
  m.row.v[18]=m.row.v[19]=0;
 }
#ifdef REFUGE_ROOM
 if(v[12]==0 && v[3]==6){
  double dx=v[4]-v[18],dy=v[5]-v[19];
  if(std::hypot(dx,dy)<=32){m.vx=dx;m.vy=dy;}
 }
 m.steadyVelocity=adjacent || (v[12]==0 && v[3]<=2 && v[16]==1) || (m.resumeAt && v[16]<0);
 // 中心加半长的光束：扣除伸长带来的中心位移，分别外推发射端与末端。
 // 只对持续同向伸长的实测光束生效，预警短段切全长时重新取样。
 if(adjacent && v[3]==11 && v[12]==1 && v[11] && previous->v[11]){
  double g=v[6]-previous->v[6],a=previous->v[8]*pi/180;
  double dx=g*std::cos(a),dy=g*std::sin(a);
  if(g>.05 && g<=24 && std::hypot(m.vx-dx,m.vy-dy)<.5+g*.1){
   m.growth=g;m.vx-=dx;m.vy-=dy;
  }
 }
 // 只从当前端点移动量估计光束伸长。中点切全长的瞬时跳变不属于伸长。
 if(adjacent && v[3]==3 && v[12]==1 && v[11]==previous->v[11] && !v[6] && !v[14] && v[15]>0){
  double growth=v[7]-previous->v[7];
  if(growth>.05 && growth<40)m.growth=growth;
 }
 // 变宽光束先伸展末段，再增加中段。用三段总长的瞬时差分，避免把段间转换当作突然加速。
 if(adjacent && v[3]==12 && v[12]==1 && v[11] && previous->v[11]){
  const auto* p=previous->v;
  const double growth=(v[6]+v[7]+v[14])-(p[6]+p[7]+p[14]);
  if(growth>.05 && growth<40)m.growth=growth;
 }
#endif
 return m;
}
Row extrapolateObserved(const Moving&m,int k){
 Row r=m.row;
 // 定时发射的光柱。原点是已显示的光源，aux0 为半长增量，aux1 为初始中心偏移。
 if(r.v[3]==11 && r.v[12]==3 && r.v[17]==5){
  if(k<r.v[16] || m.expired(k))return r;
  double gain=(k-r.v[16])*r.v[14],a=r.v[8]*pi/180;
  r.v[4]+=(r.v[15]+gain)*std::cos(a);
  r.v[5]+=(r.v[15]+gain)*std::sin(a);
  r.v[6]+=gain;r.v[11]=1;r.v[12]=1;r.v[17]=0;
  return r;
 }
 auto d=m.linearDelta(k);
 double dx=d.x,dy=d.y;
 if(m.resumeAt)r.v[11]=!m.paused(k);
#ifdef REFUGE_ROOM
 if(m.arc.speed && (!m.resumeAt || k<m.pauseAt)){auto d=m.arc.displacement(m.vx,m.vy,k);dx=d.x;dy=d.y;}
#endif
 // 不读取未来轨迹或变换程序。
 if(r.v[3]==11 && m.vr!=0){
  const double a=r.v[8]*pi/180,b=(r.v[8]+m.vr*k)*pi/180;
  dx+=r.v[6]*(std::cos(b)-std::cos(a));
  dy+=r.v[6]*(std::sin(b)-std::sin(a));
 }
 r.v[4]+=dx;r.v[5]+=dy;r.v[8]+=m.vr*k;
 // 全长收束后，只保留中点判定的保守包络。整束到期由各投影入口统一跳过。
 if(r.v[3]==3 && m.fullUntil>0 && k>=m.fullUntil && k<m.until){
  double length=r.v[6]+r.v[7]+r.v[14],size=std::min(length,r.v[15]);
  double shift=(length-size)*.5,a=r.v[8]*pi/180;
  r.v[4]+=shift*std::cos(a);r.v[5]+=shift*std::sin(a);
  r.v[6]=r.v[14]=0;r.v[7]=size;
 }
 if(r.v[3]==1&&r.v[12]!=3&&r.v[17]==2){double a=m.vr*k*pi/180,ca=std::cos(a),sa=std::sin(a),co=r.v[14],si=r.v[15];
  r.v[14]=co*ca-si*sa;r.v[15]=co*sa+si*ca;}
#ifdef REFUGE_ROOM
 // 安全区和视野评分共用观测到的伸长速度，最多外推 24 帧。收束后不再延长。
 if(r.v[3]==12 || (r.v[3]==3 && (!m.fullUntil || k<m.fullUntil)))
  r.v[7]+=m.growth*std::min(k,24);
 if(r.v[3]==11 && m.growth>0){
  double gain=m.growth*std::min(k,24),a=r.v[8]*pi/180;
  r.v[4]+=gain*std::cos(a);r.v[5]+=gain*std::sin(a);r.v[6]+=gain;
 }
#endif
 if(r.v[3]==4){r.v[6]+=dx;r.v[7]+=dy;}
 if(r.v[3]==6||r.v[3]==9){r.v[18]+=dx;r.v[19]+=dy;}
 if(r.v[3]==13){r.v[18]+=dx/48;r.v[19]+=dy/48;}
 // 预警标记与实际椭圆的方向余弦、手动判定模式共用字段，投影时先分离。
 if(r.v[3]<=2 && r.v[12]==3)r.v[17]=0;
 if(r.v[3]<=2&&r.v[12]==0){r.v[18]=m.uncertaintyX*k;r.v[19]=m.uncertaintyY*k;}
 return r;
}
// 与已观测原版录像及移植版 official player 数据核对的运动约束。
// Point 由调用方定义。这里只生成方向键输入可执行的位移，不生成任意角速度。
struct PlayerMotion {
 int level=33;
 double slow=2,fast=4.5,top=192,rate=1;
 bool hostStorage=false;
 explicit PlayerMotion(int l=33):level(l){
  if(l==29||l==30||l==32){fast=4;top=208;}
  if(l==32)slow=1.6;
 }
 Point step(Point p,int dx,int dy,bool focus=true)const{
  double speed=(focus?slow:fast)*(dx&&dy?std::sqrt(.5):1);
  double vx=dx*speed,vy=dy*speed;
  if(level==33){vx=std::trunc(std::trunc(vx*100)*rate)/100;vy=std::trunc(std::trunc(vy*100)*rate)/100;}
  else{vx*=rate;vy*=rate;}
  Point q{std::clamp(p.x+vx,-184.,184.),std::clamp(p.y+vy,-208.,top)};
  if(level==29||level==30||level==32){
   // 原版 6/7/8 存储左上原点的 float 坐标；不能按 double 无限累积精度。
   q.x=double(float(float(p.x+192)+float(vx)))-192;
   q.y=224-double(float(float(224-p.y)-float(vy)));
   q.x=std::clamp(q.x,-184.,184.);q.y=std::clamp(q.y,-208.,top);
  }
  // 移植宿主的 Lua 对象属性还会再存一次 float；队列必须使用执行后的同一落点。
  if(hostStorage){q.x=float(q.x);q.y=float(q.y);}
  return q;
 }
 int keys(Point p,Point q)const{
  if(std::hypot(p.x-q.x,p.y-q.y)<1e-7)return 0;
  for(bool focus:{true,false})for(int dy=-1;dy<=1;++dy)for(int dx=-1;dx<=1;++dx){
   Point v=step(p,dx,dy,focus);if(std::hypot(q.x-v.x,q.y-v.y)<1e-5)
    return (focus?4:0)|(dy>0?16:dy<0?32:0)|(dx<0?64:dx>0?128:0);
  }return -1;
 }
 bool legal(Point p,Point q)const{return keys(p,q)>=0;}
 Point toward(Point p,Point target,bool fastAllowed=false)const{
  Point best=p;double distance=std::hypot(p.x-target.x,p.y-target.y);
  for(bool focus:{true,false}){
   if(!focus&&!fastAllowed)continue;
   for(int dy=-1;dy<=1;++dy)for(int dx=-1;dx<=1;++dx){
    Point q=step(p,dx,dy,focus);double d=std::hypot(q.x-target.x,q.y-target.y);
    if(d<distance-1e-7){distance=d;best=q;}
   }
  }return best;
 }
 std::vector<Point> route(Point p,Point target,bool fastAllowed=false,int limit=120)const{
  std::vector<Point> out;
  for(int i=0;i<limit;++i){Point q=toward(p,target,fastAllowed);
   if(std::hypot(p.x-q.x,p.y-q.y)<1e-7)break;
   out.push_back(q);p=q;
  }return out;
 }
};
static thread_local PlayerMotion playerMotion;

// Barrage.VolumeJudge的致死内框与边缘推挤；依据源状态重算，不读取命中回调结果。
bool volumeContact(const Row& row,const Row& context,Point p,const Point* previous=nullptr){
 const auto*r=row.v;const auto*c=context.v;double scale=r[17],fx=c[8],fy=c[14];
 double px=p.x/scale+481,py=360-p.y/scale;
 Point old=previous?*previous:c[16]==1?p:Point{c[4],c[5]};
 double bx=old.x/scale+481,by=360-old.y/scale;
 double co=std::cos(r[8]*pi/180),si=std::sin(r[8]*pi/180);
 double dx=px-fx,dy=py-fy,x=dx*co+dy*si,y=dy*co-dx*si;
 dx=bx-fx;dy=by-fy;double beforeX=dx*co+dy*si,beforeY=dy*co-dx*si;
 double left=r[6],top=r[7],w=r[14],h=r[15],percent=r[16];
 auto contains=[](double x,double y,double l,double t,double w,double h){return x>=l&&x<l+w&&y>=t&&y<t+h;};
 if(!contains(x,y,left,top,w,h))return false;
 double cx=left+std::floor(w/2),cy=top+std::floor(h/2);
 if(contains(x,y,std::trunc((left-cx)*percent+cx),std::trunc((top-cy)*percent+cy),std::trunc(w*percent),std::trunc(h*percent)))return true;
 dx=c[6]-fx;dy=c[7]-fy;double vx=-(dx*co+dy*si),vy=-(dy*co-dx*si);
 double mx=vx+x-beforeX,my=vy+y-beforeY,length=std::sqrt(mx*mx+my*my),speed=std::sqrt(vx*vx+vy*vy);
 if(length>0&&length<=10){mx=mx/length*10;my=my/length*10;}
 double nx=bx,ny=by;
 auto edge=[&](double ex,double ey,double ew,double eh,double ox,double oy){
  double cross=mx*eh-my*ew;
  if(cross*cross<=.0001*(mx*mx+my*my)*(ew*ew+eh*eh))return;
  double t=((ex-beforeX)*eh-(ey-beforeY)*ew)/cross;
  if(t<0||t>1)return;
  double ix=beforeX+t*mx+speed*ox,iy=beforeY+t*my+speed*oy;
  nx=ix*co-iy*si+fx;ny=iy*co+ix*si+fy;
 };
 edge(left-4,top,w+4,0,0,-1);edge(left-4,top+h,w+4,0,0,1);
 edge(left,top-4,0,h+4,-1,0);edge(left+w,top-4,0,h+4,1,0);
 if(nx==px&&ny==py)return false;
 if(c[15]==1)return nx<208||nx>754||ny<39||ny>686;
 double gx=float(((nx-145)-336)*scale),gy=float((360-ny)*scale);
 return gx<c[18]||gx>c[19]||gy<c[13]||gy>c[17];
}
struct Ring {
 int key=0,birth=0,count=0,tick=0;double x=0,y=0,r=0,vr=0,vx=0,vy=0,width=0,residual=0;
 Row at(int t=0)const{Row a{};a.v[1]=-key-1;a.v[3]=14;a.v[4]=x+vx*t;a.v[5]=y+vy*t;
  a.v[6]=std::max(0.,r+vr*t-width);a.v[7]=std::max(0.,r+vr*t+width);a.v[11]=1;a.v[12]=1;return a;}
};
double sq(double x){return x*x;}
double seg(double x,double y,double ax,double ay,double bx,double by,bool native=false){
 double dx=bx-ax,dy=by-ay,l=dx*dx+dy*dy;
 double t=l?((x-ax)*dx+(y-ay)*dy)/l:1;
 t=native?(t<0||t>1?1:t):std::clamp(t,0.,1.);
 return std::hypot(x-ax-t*dx,y-ay-t*dy);
}
struct Shape {
 Row row; double co,si,x0,x1,y0,y1; int type,id,part;
 Shape(const Row& r):row(r),type(int(r.v[3])),id(int(r.v[1])),part(int(r.v[2])) {
  if(beamTiming(row.v))row.v[17]-=8;
  if(bulletTiming(row.v))row.v[17]-=16;
  const double* v=row.v;double a=std::abs(v[6]),b=std::abs(v[7]);
  co=std::cos(v[8]*pi/180);si=std::sin(v[8]*pi/180);
  if(type==1&&v[17]==2){co=v[14];si=v[15];}
  double x=v[4],y=v[5],rx=0,ry=0;
  if(type==0||type==5){rx=ry=a;}
  else if(type==1||type==2||type==11){rx=a*std::abs(co)+b*std::abs(si);ry=a*std::abs(si)+b*std::abs(co);
   if(type==1&&v[17]==2){double norm=co*co+si*si;rx/=norm;ry/=norm;}}
  else if(type==8){rx=b*std::abs(co)+a*std::abs(si);ry=b*std::abs(si)+a*std::abs(co);}
  else if(type==3||type==12){
   double l=type==3?std::max({0.,v[6],v[6]+v[7],v[6]+v[7]+v[14]}):a+b+std::abs(v[14]);
   double w=type==3?std::max(0.,v[15])*.5:std::max(std::abs(v[15]),std::abs(v[16]));
   x0=std::min(x,x+l*co)-std::abs(si)*w;x1=std::max(x,x+l*co)+std::abs(si)*w;
   y0=std::min(y,y+l*si)-std::abs(co)*w;y1=std::max(y,y+l*si)+std::abs(co)*w;return;
  }else if(type==4){double r=std::abs(v[14]);x0=std::min(x,double(v[6]))-r;x1=std::max(x,double(v[6]))+r;y0=std::min(y,double(v[7]))-r;y1=std::max(y,double(v[7]))+r;return;}
  else if(type==6){
   rx=a*std::abs(co)+b*std::abs(si);ry=a*std::abs(si)+b*std::abs(co);
   x0=std::min(x,double(v[18]))-rx;x1=std::max(x,double(v[18]))+rx;
   y0=std::min(y,double(v[19]))-ry;y1=std::max(y,double(v[19]))+ry;return;
  }else if(type==9){rx=ry=(std::abs(v[6])+std::abs(v[7])+std::abs(v[14])+std::abs(v[15]))*v[17];}
  else if(type==13){rx=std::abs(v[6]*v[14]*48);ry=std::abs(v[7]*v[14]*48);}
  else if(type==14){rx=ry=b;}
  else if(type==10){rx=a*std::abs(co)+b*std::abs(si);ry=a*std::abs(si)+b*std::abs(co);}
  else throw std::runtime_error("未实现的真实判定形状 "+std::to_string(type));
  x0=x-rx;x1=x+rx;y0=y-ry;y1=y+ry;
  // 宿主普通弹使用float坐标。不能把1e-14的发射误差当成可站的弹框外侧。
  if(type==0||type==1||type==2||type==5){
   x0=std::nextafter(float(x0),-std::numeric_limits<float>::infinity());x1=std::nextafter(float(x1),std::numeric_limits<float>::infinity());
   y0=std::nextafter(float(y0),-std::numeric_limits<float>::infinity());y1=std::nextafter(float(y1),std::numeric_limits<float>::infinity());
  }
 }
 double straightLaserRoom(Point p)const{
  const auto*r=row.v;double dx=p.x-r[4],dy=p.y-r[5];
  double u=dx*co+dy*si,v=-dx*si+dy*co;
  double end=std::max({0.,r[6],r[6]+r[7],r[6]+r[7]+r[14]});
  return std::hypot(std::max({-u,u-end,0.}),std::max(0.,std::abs(v)-std::max(0.,r[15])*.5));
 } // 直线光柱的有向外框；锥形头尾可保守包住，不能用横竖外接框填满整片斜下区域。
 bool hit(double x,double y)const {
  const double* r=row.v;
  // NativeActorCollision.contact和夏夜祭HitCheck对非正椭圆轴直接判无接触。
  // 负值不是一个取绝对值后仍然致死的正半径。
  if((type==1||type==8)&&(r[6]<=0||r[7]<=0))return false;
  if(type==2&&(r[6]<0||r[7]<0))return false;
  if((type==0||type==5)&&r[6]<=0)return false;
  if(x<x0||x>x1||y<y0||y>y1)return false;
  double dx=x-r[4],dy=y-r[5],a=std::abs(r[6]),b=std::abs(r[7]);
  if(type==0||type==5){float xx=float(float(x)-float(r[4])),yy=float(float(y)-float(r[5])),radius=float(a);
   if(type==0&&(std::abs(xx)>=radius||std::abs(yy)>=radius))return false;
   return float(xx*xx+yy*yy)<=float(radius*radius);}
  double u=dx*co+dy*si,v=-dx*si+dy*co;
  if(type==1||type==2){
   if(type==2&&r[17]==4)return std::abs(dx)<=a&&std::abs(dy)<=b;
   if(type==1&&r[17]==2)return u*u/(a*a)+v*v/(b*b)<=1;
   float xx=float(float(x)-float(r[4])),yy=float(float(y)-float(r[5]));
   float uu=float(xx*float(co)+yy*float(si)),vv=float(-xx*float(si)+yy*float(co));
   float aa=float(a),bb=float(b);
   bool nativeHit=type==2?std::abs(uu)<=aa&&std::abs(vv)<=bb:
       aa>0&&bb>0&&float(float(uu*uu)/float(aa*aa)+float(vv*vv)/float(bb*bb))<=1;
   if(r[17]==3)return nativeHit&&(type==2?std::abs(dx)<=a&&std::abs(dy)<=b:dx*dx/a/a+dy*dy/b/b<1);
   return nativeHit;
  }
  if(type==11)return std::abs(u)<=a&&std::abs(v)<=b;
  if(type==3){
   double head=r[6],middle=r[7],tail=r[14],width=r[15]/2;
   if(u<=0||width<=0)return false;
   if(u<head)return std::abs(v)<u/head*width;
   if(u<head+middle)return std::abs(v)<width;
   double end=head+middle+tail;
   return u<end&&tail!=0&&std::abs(v)<(end-u)/tail*width;
  }
  if(type==12){
   double c=std::abs(r[14]),len=a+b+c,w;
   if(u<=0||u>=len)return false;
   {double w0=std::abs(r[15]),w1=std::abs(r[16]);
    if(u<a)w=a>0?w0*u/a:0;
    else if(u<a+b){double f=b>0?(u-a)/b:0;w=w0+(w1-w0)*(f<.5?2*f:2-2*f);}
    else w=c>0?w0*(len-u)/c:0;
   }
   return std::abs(v)<=w;
  }
  if(type==4)return seg(x,y,r[4],r[5],r[6],r[7])<std::abs(r[14]);
  if(type==6){
   // 永夜篇只补端点粗筛圆之外的穿越；圆内保留宿主实际较小的端点判定。
   if(r[17]==1&&dx*dx+dy*dy<=double(r[16])*r[16])return false;
   double ex=r[4]-r[18],ey=r[5]-r[19],l=ex*ex+ey*ey;
   double t=l?((x-r[18])*ex+(y-r[19])*ey)/l:1;
   if(t<0||t>1)t=1;
   dx=x-r[18]-t*ex;dy=y-r[19]-t*ey;
   u=dx*co+dy*si;v=-dx*si+dy*co;
   return a>0&&b>0&&sq(u/a)+sq(v/b)<=1;
  }
  // 夏夜祭非等比体术：原式的dy为物体y-自机y，旋转方向也随之改变。
  if(type==8){double d=std::sqrt(dx*dx+dy*dy);if(r[14]==1)return d<a;
   double angle=r[8]*pi/180-std::atan2(-dy,dx),px=d*std::cos(angle),py=d*std::sin(angle);
   return a>0&&b>0&&py*py/a/a+px*px/b/b<1;}
  if(type==9){
   // 外框推挤与内框致死不同。这里只输出致死框，推挤在路线验收中单列。
   double scale=r[17],left=r[6],top=r[7],w=r[14],h=r[15],p=r[16];
   double cx=left+std::floor(w/2),cy=top+std::floor(h/2);
   double ix=std::trunc((left-cx)*p+cx),iy=std::trunc((top-cy)*p+cy);
   u=(dx*co-dy*si)/scale;v=(-dx*si-dy*co)/scale;
   return u>=ix&&u<ix+std::trunc(w*p)&&v>=iy&&v<iy+std::trunc(h*p);
  }
  if(type==10)return r[16]==1?(a>0&&b>0&&sq(dx/a)+sq(dy/b)<1):(std::abs(u)<a&&std::abs(v)<b);
  if(type==13){
   float rx=float(r[6]*r[14]),ry=float(r[7]*r[14]);
   float fx=float(x/48+4.5),fy=float(y/48-4.8);
   float xx=float(r[18]-fx),yy=float(r[19]-fy);
   return std::abs(xx)<rx&&std::abs(yy)<ry&&float(rx*rx)>float(float(xx*xx)+float(yy*yy));
  }
  if(type==14){double d=std::hypot(dx,dy);return d>a&&d<b;}
  throw std::runtime_error("形状无判定函数");
 }
};
// 每个实际逻辑帧建立空间索引，激光不沿头部位移或传送连线追加假判定。
struct Frame {
 static constexpr int NX=24,NY=28,CELL=16;
 std::vector<Shape> shapes;std::array<std::vector<int>,NX*NY> cells;
 std::unordered_map<int,std::vector<Shape>> masks;
 std::unordered_map<int,Row> volumeContexts;
 mutable std::vector<unsigned> roomSeen;mutable unsigned roomEpoch=0;
 bool preferenceFromPrediction=false;
 int cellx(double x)const{return std::clamp(int(std::floor((x+192)/CELL)),0,NX-1);}
 int celly(double y)const{return std::clamp(int(std::floor((y+224)/CELL)),0,NY-1);}
 void add(const Row& r,int level){
  if(r.v[3]==15){volumeContexts[int(r.v[1])]=r;return;}
  if(r.v[3]==10){auto &m=masks[int(r.v[1])];m.emplace_back(r);
   std::sort(m.begin(),m.end(),[](const Shape&a,const Shape&b){return a.row.v[15]<b.row.v[15];});return;}
  if(r.v[11]!=1||r.v[12]>=3)return;
  if(level==29&&r.v[12]==2&&r.v[9]==6)return; // TH08 NONTJT只可受弹，没有体术。
  Shape s(r);
  double ex=preferenceFromPrediction&&s.type<=2&&r.v[12]==0?std::abs(r.v[18]):0;
  double ey=preferenceFromPrediction&&s.type<=2&&r.v[12]==0?std::abs(r.v[19]):0;
  if(s.x1+ex< -224||s.x0-ex>224||s.y1+ey< -256||s.y0-ey>256)return;
  int i=int(shapes.size());shapes.push_back(s);
  for(int y=celly(s.y0-ey);y<=celly(s.y1+ey);++y)for(int x=cellx(s.x0-ex);x<=cellx(s.x1+ex);++x)cells[y*NX+x].push_back(i);
 }
 bool masked(int id,double x,double y)const{
  auto m=masks.find(id);if(m==masks.end())return false;
  auto &v=m->second;int value=v[0].row.v[14]==1?0:1;
  for(const auto &s:v){if(s.hit(x,y)){if(s.row.v[14]==1)++value;else value=0;}}
  return value==0;
 }
 bool shapeHit(const Shape&s,Point p,const Point*previous=nullptr)const{
  bool contact=s.hit(p.x,p.y);
  if(s.type==9){auto context=volumeContexts.find(s.id);if(context!=volumeContexts.end())contact=volumeContact(s.row,context->second,p,previous);}
  return contact&&(s.type!=9||!masked(s.id,p.x,p.y));
 }
 bool knownShapeHit(const Shape&s,Point p,int maximumId,const std::vector<Row>*warnings,const Point*previous=nullptr)const{
  if(!shapeHit(s,p,previous))return false;
  if(s.id<=maximumId)return true;
  if(warnings&&s.type==3)for(const auto&w:*warnings){
   double dx=s.row.v[4]-w.v[4],dy=s.row.v[5]-w.v[5];
   if(std::abs(std::remainder(s.row.v[8]-w.v[8],360.))<.001&&std::abs(-dx*s.si+dy*s.co)<.001&&Shape(w).hit(p.x,p.y))return true;
  }
  return false;
 }
 bool guardedShapeHit(const Shape&s,Point p,double margin,int maximumId=INT32_MAX,const std::vector<Row>*warnings=nullptr)const{
  if(knownShapeHit(s,p,maximumId,warnings))return true;
  if(margin>0)for(int dx=-1;dx<=1;++dx)for(int dy=-1;dy<=1;++dy)if(dx||dy)
   if(knownShapeHit(s,{p.x+dx*margin,p.y+dy*margin},maximumId,warnings))return true;
  return false;
 }
 int hit(Point p,int maximumId=std::numeric_limits<int>::max(),const std::vector<Row>* warnings=nullptr,bool physicalOnly=false,const Point* previous=nullptr)const{
  for(int i:cells[celly(p.y)*NX+cellx(p.x)]){const auto&s=shapes[i];
   if(physicalOnly&&s.id<0)continue;
   // 明确预警后新建的光柱拥有新的对象ID，但不是未见的随机攻击。
   if(knownShapeHit(s,p,maximumId,warnings,previous))return i;
  }return -1;
 }
 // Windows Sub 点对圆的快速包围盒允许相切，随后用单精度圆心距离检查。
 // 这里只核对当前宿主的实际接触，不改变其他平台或规划时的余量。
 int observedHit(Point p)const{
#if defined(_WIN32) && defined(REFUGE_METRICS)
  for(int i:cells[celly(p.y)*NX+cellx(p.x)]){
   const auto&s=shapes[i];const auto*r=s.row.v;
   if(s.type!=0){if(shapeHit(s,p))return i;continue;}
   if(r[6]<=0||p.x<r[4]-r[6]||p.x>r[4]+r[6]||p.y<r[5]-r[6]||p.y>r[5]+r[6])continue;
   float dx=float(p.x)-float(r[4]),dy=float(p.y)-float(r[5]),a=float(r[6]);
   if(dx*dx+dy*dy<=a*a)return i;
  }
  return -1;
#else
  return hit(p);
#endif
 }
 // 规划用的站位误差验收，与真实自机碰撞分开。中心和八个固定偏移均需安全。
 int guardedHit(Point p,double margin,int maximumId=std::numeric_limits<int>::max(),const std::vector<Row>* warnings=nullptr,bool physicalOnly=false,const Point* previous=nullptr)const{
  int h=hit(p,maximumId,warnings,physicalOnly,previous);if(h>=0||margin<=0)return h;
  for(int dx=-1;dx<=1;++dx)for(int dy=-1;dy<=1;++dy)if(dx||dy){Point old=previous?Point{previous->x+dx*margin,previous->y+dy*margin}:p;h=hit({p.x+dx*margin,p.y+dy*margin},maximumId,warnings,physicalOnly,previous?&old:nullptr);if(h>=0)return h;}
  return -1;
 }
 // 经过自机的一条直线上，包含当前点的连续自由截面。单侧有一颗近弹
 // 不等于整条通道很窄；两侧的可用距离须相加，不能用最近弹距离替代。
 // 普通圆/椭圆/矩形沿射线解析求交，仍按同一九点站位容错检查。
 // 光柱锥端与其他复杂形状只在择位尺度中用保守外框，正式路径判定不变。
 std::array<double,2> freeSpan(Point p,Point direction,double margin,double cap=24)const{
  double norm=std::hypot(direction.x,direction.y);if(norm<1e-12)return {0,0};
  direction.x/=norm;direction.y/=norm;double left=cap,right=cap,boardLeft=cap,boardRight=cap;
  auto clip=[&](double q,double d,double lo,double hi){if(std::abs(d)<1e-12)return;
   double a=(lo-q)/d,b=(hi-q)/d;if(a>b)std::swap(a,b);
   boardLeft=std::min(boardLeft,std::max(0.,-a));boardRight=std::min(boardRight,std::max(0.,b));};
  clip(p.x,direction.x,-184,184);clip(p.y,direction.y,-208,playerMotion.top);
  auto consume=[&](double lo,double hi){
   lo=std::max(lo,-boardLeft);hi=std::min(hi,boardRight);
   if(lo>hi||hi< -left||lo>right)return;
   if(lo<=0&&hi>=0)left=right=0;
   else if(lo>0)right=std::min(right,lo);else left=std::min(left,-hi);
  };
  if(roomSeen.size()!=shapes.size())roomSeen.resize(shapes.size(),0);
  if(++roomEpoch==0){std::fill(roomSeen.begin(),roomSeen.end(),0);++roomEpoch;}
  for(int yy=celly(p.y-cap);yy<=celly(p.y+cap);++yy)for(int xx=cellx(p.x-cap);xx<=cellx(p.x+cap);++xx)
   for(int i:cells[yy*NX+xx]){if(roomSeen[i]==roomEpoch)continue;roomSeen[i]=roomEpoch;
    const auto&s=shapes[i];const auto*r=s.row.v;if(s.id<0||(s.type==9&&masked(s.id,p.x,p.y)))continue;
    if(((s.type==0||s.type==5)&&r[6]<=0)||((s.type==1||s.type==8)&&(r[6]<=0||r[7]<=0))||
       (s.type==2&&(r[6]<0||r[7]<0)))continue;
    // 足够覆盖九个偏移中心的轴对齐矩形，其并集恰为这个扩展矩形。
    // 原版普通弹的常用路径只需一次求交；小于偏移间隔或旋转形状仍逐个求交。
    bool axis=(s.type==2&&r[17]==4)||((s.type==2||s.type==11)&&std::abs(s.si)<1e-12);
    bool uncertain=preferenceFromPrediction&&s.type<=2&&r[12]==0&&std::hypot(r[18],r[19])>0;
    if((axis||uncertain)&&r[6]>=margin*.5&&(s.type==0?r[6]:r[7])>=margin*.5){
     double lo=-1e99,hi=1e99;
     auto slab=[&](double q,double d,double a){if(std::abs(d)<1e-12){if(std::abs(q)>a)lo=1,hi=0;return;}
      double u=(-a-q)/d,v=(a-q)/d;if(u>v)std::swap(u,v);lo=std::max(lo,u);hi=std::min(hi,v);};
     double ex=uncertain?r[18]:0,ey=uncertain?r[19]:0;
     double x=p.x-r[4],y=p.y-r[5],u=direction.x,v=direction.y;
     double guard=margin;
     if(!axis){double a=x*s.co+y*s.si,b=-x*s.si+y*s.co,du=u*s.co+v*s.si,dv=-u*s.si+v*s.co;
      double dx=ex*s.co+ey*s.si,dy=-ex*s.si+ey*s.co;x=a;y=b;u=du;v=dv;ex=dx;ey=dy;guard*=std::abs(s.co)+std::abs(s.si);}
     double a=r[6]+guard,b=(s.type==0?r[6]:r[7])+guard;
     // 矩形与对称速度线段的Minkowski和：第三条法向约束保留平行通道。
     slab(x,u,a+std::abs(ex));slab(y,v,b+std::abs(ey));
     if(uncertain)slab(x*ey-y*ex,u*ey-v*ex,std::abs(ey)*a+std::abs(ex)*b);
     consume(lo,hi);continue;
    }
    for(int oy=-1;oy<=1;++oy)for(int ox=-1;ox<=1;++ox){
     if(margin<=0&&(ox||oy))continue;
     double x=p.x+ox*margin-r[4],y=p.y+oy*margin-r[5],lo=-1e99,hi=1e99;
     auto slab=[&](double q,double d,double a,double b){if(std::abs(d)<1e-12){if(q<a||q>b)lo=1,hi=0;return;}
      double u=(a-q)/d,v=(b-q)/d;if(u>v)std::swap(u,v);lo=std::max(lo,u);hi=std::min(hi,v);};
     auto ellipse=[&](double x,double y,double dx,double dy,double a,double b){
      if(a<=0||b<=0){lo=1;hi=0;return;}
      x/=a;y/=b;dx/=a;dy/=b;double A=dx*dx+dy*dy,B=x*dx+y*dy,C=x*x+y*y-1,D=B*B-A*C;
      if(A<1e-20||D<0){lo=1;hi=0;return;}double root=std::sqrt(std::max(0.,D));
      lo=std::max(lo,(-B-root)/A);hi=std::min(hi,(-B+root)/A);
     };
     double u=x*s.co+y*s.si,v=-x*s.si+y*s.co;
     double du=direction.x*s.co+direction.y*s.si,dv=-direction.x*s.si+direction.y*s.co;
     if(s.type==0||s.type==5)ellipse(x,y,direction.x,direction.y,r[6],r[6]);
     else if(s.type==1){ellipse(u,v,du,dv,r[6],r[7]);if(r[17]==3)ellipse(x,y,direction.x,direction.y,r[6],r[7]);}
     else if(s.type==2||s.type==11){
      if(s.type==2&&r[17]==4){u=x;v=y;du=direction.x;dv=direction.y;}
      slab(u,du,-std::abs(r[6]),std::abs(r[6]));slab(v,dv,-std::abs(r[7]),std::abs(r[7]));
      if(s.type==2&&r[17]==3){slab(x,direction.x,-r[6],r[6]);slab(y,direction.y,-r[7],r[7]);}
     }else if(s.type==3||s.type==12){
      double end=s.type==3?std::max({0.,r[6],r[6]+r[7],r[6]+r[7]+r[14]}):std::abs(r[6])+std::abs(r[7])+std::abs(r[14]);
      double width=s.type==3?std::max(0.,r[15])*.5:std::max(std::abs(r[15]),std::abs(r[16]));
      slab(u,du,0,end);slab(v,dv,-width,width);
     }else {slab(p.x+ox*margin,direction.x,s.x0,s.x1);slab(p.y+oy*margin,direction.y,s.y0,s.y1);}
     // 到达板边后，向外的输入会被限位，并不是一次致死操作误差。
     // 只用场内可到达的攻击截断区间；场外弹体不缩小这项输入余量。
     consume(lo,hi);
    }
   }
  return {left,right};
 }
 double operatingRoom(Point p,double cap=32)const{
  double room=cap;if(roomSeen.size()!=shapes.size())roomSeen.resize(shapes.size(),0);
  if(++roomEpoch==0){std::fill(roomSeen.begin(),roomSeen.end(),0);++roomEpoch;}
  for(int yy=celly(p.y-cap);yy<=celly(p.y+cap);++yy)for(int xx=cellx(p.x-cap);xx<=cellx(p.x+cap);++xx)
   for(int i:cells[yy*NX+xx]){if(roomSeen[i]==roomEpoch)continue;roomSeen[i]=roomEpoch;const auto&s=shapes[i];const auto*r=s.row.v;
    double dx=p.x-r[4],dy=p.y-r[5],distance;
    if(s.type==3)distance=s.straightLaserRoom(p);
    else if((s.type==0||s.type==5)&&r[6]>0)distance=std::hypot(dx,dy)-r[6];
    else if((s.type==2||s.type==11)&&r[6]>=0&&r[7]>=0&&r[17]!=3){
     double u=r[17]==4?dx:dx*s.co+dy*s.si,v=r[17]==4?dy:-dx*s.si+dy*s.co;
     distance=std::hypot(std::max(0.,std::abs(u)-r[6]),std::max(0.,std::abs(v)-r[7]));
    }else distance=std::hypot(std::max({s.x0-p.x,p.x-s.x1,0.}),std::max({s.y0-p.y,p.y-s.y1,0.}));
    room=std::min(room,std::max(0.,distance));
   }
  return room;
 }
 bool verticalBand(Point p,double margin,double ceiling,double&lo,double&hi)const{
  if(p.y< -208||p.y>ceiling||guardedHit(p,margin)>=0)return false;
  lo=hi=p.y;
  for(int sign:{-1,1}){double y=p.y,bound=sign<0? -208:ceiling;
   while(sign*(bound-y)>0){double next=y+sign*std::min(1.,std::abs(bound-y));
    if(guardedHit({p.x,next},margin)>=0)break;y=next;}
   if(sign<0)lo=y;else hi=y;
  }
  return true;
 }
 double clearance(Point p,double limit=1e99)const{
  double best=limit;
  auto check=[&](const Shape&s){if(s.id<0||(s.type==9&&masked(s.id,p.x,p.y)))return;
   const auto*v=s.row.v;double d;
   if(s.type==3)d=s.straightLaserRoom(p);
   else if(s.type==0||s.type==5)d=std::max(0.,std::hypot(p.x-v[4],p.y-v[5])-std::abs(v[6]));
   else if(s.type==2){
    double dx=p.x-v[4],dy=p.y-v[5],x=std::abs(dx*s.co+dy*s.si),y=std::abs(-dx*s.si+dy*s.co);
    d=std::hypot(std::max(0.,x-std::abs(v[6])),std::max(0.,y-std::abs(v[7])));
   }else if(s.type==4)d=std::max(0.,seg(p.x,p.y,v[4],v[5],v[6],v[7])-std::abs(v[14]));
   else d=std::hypot(std::max({0.,s.x0-p.x,p.x-s.x1}),std::max({0.,s.y0-p.y,p.y-s.y1}));
   best=std::min(best,d);
  };
  if(limit<1e90)for(int y=celly(p.y-limit);y<=celly(p.y+limit);++y)
   for(int x=cellx(p.x-limit);x<=cellx(p.x+limit);++x)for(int i:cells[y*NX+x])check(shapes[i]);
  else for(const auto&s:shapes)check(s);
  return best;
 }
};
struct Capture {
 std::vector<Row> rows;std::vector<size_t> starts;
 std::vector<std::vector<Row>> barriers;
 mutable std::map<int,Frame> cache;int level;int immune=0;double margin=0;
 bool preferenceFromPrediction=false;
 Capture(int l):level(l){}
 Capture(const std::string& path,int l):level(l){
  gzFile f=gzopen(path.c_str(),"rb");if(!f)throw std::runtime_error("无法读取 "+path);
  struct DiskRow{float v[20];};gzbuffer(f,1<<20);std::vector<DiskRow> chunk(16384);
  while(true){int n=gzread(f,chunk.data(),int(chunk.size()*sizeof(DiskRow)));if(n<0)throw std::runtime_error("gzip读取失败");if(!n)break;
   if(n%sizeof(DiskRow))throw std::runtime_error("不完整几何行");
   for(size_t i=0;i<n/sizeof(DiskRow);++i){Row r;std::copy(chunk[i].v,chunk[i].v+20,r.v);rows.push_back(r);}}
  gzclose(f);int last=-1;
  for(size_t i=0;i<rows.size();++i){int t=int(rows[i].v[0]);if(t<last)throw std::runtime_error("帧乱序");while(last<t){starts.push_back(i);++last;}}
  starts.push_back(rows.size());
 }
 int count()const{return int(starts.size())-1;}
 const Frame& frame(int t)const{
  auto it=cache.find(t);if(it!=cache.end())return it->second;
  if(cache.size()>420){auto p=cache.begin();if(p->first<t-200)cache.erase(p);else cache.erase(std::prev(cache.end()));}
  auto &f=cache[t];f.preferenceFromPrediction=preferenceFromPrediction;for(size_t i=starts[t];i<starts[t+1];++i)f.add(rows[i],level);
  if(t<int(barriers.size()))for(const auto&r:barriers[t])f.add(r,level);
  return f;
 }
 int life(Point p,int t,int n)const {
  // a=0的当前速度投影。15/60/120帧只表示预测时间档位，实际运动每3帧更新。
  return nominalLife(p,t,n);
 }
 int nominalLife(Point p,int t,int n)const{
  n=std::min(n,count()-t);for(int k=0;k<n;++k)if(t+k>=immune&&frame(t+k).guardedHit(p,margin)>=0)return k;return n;
 }
 // 保守早筛：忽略遮罩只会提前报危险，不能把危险点误判为安全。
 // 无须为安全站位把全场每颗远处弹复制进120套空间索引。
 int unmaskedLife(Point p,int n)const{
  n=std::min(n,count());
  for(int k=0;k<n&&k<int(barriers.size());++k)if(k>=immune)for(const auto&r:barriers[k]){
   if(r.v[11]!=1)continue;
   Shape s(r);bool hit=s.hit(p.x,p.y);
   for(int dx=-1;dx<=1;++dx)for(int dy=-1;dy<=1;++dy)if(dx||dy)if(s.hit(p.x+dx*margin,p.y+dy*margin))hit=true;
   if(hit)n=k;}
  for(int k=0;k<n;++k)if(k>=immune)for(size_t j=starts[k];j<starts[k+1];++j){const auto&r=rows[j];const double*v=r.v;
   if(v[11]!=1||v[12]>=3||(level==29&&v[12]==2&&v[9]==6))continue;
   int type=int(v[3]);double bx=std::abs(v[6])+std::abs(v[7]),by=bx;
   if(type==0||type==5)bx=by=std::abs(v[6]);
   else if(type==3||type==12)bx=by=bx+std::abs(v[14])+std::abs(v[15])+std::abs(v[16]);
   else if(type==4){bx=std::abs(v[6]-v[4])+std::abs(v[14]);by=std::abs(v[7]-v[5])+std::abs(v[14]);}
   else if(type==6){bx+=std::abs(v[4]-v[18]);by+=std::abs(v[5]-v[19]);}
   else if(type==9)bx=by=(std::abs(v[6])+std::abs(v[7])+std::abs(v[14])+std::abs(v[15]))*v[17];
   else if(type==13){bx=std::abs(v[6]*v[14]*48);by=std::abs(v[7]*v[14]*48);}
   else if(type==14)bx=by=std::abs(v[7]);
   bx=std::nextafter(float(bx),std::numeric_limits<float>::infinity());by=std::nextafter(float(by),std::numeric_limits<float>::infinity());
   if(std::abs(p.x-v[4])>bx+margin||std::abs(p.y-v[5])>by+margin)continue;
   if(type==9){if(frame(k).guardedHit(p,margin)>=0)return k;continue;}
   Shape s(r);if(s.hit(p.x,p.y))return k;
   if(margin>0)for(int dx=-1;dx<=1;++dx)for(int dy=-1;dy<=1;++dy)if(dx||dy)if(s.hit(p.x+dx*margin,p.y+dy*margin))return k;
  }return n;
 }
 bool path(Point p,Point q,int t,int n,bool permitWallCross=true)const{
  if(t+n>=count())return false;
  for(int k=1;k<=n;++k){double f=double(k)/std::max(1,n),before=double(k-1)/std::max(1,n);Point old{p.x+(q.x-p.x)*before,p.y+(q.y-p.y)*before};if(t+k>=immune&&frame(t+k).guardedHit({p.x+(q.x-p.x)*f,p.y+(q.y-p.y)*f},margin,std::numeric_limits<int>::max(),nullptr,permitWallCross,&old)>=0)return false;}return true;
 }
 bool inputPath(Point p,const std::vector<Point>&path,int t,bool permitWallCross=true,double clearance=-1)const{
  if(t+int(path.size())>=count())return false;
  double guard=clearance<0?margin:clearance;
  for(size_t i=0;i<path.size();++i){int at=t+int(i)+1;Point q=path[i];
   if(!playerMotion.legal(p,q)||at>=immune&&frame(at).guardedHit(q,guard,std::numeric_limits<int>::max(),nullptr,permitWallCross,&p)>=0)return false;
   p=q;
  }return true;
 }
};
bool inside(Point p){return p.x>=-184&&p.x<=184&&p.y>=-208&&p.y<=playerMotion.top;}
double length(Point p,Point q){return std::hypot(p.x-q.x,p.y-q.y);}
// 当前站位可直接展开的二维区域。一个格子只有在它与自机之间的整片
// 横纵偏移组合都自由时才计入；穿过窄口、绕过障碍才到的空地不能借给口内。
// 不是到某个落点的距离，也不以通道截面代替面积。全局连通区仍用于区域身份。
// 20×20观察窗可向任意一侧展开，不要求自机居中；单侧弹墙不会凭空制造费用。
constexpr int roomSide=41,roomCenter=20;
using RoomRows=std::array<uint64_t,roomSide>;
double directRoomArea(const RoomRows&free){
 constexpr uint64_t rowMask=(uint64_t(1)<<roomSide)-1,centerBit=uint64_t(1)<<roomCenter;
 if(!(free[roomCenter]&centerBit))return 0;
 RoomRows usable{};
 for(int sign:{-1,1}){uint64_t common=rowMask;
  for(int y=roomCenter;y>=0&&y<roomSide;y+=sign){
   common&=free[y];if(!(common&centerBit))break;
   uint64_t leftBlocked=(~common)&(centerBit-1);
   uint64_t rightBlocked=(~common)&rowMask&~((centerBit<<1)-1);
   int left=leftBlocked?64-__builtin_clzll(leftBlocked):0;
   int right=rightBlocked?__builtin_ctzll(rightBlocked):roomSide;
   usable[y]=((uint64_t(1)<<right)-1)&(~uint64_t(0)<<left);
  }
 }
 int best=0;
 for(int oy:{10,0,19})for(int ox:{10,0,19}){
  uint64_t window=((uint64_t(1)<<20)-1)<<(roomCenter-ox);int area=0;
  for(int y=roomCenter-oy;y<roomCenter-oy+20;++y)area+=__builtin_popcountll(usable[y]&window);
  best=std::max(best,area);if(best==400)return best;
 }
 return best;
}
template<class Free> double usableRoomArea(int w,int h,int center,Free free){
 if(center<0||!free(center))return 0;RoomRows rows{};
 for(int y=0;y<roomSide;++y)for(int x=0;x<roomSide;++x){
  int xx=center%w+x-roomCenter,yy=center/w+y-roomCenter;
  if(xx>=0&&xx<w&&yy>=0&&yy<h&&free(yy*w+xx))rows[y]|=uint64_t(1)<<x;
 }
 return directRoomArea(rows);
}

// 每个格子记录未来哪些帧会被当前已见弹体占据。候选是时间窗口内的
// 二维自由区。区域图的节点带有效时间窗；坐标只用于生成通道内的输入。
struct SafetyRegions {
 static constexpr double step=1;
 struct Bits {uint64_t lo=0,hi=0;};
 struct Region {int size=0,left=0,right=0,bottom=0,top=0;};
 struct Map {int begin=0,end=0;std::vector<int> labels;std::vector<Region> regions;};
 double x0,y0;int w,h,sourceCell=-1;std::vector<Bits> occupied;
 mutable std::map<int,std::vector<int>> roomSums;
 mutable std::unordered_map<uint64_t,double> roomAreas;
 mutable std::unordered_map<int,double> permanentRooms;
 mutable std::array<std::vector<uint64_t>,121> timeRows;
 static uint64_t range(int a,int b){return a>=b?0:(~uint64_t(0)<<a)&(b>=64?~uint64_t(0):(uint64_t(1)<<b)-1);}
 bool blocked(int i,int begin,int end)const{
  return (occupied[i].lo&range(std::min(64,begin),std::min(64,end)))||
         (occupied[i].hi&range(std::max(0,begin-64),std::max(0,end-64)));
 }
 SafetyRegions(const Capture&c,Point origin){
  const double rasterMargin=c.margin+.5;
  x0=origin.x+std::ceil(-184-origin.x);y0=origin.y+std::ceil(-208-origin.y);
  w=int(std::floor(184-x0))+1;h=int(std::floor(playerMotion.top-y0))+1;occupied.resize(w*h);sourceCell=index(origin);
  for(int t=c.immune;t<std::min(121,c.count());++t){const auto&f=c.frame(t);
   for(const auto&s:f.shapes){
    // 拟合环壳只维护通道身份；它不能把真实弹体之间的开口填成致死障碍。
    if(s.id<0&&s.type==14)continue;
    if(s.type==2&&(s.row.v[6]<0||s.row.v[7]<0))continue;
    double ex=f.preferenceFromPrediction&&s.type<=2&&s.row.v[12]==0?std::abs(s.row.v[18]):0;
    double ey=f.preferenceFromPrediction&&s.type<=2&&s.row.v[12]==0?std::abs(s.row.v[19]):0;
    int xl=std::max(0,int(std::ceil(s.x0-rasterMargin-ex-x0))),xr=std::min(w-1,int(std::floor(s.x1+rasterMargin+ex-x0)));
    int yl=std::max(0,int(std::ceil(s.y0-rasterMargin-ey-y0))),yr=std::min(h-1,int(std::floor(s.y1+rasterMargin+ey-y0)));
    for(int y=yl;y<=yr;++y)for(int x=xl;x<=xr;++x){Point q{x0+x,y0+y};bool hit=false;
     // 模糊方向只影响预测区域，不改变真实碰撞。a始终为0。
     // 矩形在自身坐标中解析求梯形扫掠，不沿误差段采样几十次。
     // 半像素单元和站位余量都保守投影到形状轴；真实判定仍保持原公式。
     if(s.type==2){double lo=-1,hi=1;
      auto slab=[&](double p,double d,double half){if(std::abs(d)<1e-12){if(std::abs(p)>half)lo=1,hi=0;return;}
       double a=(-half-p)/d,b=(half-p)/d;if(a>b)std::swap(a,b);lo=std::max(lo,a);hi=std::min(hi,b);};
      double dx=q.x-s.row.v[4],dy=q.y-s.row.v[5],ux=f.preferenceFromPrediction&&s.row.v[12]==0?s.row.v[18]:0,uy=f.preferenceFromPrediction&&s.row.v[12]==0?s.row.v[19]:0;
      if(s.row.v[17]!=4){double pad=rasterMargin*(std::abs(s.co)+std::abs(s.si))+1e-5;
       slab(dx*s.co+dy*s.si,ux*s.co+uy*s.si,s.row.v[6]+pad);
       slab(-dx*s.si+dy*s.co,-ux*s.si+uy*s.co,s.row.v[7]+pad);}
      if(s.row.v[17]==3||s.row.v[17]==4){slab(dx,ux,s.row.v[6]+rasterMargin);slab(dy,uy,s.row.v[7]+rasterMargin);}
      hit=lo<=hi;
     }else{int n=int(std::ceil(std::max(ex,ey)*2));
      for(int k=-n;k<=n&&!hit;++k){double a=n?double(k)/n:0;
       hit=f.guardedShapeHit(s,{q.x-a*(s.type<=2?s.row.v[18]:0),q.y-a*(s.type<=2?s.row.v[19]:0)},rasterMargin);}
     }
     if(hit){auto&b=occupied[y*w+x];if(t<64)b.lo|=uint64_t(1)<<t;else b.hi|=uint64_t(1)<<(t-64);}
    }
   }
  }
 }
 const std::vector<uint64_t>&rowOccupancy(int t)const{
  auto&rows=timeRows.at(t);if(!rows.empty())return rows;int words=(w+63)/64;rows.assign(h*words,0);
  // 同一份不可变预测按时间转置一次；局部面积随后只取位图片段。
  for(int y=0;y<h;++y)for(int x=0;x<w;++x)if(blocked(y*w+x,t,t+1))rows[y*words+x/64]|=uint64_t(1)<<(x%64);
  return rows;
 }
 int index(Point p)const{int x=int(std::round(p.x-x0)),y=int(std::round(p.y-y0));return x<0||x>=w||y<0||y>=h?-1:y*w+x;}
 double roomWindow(Point p,int begin,bool exact,int span)const{
  int i=index(p),end=std::min(121,begin+span);if(i<0||blocked(i,begin,end))return 0;
  if(exact){auto known=permanentRooms.find(i);
   if(known==permanentRooms.end())known=permanentRooms.emplace(i,usableRoomArea(w,h,i,[&](int j){return !(occupied[j].lo||occupied[j].hi);})).first;
   if(known->second==400)return 400;
  }
  if(exact){uint64_t key=(uint64_t(span)<<56)|(uint64_t(begin)<<32)|uint32_t(i);auto found=roomAreas.find(key);if(found!=roomAreas.end())return found->second;
   return roomAreas[key]=usableRoomArea(w,h,i,[&](int j){return !blocked(j,begin,end);});}
  int cacheKey=begin*128+span;auto found=roomSums.find(cacheKey);
  if(found==roomSums.end()){std::vector<int> sums((w+1)*(h+1));
   for(int y=0;y<h;++y)for(int x=0;x<w;++x)sums[(y+1)*(w+1)+x+1]=int(!blocked(y*w+x,begin,end))+sums[y*(w+1)+x+1]+sums[(y+1)*(w+1)+x]-sums[y*(w+1)+x];
   found=roomSums.emplace(cacheKey,std::move(sums)).first;
  }
  // 搜索时用面积上界给代价下界；正式比较再洪泛检查连通性。
  const auto&sums=found->second;double area=0;
  for(int oy:{10,0,19})for(int ox:{10,0,19}){int x=std::clamp(i%w-ox,0,w-20),y=std::clamp(i/w-oy,0,h-20);
   area=std::max(area,double(sums[(y+20)*(w+1)+x+20]-sums[y*(w+1)+x+20]-sums[(y+20)*(w+1)+x]+sums[y*(w+1)+x]));}
  return area;
 }
 double room15(Point p,int begin,bool exact)const{return roomWindow(p,begin,exact,15);}
 double roomNow(Point p,int begin,bool exact)const{return roomWindow(p,begin,exact,1);}
 Map map(int begin,int end)const{
  Map m{begin,end,std::vector<int>(w*h,-1),{}};std::vector<int> queue;
  for(int i=0;i<w*h;++i){if(m.labels[i]>=0||blocked(i,begin,end))continue;
   int id=int(m.regions.size());Region r{0,i%w,i%w,i/w,i/w};queue.clear();queue.push_back(i);m.labels[i]=id;
   for(size_t at=0;at<queue.size();++at){int j=queue[at],x=j%w,y=j/w;++r.size;
    r.left=std::min(r.left,x);r.right=std::max(r.right,x);r.bottom=std::min(r.bottom,y);r.top=std::max(r.top,y);
    for(int dy=-1;dy<=1;++dy)for(int dx=-1;dx<=1;++dx){if(!dx&&!dy)continue;int xx=x+dx,yy=y+dy,k=yy*w+xx;
     if(xx<0||xx>=w||yy<0||yy>=h||m.labels[k]>=0||blocked(k,begin,end))continue;
     if(dx&&dy&&(blocked(y*w+xx,begin,end)||blocked(yy*w+x,begin,end)))continue;
     m.labels[k]=id;queue.push_back(k);
    }
   }m.regions.push_back(r);
  }return m;
 }
 // 20×20邻域内属于同一候选区域、从当前位置直接可用的面积。
 // 实际路径每一帧的等待、移动都累计同一种面积代价。
 double correctionArea(const Map&m,int id,Point p,int arrive=-1)const{
  return usableRoomArea(w,h,index(p),[&](int i){return m.labels[i]==id&&(arrive<0||!blocked(i,arrive,m.end));});
 }
 std::vector<double> distanceTo(const Map&m,int id,bool includeArea=false,double*maximumArea=nullptr)const{
  // 到整片区域的距离场；不存在指定中心点或离散落点枚举。
  std::vector<double>d(w*h,1e6);
  std::vector<int> prefix;
  if(includeArea){prefix.resize((w+1)*(h+1));for(int y=0;y<h;++y)for(int x=0;x<w;++x)
   prefix[(y+1)*(w+1)+x+1]=int(m.labels[y*w+x]==id)+prefix[(y+1)*(w+1)+x]+prefix[y*(w+1)+x+1]-prefix[y*(w+1)+x];}
  for(int i=0;i<w*h;++i)if(m.labels[i]==id){d[i]=0;if(includeArea){
    double area=0;for(int oy:{10,0,19})for(int ox:{10,0,19}){int x=std::clamp(i%w-ox,0,w-20),y=std::clamp(i/w-oy,0,h-20);
     area=std::max(area,double(prefix[(y+20)*(w+1)+x+20]-prefix[y*(w+1)+x+20]-prefix[(y+20)*(w+1)+x]+prefix[y*(w+1)+x]));}
    if(maximumArea)*maximumArea=std::max(*maximumArea,area);
    d[i]=60*sq(std::max(0.,400/std::max(1.,area)-1));}}
  for(int y=0;y<h;++y)for(int x=0;x<w;++x){int i=y*w+x;if(x)d[i]=std::min(d[i],d[i-1]+1);if(y)d[i]=std::min(d[i],d[i-w]+1);
   if(x&&y)d[i]=std::min(d[i],d[i-w-1]+std::sqrt(2.));if(x+1<w&&y)d[i]=std::min(d[i],d[i-w+1]+std::sqrt(2.));}
  for(int y=h-1;y>=0;--y)for(int x=w-1;x>=0;--x){int i=y*w+x;if(x+1<w)d[i]=std::min(d[i],d[i+1]+1);if(y+1<h)d[i]=std::min(d[i],d[i+w]+1);
   if(x+1<w&&y+1<h)d[i]=std::min(d[i],d[i+w+1]+std::sqrt(2.));if(x&&y+1<h)d[i]=std::min(d[i],d[i+w-1]+std::sqrt(2.));}
  return d;
 }
};

// 整条通道先取得有效时间窗。认证对象是空间矩形与时间区间的笛卡尔积，
// 不对已认证的路线再逐帧调用弹体判定。矩形覆盖该输入块的执行位置。
struct RegionCorridors {
 struct Rect {int left,right,bottom,top;};
 struct Part {Rect rect;SafetyRegions::Bits occupied;int first,last;};
 const SafetyRegions&atlas;std::vector<Part> parts;std::vector<Point> positions;int duration=0;bool legal=true;
 static bool blocked(SafetyRegions::Bits bits,int begin,int end){
  if(begin<0||end>121)return true;
  return (bits.lo&SafetyRegions::range(std::min(64,begin),std::min(64,end)))||
         (bits.hi&SafetyRegions::range(std::max(0,begin-64),std::max(0,end-64)));
 }
 static SafetyRegions::Bits occupancy(const SafetyRegions&a,Rect r){
  SafetyRegions::Bits result;
  for(int y=r.bottom;y<=r.top;++y)for(int x=r.left;x<=r.right;++x){const auto&v=a.occupied[y*a.w+x];result.lo|=v.lo;result.hi|=v.hi;}
  return result;
 }
 static Rect bounds(const SafetyRegions&a,Point p,Point q){
  int i=a.index(p),j=a.index(q);
  return {std::min(i%a.w,j%a.w),std::max(i%a.w,j%a.w),std::min(i/a.w,j/a.w),std::max(i/a.w,j/a.w)};
 }
 RegionCorridors(const SafetyRegions&a,Point p,const std::vector<Point>&path):atlas(a),positions(path),duration(path.size()){
  int first=0,previous=-1;Point start=path.empty()?p:path.front(),before=p;
  auto flush=[&](int end){auto rect=bounds(a,start,before);parts.push_back({rect,occupancy(a,rect),first+1,end+1});first=end;start=end<int(path.size())?path[end]:before;};
  for(int t=0;t<int(path.size());++t){Point q=path[t];int key=playerMotion.keys(before,q);
   if(key<0||a.index(q)<0||!inside(q)){legal=false;return;}
   // 一段直通道最长约12像素；对角长路拆成相接通道，避免用大包围框堵掉弯道。
   if(t>first&&(key!=previous||length(start,q)>12)){flush(t);}
   previous=key;before=q;
  }
  if(first<int(path.size()))flush(path.size());
 }
 bool certify(int first,int last,int departure)const{
  auto rect=bounds(atlas,positions[first],positions[last-1]);
  if(!blocked(occupancy(atlas,rect),departure+first+1,departure+last+1))return true;
  if(last-first<=1)return false;
  // 只有整段时间窗被障碍截断时才按时间事件细分通道；自由通道直接复用认证。
  // 查询仍是区域占用位图，不重新构造子弹或调用真实判定。
  int middle=(first+last)/2;return certify(first,middle,departure)&&certify(middle,last,departure);
 }
 bool valid(int departure=0)const{
  if(!legal)return false;
  for(const auto&p:parts)if(blocked(p.occupied,departure+p.first,departure+p.last)&&!certify(p.first-1,p.last-1,departure))return false;
  return true;
 }
 int firstInvalidPart(int first,int last)const{
  if(first>=last||certify(first,last,0))return -1;
  if(last-first==1)return first+1;
  int middle=(first+last)/2,early=firstInvalidPart(first,middle);return early<0?firstInvalidPart(middle,last):early;
 }
 int firstInvalid(int first,int last)const{
  // 每段直通道分别定位失效时刻，不能用折返路线的两个端点包住中途区域。
  for(const auto&p:parts){int begin=std::max(first,p.first-1),end=std::min(last,p.last-1);
   int invalid=firstInvalidPart(begin,end);if(invalid>=0)return invalid;}
  return -1;
 }
 std::vector<std::pair<int,int>> windows(int first,int last)const{
  std::vector<std::pair<int,int>> out;if(!legal)return out;int begin=-1;
  for(int d=first;d<=last+1;++d){bool free=d<=last&&valid(d);
   if(free&&begin<0)begin=d;
   if(!free&&begin>=0){out.push_back({begin,d});begin=-1;}
  }return out;
 }
};
// 空间分块是有面积的区域，节点为“整片矩形＋一段连续安全时间”。
// 只在被弹体扫过的分块内细分；空旷处保留大块，不枚举候选落点。
struct SafeIntervalRegions {
 struct Region {RegionCorridors::Rect rect;SafetyRegions::Bits occupied;std::vector<std::pair<int,int>> windows;std::vector<int> adjacent;mutable std::vector<int> connections;mutable bool connectionsReady=false;};
 const SafetyRegions&atlas;std::vector<Region> regions;std::vector<int> owner;int entryCell,entryTime;
 explicit SafeIntervalRegions(const SafetyRegions&a,int entry=-1,int time=0):atlas(a),owner(a.w*a.h,-1),entryCell(entry<0?a.sourceCell:entry),entryTime(time){
  for(int y=0;y<a.h;y+=8)for(int x=0;x<a.w;x+=8)split({x,std::min(x+7,a.w-1),y,std::min(y+7,a.h-1)});
  for(int y=0;y<a.h;++y)for(int x=0;x<a.w;++x){int id=owner[y*a.w+x];
   for(auto d:std::array<std::pair<int,int>,4>{{{1,0},{0,1},{1,1},{-1,1}}}){int xx=x+d.first,yy=y+d.second;
    if(xx<0||xx>=a.w||yy>=a.h)continue;int j=owner[yy*a.w+xx];
    if(id!=j){regions[id].adjacent.push_back(j);regions[j].adjacent.push_back(id);}}
  }
  for(auto&r:regions){std::sort(r.adjacent.begin(),r.adjacent.end());r.adjacent.erase(std::unique(r.adjacent.begin(),r.adjacent.end()),r.adjacent.end());}

 }
 void split(RegionCorridors::Rect r){
  auto bits=RegionCorridors::occupancy(atlas,r);bool varying=bits.lo||bits.hi,hasWindow=!varying,shortWindow=false;int run=0;
  if(varying)for(int t=0;t<=121;++t){if(t<=120&&!RegionCorridors::blocked(bits,t,t+1)){++run;continue;}
   if(run){hasWindow=true;shortWindow=shortWindow||run<15;}run=0;}
  bool entry=entryCell>=0&&entryCell%atlas.w>=r.left&&entryCell%atlas.w<=r.right&&entryCell/atlas.w>=r.bottom&&entryCell/atlas.w<=r.top;
  bool partialEntry=entry&&!atlas.blocked(entryCell,entryTime,entryTime+1)&&RegionCorridors::blocked(bits,entryTime,entryTime+1);
  bool nearEntry=entryCell>=0&&entryCell%atlas.w>=r.left-roomCenter&&entryCell%atlas.w<=r.right+roomCenter&&entryCell/atlas.w>=r.bottom-roomCenter&&entryCell/atlas.w<=r.top+roomCenter;
  bool mixed=false;if(nearEntry&&RegionCorridors::blocked(bits,entryTime,entryTime+1))
   for(int y=r.bottom;y<=r.top&&!mixed;++y)for(int x=r.left;x<=r.right;++x)if(!atlas.blocked(y*atlas.w+x,entryTime,entryTime+1)){mixed=true;break;}
  // 只有短命窗口或当前操作邻域内的障碍边界需要继续细分。
  // 当前入口若只是分块一角受阻，则局部细分，不能把真实安全入口一起删掉。
  if(((!hasWindow||shortWindow||mixed)&&(r.right-r.left>=2||r.top-r.bottom>=2))||(partialEntry&&(r.right>r.left||r.top>r.bottom))){
   if(r.right-r.left>=r.top-r.bottom){int m=(r.left+r.right)/2;split({r.left,m,r.bottom,r.top});split({m+1,r.right,r.bottom,r.top});}
   else{int m=(r.bottom+r.top)/2;split({r.left,r.right,r.bottom,m});split({r.left,r.right,m+1,r.top});}return;
  }
  Region item{r,bits,{},{},{}};int start=-1;
  for(int t=0;t<=121;++t){bool free=t<121&&!RegionCorridors::blocked(bits,t,t+1);
   if(free&&start<0)start=t;if(!free&&start>=0){item.windows.push_back({start,t});start=-1;}}
  int id=regions.size();regions.push_back(std::move(item));
  for(int y=r.bottom;y<=r.top;++y)for(int x=r.left;x<=r.right;++x)owner[y*atlas.w+x]=id;
 }
 const std::vector<int>&connectionsFor(int id)const{
  const auto&item=regions[id];if(item.connectionsReady)return item.connections;
  // 图只连接本次搜索实际访问的区域，避免先替整块弹场枚举所有连接。
  auto neighbors=item.adjacent;
  for(int j:item.adjacent)for(int k:regions[j].adjacent){neighbors.push_back(k);for(int n:regions[k].adjacent)neighbors.push_back(n);}
  std::sort(neighbors.begin(),neighbors.end());neighbors.erase(std::unique(neighbors.begin(),neighbors.end()),neighbors.end());
  for(int n:neighbors){if(n==id)continue;const auto&a=item.rect;const auto&b=regions[n].rect;
   double dx=std::max({0,a.left-b.right,b.left-a.right}),dy=std::max({0,a.bottom-b.top,b.bottom-a.top});
   if(std::hypot(dx,dy)<=playerMotion.fast*playerMotion.rate+1)item.connections.push_back(n);}
  item.connectionsReady=true;return item.connections;
 }
 int reachableHorizon(int source,int time,int maximum)const{
  if(source<0)return time;
  std::vector<std::vector<int>> earliest(regions.size());
  using Item=std::tuple<int,int,int>;std::priority_queue<Item,std::vector<Item>,std::greater<Item>> pending;
  for(size_t i=0;i<regions.size();++i)earliest[i].assign(regions[i].windows.size(),122);
  for(int w=0;w<int(regions[source].windows.size());++w){auto span=regions[source].windows[w];if(span.first<=time&&time<span.second){earliest[source][w]=time;pending.push({time,source,w});}}
  int end=time;
  while(!pending.empty()){auto [t,id,wi]=pending.top();pending.pop();if(t!=earliest[id][wi])continue;auto from=regions[id].windows[wi];end=std::max(end,from.second-1);if(end>=maximum)return maximum;
   for(int next:connectionsFor(id))for(int w=0;w<int(regions[next].windows.size());++w){auto to=regions[next].windows[w];int arrive=std::max(t+1,to.first);
    // 这里只给可达时间的上界；乐观相邻转移仍无解时，不能强称后面120帧已安全。
    if(arrive>from.second||arrive>=to.second||arrive>=earliest[next][w])continue;earliest[next][w]=arrive;pending.push({arrive,next,w});}
  }return std::min(maximum,end);
 }
 Point projection(int id,Point p)const{
  const auto&r=regions[id].rect;
  // 投影到整片区域内侧，避免把数学边界当成能精确停到的目标点。
  auto project=[](double v,double lo,double hi){if(v>=lo&&v<=hi)return v;double inset=std::min(1.,(hi-lo)*.5);return std::clamp(v,lo+inset,hi-inset);};
  return {project(p.x,atlas.x0+r.left,atlas.x0+r.right),project(p.y,atlas.y0+r.bottom,atlas.y0+r.top)};
 }
 int at(Point p)const{int i=atlas.index(p);return i<0?-1:owner[i];}
};

struct HoldingStrip {
 static constexpr int W=737,H=97;static constexpr double step=.5;
 double y0;int anchorRow;std::vector<unsigned char> free,valid;std::vector<int> freeSum,validSum,labels;
 mutable std::unordered_map<int,std::vector<int>> componentSums;
 HoldingStrip(const Capture& c,double y):y0(std::floor(y/step)*step-24),anchorRow(int(std::round((y-y0)/step))),free(W*H,1),valid(W*H,1){
  for(int j=0;j<H;++j)for(int i=0;i<W;++i)if(!inside({-184+i*step,y0+j*step}))free[j*W+i]=valid[j*W+i]=0;
  for(int k=36;k<c.count();++k){const auto&f=c.frame(k);
   for(const auto&s:f.shapes){if(s.id<0)continue;
    int xl=std::max(0,int(std::ceil((s.x0-c.margin+184)/step))),xr=std::min(W-1,int(std::floor((s.x1+c.margin+184)/step)));
    int yl=std::max(0,int(std::ceil((s.y0-c.margin-y0)/step))),yr=std::min(H-1,int(std::floor((s.y1+c.margin-y0)/step)));
    for(int yy=yl;yy<=yr;++yy)for(int xx=xl;xx<=xr;++xx)if(free[yy*W+xx]&&f.guardedShapeHit(s,{-184+xx*step,y0+yy*step},c.margin))free[yy*W+xx]=0;
   }
  }
  auto sums=[&](const std::vector<unsigned char>&bits){std::vector<int> out(W+1,0);
   for(int i=0;i<W;++i){int n=0;for(int j=0;j<H;++j)n+=bits[j*W+i];out[i+1]=out[i]+n;}return out;};
  freeSum=sums(free);validSum=sums(valid);
  // 后备空间必须与落点连通。墙另一边再宽，也不能加给当前通道。
  labels.assign(W*H,0);int label=0;
  for(int start=0;start<W*H;++start)if(free[start]&&!labels[start]){
   std::vector<int> pending{start};labels[start]=++label;
   for(size_t at=0;at<pending.size();++at){int id=pending[at],x=id%W,y=id/W;
    for(auto d:{std::pair<int,int>{-1,0},{1,0},{0,-1},{0,1}}){int xx=x+d.first,yy=y+d.second;
     if(xx<0||xx>=W||yy<0||yy>=H)continue;int j=yy*W+xx;
     if(free[j]&&!labels[j]){labels[j]=label;pending.push_back(j);}
    }
   }
  }
 }
 double reserve(double x)const{
  int lo=std::max(0,int(std::ceil((x-24+184)/step))),hi=std::min(W,int(std::floor((x+24+184)/step))+1);
  int column=std::clamp(int(std::round((x+184)/step)),0,W-1),label=labels[anchorRow*W+column];
  if(!label)return 0;
  auto found=componentSums.find(label);
  if(found==componentSums.end()){
   std::vector<int> sums(W+1,0);for(int i=0;i<W;++i){int n=0;
    for(int j=0;j<H;++j)n+=labels[j*W+i]==label;sums[i+1]=sums[i]+n;}
   found=componentSums.emplace(label,std::move(sums)).first;
  }
  return double(found->second[hi]-found->second[lo])/std::max(1,validSum[hi]-validSum[lo]);
 }
};
struct Event {int depart,arrive,deadline,life;Point p,q;bool follow;double gap,reading;
 int maximumId=0,closed=-1,delayTolerance=120,warning=-1,pointClosed=-1;std::array<double,4> edges{32,32,32,32};
 std::array<double,2> traversalEdges{32,32};std::vector<Row> warnings;std::vector<int> rings;bool envelopeClosure=false;
 double actualDistance=0,routeWork=0;int movementSamples=0;
 int streamContacts=0,intruderContacts=0;double streamSpan=0;
 int earlyTolerance=0;
 int reactionWait=12,areaEpoch=-1,areaHorizon=0;
 int kind=0,causeId=-1,causePart=-1,visible=-1;bool executed=false;
 double cellX0=0,cellY=0,cellAngle=0,cellCo=1,cellSi=0;int cellW=1,cellH=1,cellLive=0;std::vector<unsigned char> stationaryCell;
 std::vector<unsigned char> areaBaseline,componentMask;int areaBefore=0,maxAreaLost=0,areaLossTick=-1;
 Point cellPoint(int x,int y)const{double u=cellX0+.5*x,v=cellY+.5*y;return {cellCo*u-cellSi*v,cellSi*u+cellCo*v};}
 std::array<int,4> cellBounds(const Shape&s,double margin)const{
  double lo=1e99,hi=-1e99,bottom=1e99,top=-1e99;
  for(double x:{s.x0-margin,s.x1+margin})for(double y:{s.y0-margin,s.y1+margin}){
   double u=cellCo*x+cellSi*y,v=-cellSi*x+cellCo*y;
   lo=std::min(lo,u);hi=std::max(hi,u);bottom=std::min(bottom,v);top=std::max(top,v);
  }
  return {std::max(0,int(std::ceil((lo-cellX0)/.5))),std::min(cellW-1,int(std::floor((hi-cellX0)/.5))),
          std::max(0,int(std::ceil((bottom-cellY)/.5))),std::min(cellH-1,int(std::floor((top-cellY)/.5)))};
 }
 void seedCell(double lo,double hi,double bottom,double top,double angle=0,const std::vector<unsigned char>*mask=nullptr,bool materialize=true){
  cellAngle=angle;cellCo=std::cos(angle);cellSi=std::sin(angle);
  cellX0=lo;cellY=bottom;cellW=std::max(1,int(std::round((hi-lo)/.5))+1);
  cellH=std::max(1,int(std::round((top-bottom)/.5))+1);
  regionBefore=cellW*cellH;
  if(mask)regionBefore=std::count(mask->begin(),mask->end(),1);
  if(!materialize)return;
  stationaryCell.assign(cellW*cellH,0);
  if(mask)componentMask=*mask;
  int xx=std::clamp(int(std::round((cellCo*p.x+cellSi*p.y-cellX0)/.5)),0,cellW-1);
  int yy=std::clamp(int(std::round((-cellSi*p.x+cellCo*p.y-cellY)/.5)),0,cellH-1);
  stationaryCell[yy*cellW+xx]=1;cellLive=1;
 }
 bool survives(const Frame&f,double margin,int now){
  if(now>depart&&cellW*cellH>1){
   std::vector<unsigned char> next(cellW*cellH,0);
   std::vector<int> prefix(cellH*(cellW+1),0);
   for(int y=0;y<cellH;++y)for(int x=0;x<cellW;++x)prefix[y*(cellW+1)+x+1]=prefix[y*(cellW+1)+x]+stationaryCell[y*cellW+x];
   for(int y=0;y<cellH;++y)for(int dy=-4;dy<=4;++dy){int yy=y+dy;if(yy<0||yy>=cellH)continue;
    int dx=int(std::floor(std::sqrt(16-dy*dy))),base=yy*(cellW+1);
    for(int x=0;x<cellW;++x)if(!next[y*cellW+x]&&prefix[base+std::min(cellW,x+dx+1)]>prefix[base+std::max(0,x-dx)])next[y*cellW+x]=1;
   }
   if(!componentMask.empty())for(size_t i=0;i<next.size();++i)next[i]=next[i]&&componentMask[i];
   stationaryCell.swap(next);cellLive=std::count(stationaryCell.begin(),stationaryCell.end(),1);
  }
  for(const auto&s:f.shapes){if(s.id<0||(s.id>maximumId&&warnings.empty()))continue;
   auto b=cellBounds(s,margin);int xl=b[0],xr=b[1],yl=b[2],yr=b[3];
   for(int yy=yl;yy<=yr;++yy)for(int xx=xl;xx<=xr;++xx){int i=yy*cellW+xx;
    if(stationaryCell[i]&&f.guardedShapeHit(s,cellPoint(xx,yy),margin,maximumId,&warnings)){
     stationaryCell[i]=0;--cellLive;
    }
   }
  }
  for(int y=0;y<cellH;++y)for(int x=0;x<cellW;++x)if(stationaryCell[y*cellW+x]&&!inside(cellPoint(x,y))){stationaryCell[y*cellW+x]=0;--cellLive;}
  return cellLive>0;
 }
 std::vector<unsigned char> occupied(const Frame&f,double margin,bool causal=false)const{
  Frame filtered;const Frame* field=&f;
  if(causal){
   for(const auto&s:f.shapes)if(s.id==causeId)filtered.add(s.row,0);
   filtered.masks=f.masks;filtered.volumeContexts=f.volumeContexts;field=&filtered;
  }
  std::vector<unsigned char> bits(cellW*cellH,0);
  for(const auto&s:field->shapes){if(s.id<0||(s.id>maximumId&&warnings.empty()))continue;
   auto b=cellBounds(s,margin);int xl=b[0],xr=b[1],yl=b[2],yr=b[3];
   for(int yy=yl;yy<=yr;++yy)for(int xx=xl;xx<=xr;++xx){int i=yy*cellW+xx;
    if(!bits[i]&&field->guardedShapeHit(s,cellPoint(xx,yy),margin,maximumId,&warnings))bits[i]=1;
   }
  }
  for(int y=0;y<cellH;++y)for(int x=0;x<cellW;++x)if(!inside(cellPoint(x,y)))bits[y*cellW+x]=1;
  return bits;
 }
 void baseline(const Frame&f,double margin){
  if(stationaryCell.empty())return;
  areaBaseline=occupied(f,margin);areaBefore=0;
  for(size_t i=0;i<areaBaseline.size();++i){auto&b=areaBaseline[i];b=!b&&(componentMask.empty()||componentMask[i]);areaBefore+=b;}
 }
 void measureArea(const Frame&f,double margin,int now){
  auto bits=occupied(f,margin,true);int lost=0;
  for(size_t i=0;i<bits.size();++i)lost+=bits[i]&&areaBaseline[i];
  if(lost>maxAreaLost){maxAreaLost=lost;areaLossTick=now;}
 }
 std::vector<Point> recordedPath;
 // 改向/停步前已经选定的走法；不能用“立即停在当前点”冒充继续旧走法。
 int oldPathStart=0;std::vector<Point> oldPath;
 Point oldPose(int t)const{
  if(oldPath.empty())return p;
  return oldPath[std::clamp(t-oldPathStart,0,int(oldPath.size())-1)];
 }
 Point pose(int t,int shift=0)const{
  if(t<=depart+shift&&!oldPath.empty())return oldPose(t);
  Point origin=oldPath.empty()?p:oldPose(depart+shift);
  Point offset{origin.x-p.x,origin.y-p.y};
  if(!recordedPath.empty()){
   int age=t-(depart+shift);if(age<=0)return p;
   Point result=age<=int(recordedPath.size())?recordedPath[age-1]:q;
   return {result.x+offset.x,result.y+offset.y};
  }
  double f=std::clamp(double(t-depart-shift)/std::max(1,arrive-depart),0.,1.);
  return {origin.x+(q.x-p.x)*f,origin.y+(q.y-p.y)*f};
 }
 int regionClosed=-1,regionBefore=0,regionAfter=0,decision=0;
 bool streamSelection()const{return streamContacts>0&&intruderContacts==0&&!envelopeClosure;}
};
struct Run {std::vector<Point> route;std::vector<Event> events;std::vector<int> failures;};
// 在当前站位确实要失效时才找下一个可停留位置。目标按寿命、再按位移选；不优化密度。
Run run(const Capture& c,int horizon=120,bool vertical=true){
 Run out;int n=c.count();out.route.assign(n,{0,-176});Point p{0,-176};int t=0;
 while(t<n){
  int life=c.life(p,t,horizon);int remaining=n-t;
  if(life==remaining)break;
  if(life>36){int k=std::min(12,life-36);for(int i=0;i<k;++i)out.route[t+i]=p;t+=k;continue;}
  if(life==0){out.failures.push_back(t);out.route[t++]=p;continue;}
  Point best=p;int bestStay=-1,bestMove=0;double bestLength=1e99;
  // 局部0.5像素网格保留几像素细缝；远处网格只作候选点，不改变真实判定。
  std::vector<Point> candidates;
  for(double y=vertical?p.y-16:p.y;y<=(vertical?p.y+16:p.y);y+=.5)
   for(double x=p.x-24;x<=p.x+24;x+=.5)if(inside({x,y}))candidates.push_back({x,y});
  if(vertical)for(double y=-208;y<=192;y+=8)for(double x=-184;x<=184;x+=8)candidates.push_back({x,y});
  else for(double x=-184;x<=184;x+=2)candidates.push_back({x,p.y});
  std::stable_sort(candidates.begin(),candidates.end(),[&](Point a,Point b){return length(p,a)<length(p,b);});
  for(Point q:candidates){double d=length(p,q);if(d<.2)continue;
   int move=std::max(1,int(std::ceil(d/2.0)));
   // 若低速已来不及离开，才检查正式高速4.5；绝不穿越未来帧上的墙来替代时空检查。
   if(move>life-6)move=std::max(1,int(std::ceil(d/4.5)));
   if(move>=horizon||t+move>=n)continue;
   int stay=c.life(q,t+move,std::min(horizon,n-t-move));
   if(stay<12||stay<bestStay)continue;
   if(stay==bestStay&&d>=bestLength)continue;
   if(!c.path(p,q,t,move))continue;
   best=q;bestStay=stay;bestMove=move;bestLength=d;
   if(stay>=horizon)break;
  }
  if(bestStay<0){out.failures.push_back(t);out.route[t++]=p;continue;}
  // 从“现在”到第一个失效点之间延迟出发；必须逐帧重验移动中的真实场。
  int delay=0;
  for(int k=1;k<=std::min(12,life-1);++k){
   if(c.path(p,best,t+k,bestMove)&&c.life(best,t+k+bestMove,std::min(12,n-t-k-bestMove))>=std::min(12,n-t-k-bestMove))delay=k;else break;
  }
  for(int k=0;k<=delay;++k)if(t+k<n)out.route[t+k]=p;
  int depart=t+delay;
  for(int k=1;k<=bestMove;++k){double f=double(k)/bestMove;out.route[depart+k]={p.x+(best.x-p.x)*f,p.y+(best.y-p.y)*f};}
  out.events.push_back({depart,depart+bestMove,t+life,bestStay,p,best,false,0,0});
  t=depart+bestMove;p=best;
 }
 for(int i=t;i<n;++i)out.route[i]=p;
 return out;
}
} // namespace refuge
#ifdef REFUGE_LIBRARY
namespace refuge {
struct Motion {
 Row row;
 double tick;
#ifdef REFUGE_ROOM
 // 只比较同一分部连续三次观测得到的两个位移。重复采样取同帧最后一份。
 Point previous{};
 double sizeChange=0;
 bool consecutive=false;
 ObservationTrack track{};
 Point priorSpeed{};
 bool hasPriorSpeed=false;
 void remember(const Row &now, int t) {
  if(tick!=t){
   consecutive=tick==t-1 && row.v[3]==now.v[3];
   previous={row.v[4],row.v[5]};
   sizeChange=now.v[7]-row.v[7];
   tick=t;
  }
  row=now;
 }
 Point deviation(const Moving &m, int t) const {
  const auto &r=m.row.v;
  if(!consecutive || tick!=t-1 || r[3]!=row.v[3] || r[12]!=0 ||
     (r[3]>2 && r[3]!=6 && r[3]!=9))return {};
  Point v{row.v[4]-previous.x,row.v[5]-previous.y};
  if(std::hypot(v.x,v.y)>32 || std::hypot(r[4]-row.v[4],r[5]-row.v[5])>32)return {};
  // 抑制浮点坐标噪声，偏差只拓宽可信范围，绝不改变外推中心或方向。
  auto noise=[](double d){return std::clamp(std::abs(d)-.01,0.,.25);};
  return {noise(m.vx-v.x),noise(m.vy-v.y)};
 }
#endif
};
// 同一段15帧实际输入路径周围的二维自由域。位置随路径移动，
// 不把途经的每个坐标误当作还要在那里原地等待15帧。
struct ControlRooms {
 static constexpr int side=41,bits=(side*side+63)/64;
 using Mask=std::array<uint64_t,bits>;
 struct Hash {size_t operator()(const Mask&m)const{size_t h=1469598103934665603ull;for(auto v:m)h=(h^v)*1099511628211ull;return h;}};
 const SafetyRegions&atlas;std::unordered_map<uint64_t,Mask> masks;std::unordered_map<Mask,double,Hash> areas;
 explicit ControlRooms(const SafetyRegions&a):atlas(a){}
 const Mask&mask(int t,Point q){int at=atlas.index(q);uint64_t key=(uint64_t(t)<<32)|uint32_t(at);auto found=masks.find(key);if(found!=masks.end())return found->second;
  const auto&rows=atlas.rowOccupancy(t);int words=(atlas.w+63)/64,cx=at%atlas.w,cy=at/atlas.w,first=cx-roomCenter;
  int boardLeft=int(std::round(-184-atlas.x0)),boardRight=int(std::round(184-atlas.x0));
  int boardBottom=int(std::round(-208-atlas.y0)),boardTop=int(std::round(playerMotion.top-atlas.y0));
  constexpr uint64_t rowMask=(uint64_t(1)<<side)-1;Mask result{};
  for(int y=0;y<side;++y){int sy=cy+y-roomCenter;if(sy<0)sy=boardBottom;else if(sy>=atlas.h)sy=boardTop;
   if(sy<0||sy>=atlas.h)continue;uint64_t row=0;int start=std::max(0,first),stop=std::min(atlas.w,first+side),count=stop-start;
   if(count>0){int word=sy*words+start/64,shift=start%64;row=rows[word]>>shift;
    if(shift+count>64)row|=rows[word+1]<<(64-shift);
    row&=(uint64_t(1)<<count)-1;row<<=start-first;}
   auto edge=[&](int x){return x>=0&&x<atlas.w&&(rows[sy*words+x/64]&(uint64_t(1)<<(x%64)));};
   // 保留原版板边钳位后的重复边格；当前面积仍由bound剔除板外位置。
   if(first<0&&edge(boardLeft))row|=(uint64_t(1)<<std::min(side,-first))-1;
   if(first+side>atlas.w&&edge(boardRight))row|=rowMask&(~uint64_t(0)<<std::max(0,atlas.w-first));
   int bit=y*side,word=bit/64,shift=bit%64;result[word]|=row<<shift;if(shift+side>64)result[word+1]|=row>>(64-shift);
  }
  return masks.emplace(key,result).first->second;
 }
 // 只在当前区域位置施加实际边界，面积不计板外的重复钳位坐标。
 std::unordered_map<int,Mask> borders;
 void bound(Mask&mask,Point q){
  int at=atlas.index(q),xx=at%atlas.w,yy=at/atlas.w;
  if(xx>=20&&xx+20<atlas.w&&yy>=20&&yy+20<atlas.h)return;
  auto found=borders.find(at);
  if(found==borders.end()){Mask m{};
   for(int y=0;y<side;++y)for(int x=0;x<side;++x)
    if(xx+x-20<0||xx+x-20>=atlas.w||yy+y-20<0||yy+y-20>=atlas.h){int i=y*side+x;m[i/64]|=uint64_t(1)<<(i%64);}
   found=borders.emplace(at,m).first;
  }combine(mask,found->second);
 }
 static void combine(Mask&to,const Mask&from){for(int i=0;i<bits;++i)to[i]|=from[i];}
 double area(const Mask&blocked){auto old=areas.find(blocked);if(old!=areas.end())return old->second;
  static_assert(side==roomSide,"same local region geometry");RoomRows rows{};
  for(int y=0;y<side;++y){int at=y*side,shift=at%64;
   uint64_t row=blocked[at/64]>>shift;
   if(shift+side>64)row|=blocked[at/64+1]<<(64-shift);
   rows[y]=~row&((uint64_t(1)<<side)-1);
  }
  return areas[blocked]=directRoomArea(rows);
 }
};

#ifdef REFUGE_SCORED
#include "refuge_local.hpp"
#endif
#ifdef REFUGE_METRICS
#include "refuge_measure.hpp"
#endif
#if defined(REFUGE_ROOM) && defined(REFUGE_SCORED)
#include "refuge_continuity.hpp"
#endif
struct Driver {
#ifdef REFUGE_METRICS
 Difficulty measurements;
#endif
#ifdef REFUGE_SCORED
 LocalPlanner localPlanner;
#ifdef REFUGE_ROOM
 PathLibrary paths;
 RestartHistory restarts;
 RenewedTracks renewed;
#endif
#endif
 int trendSamples=0;
 int level=0,tick=0,collisions=0,marginCollisions=0,late=0,decisions=0,followingFrames=0; double distance=0;
 double protection=0;
 double margin=1;
 bool laneActive=false;
 struct StreamMemory {double ux,uy,offset,a,b,span;int type,last;};std::vector<StreamMemory> stableStreams;
 std::unordered_map<int,Ring> knownRings;std::vector<Ring> rings,ringSamples;
 Point position{0,-176};std::vector<Row> observed;std::unordered_map<int64_t,Motion> history;
 std::unordered_map<int64_t,std::deque<std::pair<int,Point>>> velocityObservations;
 Point setupGoal{0,-176};bool setupComplete=false,setupAbandoned=false;int setupFrames=0;
 bool preferReserve=true,areaDiagnostics=false;
 // 多判定时刻混采不能视作同步速度样本；由观测后端显式声明逐物体同步帧。
 bool synchronousObservations=false;
 struct FireRay{Point offset,velocity;double hx,hy,weight;int last,interval;};
 struct FirePose{Point p;int count;};
 struct FireTarget{double hx,hy;std::vector<FirePose> observedPositions;};
 std::unordered_map<int64_t,FireRay> fireRays;std::vector<FireTarget> fireTargets;int fireFocus=-1;
 std::unordered_map<int64_t,std::deque<std::pair<int,Point>>> targetObservations;
 // 只延续已观察到的自机弹方向，不生成敌弹或读取未来发弹程序。
 double fireCoverage(Point q)const{
  if(fireRays.empty()||fireTargets.empty())return -1;
  double all=0,hit=0;
  for(const auto&entry:fireRays){const auto&r=entry.second;all+=r.weight;
   Point origin{q.x+r.offset.x,q.y+r.offset.y};
   double opportunities=0,targets=0;
   for(const auto&t:fireTargets){
    for(const auto&pose:t.observedPositions){Point target=pose.p;double lo=0,hi=1e9;targets+=pose.count;
    auto slab=[&](double p,double v,double half){if(std::abs(v)<1e-9){if(std::abs(p)>half)lo=1,hi=0;return;}
     double a=(-half-p)/v,b=(half-p)/v;if(a>b)std::swap(a,b);lo=std::max(lo,a);hi=std::min(hi,b);};
    // 输出机会用已经观察到的目标位置分布，不追逐一次匀速外推的Boss落点。
    slab(origin.x-target.x,r.velocity.x,t.hx+r.hx);
    slab(origin.y-target.y,r.velocity.y,t.hy+r.hy);
    if(r.velocity.y>0)hi=std::min(hi,(224-origin.y)/r.velocity.y);
    if(lo<=hi)opportunities+=pose.count;
    }
   }
   if(targets>0)hit+=r.weight*opportunities/targets;
  }
  return all>0?hit/all:-1;
 }
 struct Cell {double lo=0,hi=0,bottom=-176,top=-176;bool valid=false;double angle=0;
  int w=0,h=0,horizon=0;std::vector<unsigned char> mask;
  double area()const{return mask.empty()?(hi-lo+.5)*(top-bottom+.5):.25*std::count(mask.begin(),mask.end(),1);}
  bool contains(Point p)const{double co=std::cos(angle),si=std::sin(angle),u=co*p.x+si*p.y,v=-si*p.x+co*p.y;
   if(!(valid&&inside(p)&&v>=bottom-.01&&v<=top+.01&&u>=lo-.01&&u<=hi+.01))return false;
   if(mask.empty())return true;int x=std::clamp(int(std::round((u-lo)/.5)),0,w-1),y=std::clamp(int(std::round((v-bottom)/.5)),0,h-1);
   return mask[y*w+x];}
 }cell;
 int areaFollowingFrames=0,cellEpoch=0;bool areaFollowing=false;
 gzFile regionView=nullptr,observedView=nullptr;
 void dumpObserved(Point p){
  const char*name=std::getenv("BOSSRUSH_REFUGE_OBSERVATIONS");if(!name)return;
  if(!observedView){observedView=gzopen(name,"wb1");if(!observedView)throw std::runtime_error("不能写实际观测");gzbuffer(observedView,1<<20);}
  double header[]={double(tick),p.x,p.y,double(observed.size())};
  gzwrite(observedView,header,sizeof(header));gzwrite(observedView,observed.data(),unsigned(observed.size()*sizeof(Row)));
 }
 void dumpRegions(const Capture&c,Point p,const SafetyRegions*existing=nullptr){
  const char*name=std::getenv("BOSSRUSH_REFUGE_REGIONS");if(!name)return;
  if(!regionView){regionView=gzopen(name,"wb3");if(!regionView)throw std::runtime_error("不能写分级安全区");gzbuffer(regionView,1<<20);}
  std::unique_ptr<SafetyRegions> owned;if(!existing)owned=std::make_unique<SafetyRegions>(c,p);
  const auto&atlas=existing?*existing:*owned;double header[]={double(tick),atlas.x0,atlas.y0,double(atlas.w),double(atlas.h)};
  gzwrite(regionView,header,sizeof(header));
  for(int horizon:{15,60,120}){std::vector<uint32_t> runs;
   for(int i=0;i<atlas.w*atlas.h;){if(atlas.blocked(i,0,horizon)){++i;continue;}
    int start=i;while(i<atlas.w*atlas.h&&!atlas.blocked(i,0,horizon))++i;runs.push_back(start);runs.push_back(i-start);}
   uint32_t n=runs.size();gzwrite(regionView,&n,sizeof(n));gzwrite(regionView,runs.data(),unsigned(n*sizeof(uint32_t)));
  }
 }
 std::vector<std::array<double,10>> areaProofs;
 struct MaskProof{std::array<double,5> header;std::vector<uint32_t> runs;};std::vector<MaskProof> maskProofs;
 std::vector<Point> insideContinuation(const Capture&c,Point p,int reaction,bool global=false,bool horizontal=false)const{
  // 后备也走同一张区域图，不再保留逐帧方向键树或另一套比较优先级。
  if(!global&&!cell.contains(p))return {};
  auto plan=chooseRegion(c,p,reaction,nullptr,nullptr,horizontal);if(!plan.path.empty())plan.path.resize(plan.end-1,plan.path.back());return plan.path;
 }
 // 预测窗口内可持续停留的实际自由分量；保留弯曲、倾斜和带凹槽的形状。
 // 不用最大内接矩形的面积代替整片区域，也不把矩形外的同一通道丢掉。
 Cell stationaryRegion(const Capture&c,Point p,int arrive,int end=-1)const{
  const double step=.5;
  double x0=p.x+std::ceil((-184-p.x)/step)*step,y0=p.y+std::ceil((-208-p.y)/step)*step;
  int w=int(std::floor((184-x0)/step))+1,h=int(std::floor((playerMotion.top-y0)/step))+1;
  std::vector<unsigned char> free(w*h,1);
  int H=end<0?c.count()-1:std::min(end,c.count()-1);
  std::unordered_map<int64_t,Row> previousGeometry;
  for(int t=arrive;t<H;++t){if(t<c.immune)continue;const auto&f=c.frame(t);
   for(const auto&s:f.shapes){if(s.id<0)continue;
    // 求各帧占用的并集时，完全未变的判定只须栅格化一次。体积推挤依赖帧上下文，不缓存。
    if(s.type!=9){int64_t id=int64_t(s.id)*65536+s.part;auto old=previousGeometry.find(id);bool same=old!=previousGeometry.end();
     if(same)for(int k=3;k<20;++k)if(k!=13&&old->second.v[k]!=s.row.v[k]){same=false;break;}
     if(same)continue;previousGeometry[id]=s.row;
    }
    int xl=std::max(0,int(std::ceil((s.x0-c.margin-x0)/step))),xr=std::min(w-1,int(std::floor((s.x1+c.margin-x0)/step)));
    int yl=std::max(0,int(std::ceil((s.y0-c.margin-y0)/step))),yr=std::min(h-1,int(std::floor((s.y1+c.margin-y0)/step)));
    for(int y=yl;y<=yr;++y)for(int x=xl;x<=xr;++x)if(free[y*w+x]&&
      f.guardedShapeHit(s,{x0+x*step,y0+y*step},c.margin))free[y*w+x]=0;
   }
  }
  int sx=int(std::round((p.x-x0)/step)),sy=int(std::round((p.y-y0)/step));
  if(sx<0||sx>=w||sy<0||sy>=h||!free[sy*w+sx])return {};
  std::vector<int> queue{sy*w+sx};free[queue[0]]=2;int lx=sx,rx=sx,by=sy,ty=sy;
  for(size_t at=0;at<queue.size();++at){int x=queue[at]%w,y=queue[at]/w;
   lx=std::min(lx,x);rx=std::max(rx,x);by=std::min(by,y);ty=std::max(ty,y);
   for(int dy=-1;dy<=1;++dy)for(int dx=-1;dx<=1;++dx){if(!dx&&!dy)continue;
    int xx=x+dx,yy=y+dy;if(xx<0||xx>=w||yy<0||yy>=h||free[yy*w+xx]!=1)continue;
    if(dx&&dy&&(!free[y*w+xx]||!free[yy*w+x]))continue;
    free[yy*w+xx]=2;queue.push_back(yy*w+xx);
   }
  }
  Cell result{x0+lx*step,x0+rx*step,y0+by*step,y0+ty*step,true,0};
  result.horizon=H-arrive;
  result.w=rx-lx+1;result.h=ty-by+1;result.mask.resize(result.w*result.h);
  for(int y=0;y<result.h;++y)for(int x=0;x<result.w;++x)result.mask[y*result.w+x]=free[(by+y)*w+lx+x]==2;
  return result;
 }

 int queueKind=0,queueEvent=-1;
 struct Command{int tick,kind,event;Point p,q;int input;double rate;};std::vector<Command> commands;
 int illegalMotionFrames=0,imminentReplans=0;
 Point boundaryRemainder{0,0};
 // 已观察来弹进入邻域的累计通量，按游戏坐标8像素网格存储；没有发弹源信息。
 static constexpr int FLOW_W=47,FLOW_H=51;
 std::array<double,FLOW_W*FLOW_H> entryFlow{};
 std::deque<std::pair<int,std::array<double,FLOW_W*FLOW_H>>> flowHistory;
 int firstReflectionPrediction=-1;
 struct ReflectionNotice{Row birth;int tick,visible,parent;};
 std::vector<ReflectionNotice> reflectionNotices;
 std::vector<std::array<int,7>> lateDiagnostics;
 std::vector<std::array<int,7>> identityDiagnostics;
 double localEntryFlow(Point p)const{
  double gx=std::clamp((p.x+184)/8,0.,46.),gy=std::clamp((p.y+208)/8,0.,50.);
  int x=int(gx),y=int(gy),xx=std::min(46,x+1),yy=std::min(50,y+1);double a=gx-x,b=gy-y;
  return (1-b)*((1-a)*entryFlow[y*FLOW_W+x]+a*entryFlow[y*FLOW_W+xx])+
         b*((1-a)*entryFlow[yy*FLOW_W+x]+a*entryFlow[yy*FLOW_W+xx]);
 }
 int horizontalFallbackFrames=0,horizontalFallbackMovingFrames=0;
 std::vector<Point> horizontalContinuation(const Capture& c,Point p,int reaction)const{
  // 同一高度上的可执行方向键路径；旧0.5网格任意跳步不是原版移动。
  return insideContinuation(c,p,reaction,true,true);
 }
 static double areaPenalty(double area){
  // 面积本身的非线性代价：极小区域重罚，20×20后饱和；不用面积变化率。
  double a=std::max(1.,area),small=std::max(0.,200/a-1);
  return sq(std::max(0.,400/a-1))+10*sq(sq(small));
 }
 static constexpr double spaceWeight=3;
 static constexpr int areaPower=2;
 static constexpr const char*areaPenaltyFormula="max(400/max(A,1)-1,0)^2 + 10*max(200/max(A,1)-1,0)^4";
 static constexpr const char*areaMeasure="direct_2d_room_no_neck_borrowing_v1";
 struct RegionCost {
  double distance=0,directionKeyFrames=0,operations=0,outputWork=0,trafficWork=0,exposure=0,timingWork=0;
  double total()const{
   // 同一120帧路径上的面积、距离、输入、输出与来弹通量只各计一次。
   return distance/20+.25*directionKeyFrames/60+.5*operations+outputWork+trafficWork+spaceWeight*exposure+3*timingWork;
  }
 };
 struct RegionTarget{double x0=0,y0=0;int w=0,h=0,id=-1;std::vector<int> labels;
  bool contains(Point p)const{int x=int(std::round(p.x-x0)),y=int(std::round(p.y-y0));return id>=0&&x>=0&&x<w&&y>=0&&y<h&&labels[y*w+x]==id;}
  double correction(Point p)const{
   if(!contains(p))return 0;int x=int(std::round(p.x-x0)),y=int(std::round(p.y-y0));
   return usableRoomArea(w,h,y*w+x,[&](int i){return labels[i]==id;});
  }
 }goalRegion;
 struct RegionPlan {std::vector<Point> path;int begin=0,end=0,id=-1;double area=0,cost=1e99;RegionTarget region;double previousCost=1e99;};
 mutable int minimumPlanHorizon=120,regionSearches=0;
 double goalPlanCost=1e99;
 std::vector<std::array<double,11>> regionRefinements;
 double regionExposure(const SafetyRegions&atlas,const std::vector<Point>&path,Point before)const{
  // 沿计划中真正的移动/等待对齐15帧局部自由域；不假定途经坐标继续原地停留。
  // 使用区域面积，终点不重复收费。
  if(path.empty())return 0;ControlRooms rooms(atlas);std::vector<const ControlRooms::Mask*> history;
  // 路径代价覆盖所有移动和原地等待，不额外给终点重复收面积费用。
  double work=0;for(int t=1;t<=int(path.size());++t){history.push_back(&rooms.mask(t,path[t-1]));ControlRooms::Mask combined{};
   for(int k=std::max(0,t-15);k<t;++k)ControlRooms::combine(combined,*history[k]);
   Point q=path[t-1];rooms.bound(combined,q);work+=areaPenalty(rooms.area(combined))/60;before=q;
  }return work;
 }
 double regionExposure(const SafetyRegions&atlas,const std::vector<Point>&path)const{
  return regionExposure(atlas,path,path.empty()?Point{0,0}:path.front());
 }
 using SpeedMap=std::unordered_map<int64_t,double>;
 SpeedMap forecastSpeeds(const Capture&c)const{
  SpeedMap result;if(c.count()<2)return result;std::unordered_map<int64_t,Point> first;
  for(size_t j=c.starts[0];j<c.starts[1];++j){const auto&r=c.rows[j];if(r.v[3]<=2&&r.v[12]==0)first[int64_t(r.v[1])*65536+int(r.v[2])]={r.v[4],r.v[5]};}
  for(size_t j=c.starts[1];j<c.starts[2];++j){const auto&r=c.rows[j];int64_t key=int64_t(r.v[1])*65536+int(r.v[2]);auto at=first.find(key);
   if(at!=first.end())result[key]=std::hypot(r.v[4]-at->second.x,r.v[5]-at->second.y);}
  return result;
 }
 double projectedFlow(const Capture&c,const SpeedMap&speeds,int t,Point p)const{
  const auto&f=c.frame(t);if(f.roomSeen.size()!=f.shapes.size())f.roomSeen.assign(f.shapes.size(),0);
  unsigned epoch=++f.roomEpoch;if(!epoch){std::fill(f.roomSeen.begin(),f.roomSeen.end(),0);epoch=++f.roomEpoch;}double sum=0;
  for(int y=f.celly(p.y-20);y<=f.celly(p.y+20);++y)for(int x=f.cellx(p.x-20);x<=f.cellx(p.x+20);++x)
   for(int i:f.cells[y*Frame::NX+x]){if(f.roomSeen[i]==epoch)continue;f.roomSeen[i]=epoch;const auto&s=f.shapes[i];const auto&r=s.row;
    if(s.type>2||r.v[12]!=0||s.id<0)continue;
    if(s.x1+c.margin<-184||s.x0-c.margin>184||s.y1+c.margin<-208||s.y0-c.margin>playerMotion.top)continue;
    double dx=std::max({0.,s.x0-p.x,p.x-s.x1}),dy=std::max({0.,s.y0-p.y,p.y-s.y1}),d=std::hypot(dx,dy);if(d>=20)continue;
    auto at=speeds.find(int64_t(s.id)*65536+s.part);if(at==speeds.end())continue;
    sum+=at->second/20*sq(1-d/20);
   }
  return sum;
 }
 std::vector<Point> horizonPath(const Capture&c,std::vector<Point> path)const{
  int H=std::min(120,c.count()-1);if(path.empty()||H<1)return {};
  path.resize(H,path.back());return path;
 }
 double timingWork(const SafetyRegions&atlas,Point p,const std::vector<Point>&path,int reaction)const{
  int first=0;while(first<int(path.size())&&length(path[first],p)<.01)++first;
  if(first==int(path.size()))return 0;
  int previous=commands.empty()?4:commands.back().input;
  if(first==0&&(previous&240)==(playerMotion.keys(p,path.front())&240)&&(previous&240))return 0;
  int last=path.size();while(last>first+1&&length(path[last-1],path[last-2])<.01)--last;
  std::vector<Point> movement(path.begin()+first,path.begin()+last);RegionCorridors passage(atlas,p,movement);
  int source=atlas.index(p),target=atlas.index(path.back()),early=0,late=0,H=path.size();
  auto admissible=[&](int departure){return departure>=reaction&&departure+int(movement.size())<=H&&
    !atlas.blocked(source,1,departure+1)&&passage.valid(departure)&&
    !atlas.blocked(target,departure+int(movement.size())+1,H+1);};
  // 起步与到达后的等待使用同一份区域时间窗；不重放整条按键路线验弹体。
  for(int delta=1;delta<=12&&admissible(first-delta);++delta)early=delta;
  for(int delta=1;delta<=12&&admissible(first+delta);++delta)late=delta;
  return sq(3./(early+late+4));
 }
 RegionPlan measureRegionPlan(const Capture&c,const SafetyRegions&atlas,Point p,std::vector<Point> path,
                              const SafetyRegions::Map*sharedMap=nullptr,double limit=1e99,int reaction=0,double certifiedTiming=-1,int planningHorizon=-1)const{
  RegionPlan result;if(path.empty())return result;
  if(planningHorizon>=1)path.resize(planningHorizon,path.back());else path=horizonPath(c,std::move(path));if(path.empty())return result;
  std::unique_ptr<RegionCorridors> certificate;
  if(certifiedTiming<0){certificate=std::make_unique<RegionCorridors>(atlas,p,path);if(!certificate->valid())return result;}
  int H=int(path.size()),begin=H;std::unique_ptr<SafetyRegions::Map> owned;
  if(!sharedMap)owned=std::make_unique<SafetyRegions::Map>(atlas.map(begin,H+1));
  const auto&m=sharedMap?*sharedMap:*owned;int i=atlas.index(path.back()),id=i<0?-1:m.labels[i];
  RegionCost cost;double regionArea=id<0?0:m.regions[id].size;
  Point before=p;int previous=commands.empty()||!(commands.back().input&240)?4:commands.back().input;int frame=0;auto speeds=forecastSpeeds(c);
  double outputWork=0,trafficWork=0;std::map<std::pair<double,double>,double> outputs;
  for(Point q:path){++frame;double d=length(before,q);int key=d>.01?playerMotion.keys(before,q):4;
   cost.distance+=d;cost.directionKeyFrames+=__builtin_popcount(unsigned(key&240));
   cost.operations+=__builtin_popcount(unsigned(key&~previous&240))+int(bool((key^previous)&4));previous=key;before=q;
   if(!fireRays.empty()&&!fireTargets.empty()){
    auto at=outputs.find({q.x,q.y});if(at==outputs.end()){double f=fireCoverage(q);
     at=outputs.emplace(std::make_pair(q.x,q.y),f<0?0:6*(1-std::clamp(f,0.,1.))).first;}
    outputWork+=at->second/60;
   }
   trafficWork+=.1*std::log1p(projectedFlow(c,speeds,frame,{atlas.x0+atlas.index(q)%atlas.w,atlas.y0+atlas.index(q)/atlas.w}))*(d/20+1./60);
  }
  cost.exposure=regionExposure(atlas,path,p);
  cost.timingWork=timingWork(atlas,p,path,reaction);

  cost.outputWork=outputWork;cost.trafficWork=trafficWork;double total=cost.total();if(total>=limit)return result;
  while(path.size()>1&&length(path.back(),path[path.size()-2])<.01)path.pop_back();
  result={std::move(path),0,H+1,id,regionArea,total,{atlas.x0,atlas.y0,atlas.w,atlas.h,id,m.labels}};
  result.begin=int(result.path.size());return result;
 }
 RegionPlan chooseRegion(const Capture&c,Point p,int reaction,const std::vector<Point>*incumbent=nullptr,const SafetyRegions*shared=nullptr,bool horizontal=false)const{
  ++regionSearches;
  std::unique_ptr<SafetyRegions> owned;if(!shared)owned=std::make_unique<SafetyRegions>(c,p);
  const auto&atlas=shared?*shared:*owned;int H=std::min(120,c.count()-1);if(H<1)return {};
  Point futureStart=incumbent&&!incumbent->empty()&&reaction>0?(*incumbent)[std::min(reaction-1,int(incumbent->size())-1)]:p;
  SafeIntervalRegions graph(atlas,atlas.index(futureStart),reaction);
  if(reaction==0){int source=graph.at(p);bool available=false;
   if(source>=0){for(auto window:graph.regions[source].windows)available=available||window.first==0;
    // 新观测可能使当前单元的保守覆盖失效。当前执行状态只允许立刻离开，
    // 不能因此把它当作可等待区域；首个执行位置仍须取得通道认证。
    if(!available)graph.regions[source].windows.insert(graph.regions[source].windows.begin(),{0,1});}
  }
  int reachable=graph.reachableHorizon(graph.at(futureStart),reaction,H);H=std::min(H,reachable);minimumPlanHorizon=std::min(minimumPlanHorizon,H);if(H<=reaction)return {};
  auto terminal=atlas.map(H,H+1);
  RegionPlan best=measureRegionPlan(c,atlas,p,incumbent?*incumbent:std::vector<Point>{p},&terminal,1e99,reaction,-1,H);
  double previousCost=best.cost;if(best.cost<1e-9){best.previousCost=previousCost;return best;}
  auto speeds=forecastSpeeds(c);ControlRooms rooms(atlas);using RoomHistory=std::vector<const ControlRooms::Mask*>;
  struct Node {int region,window,time,parent;Point p;double work,timing;int direction,mode;std::vector<Point> edge;RoomHistory history;};
  std::vector<Node> nodes;std::vector<std::vector<double>> costs(graph.regions.size());
  for(size_t i=0;i<costs.size();++i)costs[i].assign(graph.regions[i].windows.size()*2,1e99);
  using Item=std::pair<double,int>;std::priority_queue<Item,std::vector<Item>,std::greater<Item>> pending;
  std::unordered_map<uint64_t,double> flowField;std::map<std::pair<double,double>,double> outputField;
  std::unordered_map<int,std::vector<double>> waitingSums;
  auto output=[&](Point q){auto i=std::make_pair(q.x,q.y);auto at=outputField.find(i);if(at!=outputField.end())return at->second;
   double f=fireRays.empty()||fireTargets.empty()?-1:fireCoverage(q);
   return outputField[i]=f<0?0:6*(1-std::clamp(f,0.,1.))/60;};
  auto flow=[&](int t,Point q){int i=atlas.index(q);uint64_t key=(uint64_t(t)<<32)|uint32_t(i);auto at=flowField.find(key);
   if(at==flowField.end())at=flowField.emplace(key,.1*std::log1p(projectedFlow(c,speeds,t,{atlas.x0+i%atlas.w,atlas.y0+i/atlas.w}))).first;return at->second;};
  auto exposure=[&](int t,Point q,RoomHistory&history){auto here=&rooms.mask(t,q);ControlRooms::Mask combined=*here;
   for(auto old:history)ControlRooms::combine(combined,*old);rooms.bound(combined,q);
   history.push_back(here);if(history.size()>14)history.erase(history.begin());return spaceWeight*areaPenalty(rooms.area(combined))/60;};
  auto localWork=[&](Point from,const std::vector<Point>&path,int time,int&previous,RoomHistory&history){
   RegionCost cost;for(int k=0;k<int(path.size());++k){Point q=path[k];double d=length(from,q);int key=d>.01?playerMotion.keys(from,q):4;
    cost.distance+=d;cost.directionKeyFrames+=__builtin_popcount(unsigned(key&240));
    cost.operations+=__builtin_popcount(unsigned(key&~previous&240))+int(bool((key^previous)&4));previous=key;
    int t=time+k+1;cost.exposure+=exposure(t,q,history)/spaceWeight;cost.outputWork+=output(q);
    cost.trafficWork+=flow(t,q)*(d/20+1./60);from=q;
   }return cost.total();};
  auto holdingWork=[&](Point q,int begin,int end,int&previous,RoomHistory&history){if(begin==end)return 0.;
   int initialEnd=std::min(end,begin+14);std::vector<Point> prefix(initialEnd-begin,q);
   double work=localWork(q,prefix,begin,previous,history);if(initialEnd==end)return work;
   int i=atlas.index(q);auto at=waitingSums.find(i);
   if(at==waitingSums.end()){std::vector<double> sums(H+1);double loss=output(q);RoomHistory staticHistory;
    for(int t=1;t<=H;++t){double areaCost=exposure(t,q,staticHistory);
     sums[t]=atlas.blocked(i,std::max(1,t-14),t+1)?0:sums[t-1]+areaCost+loss+flow(t,q)/60;}
    at=waitingSums.emplace(i,std::move(sums)).first;}
   work+=at->second[end]-at->second[initialEnd];history.clear();
   for(int t=std::max(1,end-13);t<=end;++t)history.push_back(&rooms.mask(t,q));return work;};
  std::vector<Point> fixed;Point start=p;
  for(int t=0;t<reaction;++t){start=incumbent&&!incumbent->empty()?(*incumbent)[std::min(t,int(incumbent->size())-1)]:p;fixed.push_back(start);}
  if(!fixed.empty()&&!RegionCorridors(atlas,p,fixed).valid())return best;
  int source=graph.at(start);if(source<0)return best;int sw=-1;
  for(int j=0;j<int(graph.regions[source].windows.size());++j){auto w=graph.regions[source].windows[j];if(w.first<=reaction&&reaction<w.second){sw=j;break;}}
  if(sw<0)return best;int direction=commands.empty()?4:commands.back().input;RoomHistory initialHistory;double initial=localWork(p,fixed,0,direction,initialHistory);
  nodes.push_back({source,sw,reaction,-1,start,initial,0,direction,0,std::move(fixed),std::move(initialHistory)});costs[source][sw*2]=initial;pending.push({initial,0});
  auto materialize=[&](int id){std::vector<int> chain;for(int j=id;j>=0;j=nodes[j].parent)chain.push_back(j);
   std::vector<Point> path;for(auto j=chain.rbegin();j!=chain.rend();++j)path.insert(path.end(),nodes[*j].edge.begin(),nodes[*j].edge.end());return path;};
  while(!pending.empty()){
   auto [priority,id]=pending.top();pending.pop();const Node old=nodes[id];
   if(priority>costs[old.region][old.window*2+old.mode]+1e-8||old.work>=best.cost)continue;
   const auto&sourceWindow=graph.regions[old.region].windows[old.window];
   int at=atlas.index(old.p);
   if(old.time<=H&&!atlas.blocked(at,old.time+1,H+1)){
    int key=old.direction;auto history=old.history;double base=old.work-3*old.timing+holdingWork(old.p,old.time,H,key,history);
    if(base<best.cost){auto path=materialize(id);path.resize(H,old.p);double total=base+3*timingWork(atlas,p,path,reaction);
     // 区域图已经累计同一份路径面积与输入费用，完整方案复用累计值和通道证书。
     // 不再重算面积或逐帧验弹体。
     if(total<best.cost){int terminalId=terminal.labels[at];double area=terminalId<0?0:terminal.regions[terminalId].size;
      while(path.size()>1&&length(path.back(),path[path.size()-2])<.01)path.pop_back();
      best={std::move(path),0,H+1,terminalId,area,total,{atlas.x0,atlas.y0,atlas.w,atlas.h,terminalId,terminal.labels}};best.begin=best.path.size();}
    }

   }
   for(int next:graph.connectionsFor(old.region)){const auto&target=graph.regions[next];if(target.windows.empty())continue;
    if(horizontal){const auto&r=target.rect;if(p.y<atlas.y0+r.bottom||p.y>atlas.y0+r.top)continue;}
    for(bool fast:{false,true}){Point projected=graph.projection(next,old.p);std::vector<Point> movement;Point cursor=old.p;
     // 确定区域连接后才转换方向键；整段保持一种速度，进入区域就结束连接。
     // 不在每个分块边界松开/按回低速，也不搜索未来方向键序列。
     for(int k=old.time;k<H&&graph.at(cursor)!=next;++k){Point q=cursor;double nearest=length(cursor,projected);
      for(int dy=-1;dy<=1;++dy)for(int dx=-1;dx<=1;++dx){if(horizontal&&dy)continue;if(!dx&&!dy)continue;
       Point test=playerMotion.step(cursor,dx,dy,!fast);double d=length(test,projected);
       if(d<nearest-1e-7){q=test;nearest=d;}}
      if(length(q,cursor)<1e-7)break;movement.push_back(q);cursor=q;
     }
     if(movement.empty()||graph.at(movement.back())!=next)continue;int duration=movement.size();
     RegionCorridors corridor(atlas,old.p,movement);
     for(int wi=0;wi<int(target.windows.size());++wi){auto w=target.windows[wi];int earliest=std::max(old.time,w.first-duration),latest=std::min({sourceWindow.second-1,w.second-duration-1,H-duration});
      if(earliest>latest)continue;
      for(auto window:corridor.windows(earliest,latest)){
       // 仅比较通道开放区间的首、中、末时机；不枚举每一帧的方向键分支。
       std::array<int,3> departures{{window.second-1,std::max(window.first,window.second-13),window.first}};
       for(int depart:departures){int arrive=depart+duration;double timing=old.timing;
        double distance=0;Point before=old.p;for(auto q:movement){distance+=length(before,q);before=q;}
        if(old.work+distance/20>=std::min(best.cost,costs[next][wi*2+int(fast)])-1e-8)continue;
        int key=old.direction;auto history=old.history;double work=old.work+holdingWork(old.p,old.time,depart,key,history);
        work+=localWork(old.p,movement,depart,key,history);
        if(old.time==reaction&&length(start,p)<.01&&!(old.direction&240)){
         int early=std::min(12,depart-window.first),late=std::min(12,window.second-depart-1);
         timing=sq(3./(early+late+4));work+=3*timing;}
        if(work>=std::min(best.cost,costs[next][wi*2+int(fast)])-1e-8)continue;
        std::vector<Point> edge(depart-old.time,old.p);edge.insert(edge.end(),movement.begin(),movement.end());
        costs[next][wi*2+int(fast)]=work;nodes.push_back({next,wi,arrive,id,movement.back(),work,timing,key,int(fast),std::move(edge),std::move(history)});pending.push({work,int(nodes.size())-1});
       }
      }
     }
    }
   }
  }
  best.previousCost=previousCost;return best;
 }
 int regionReaction(const Capture&c,const std::vector<Point>&path)const{
  // 只用已经看见的阶段起点；新来弹影响修正区域时仍先执行已定输入，
  // 不能借重新择区瞬间停车或转向来免掉反应时间。
  int reaction=0;
  for(int k=1;k<=std::min(60,c.count()-1);++k){Point q=path[std::min(k-1,int(path.size())-1)];
   for(const auto&s:c.frame(k).shapes){double ex=s.type<=2&&s.row.v[12]==0?std::abs(s.row.v[18]):0;
    double ey=s.type<=2&&s.row.v[12]==0?std::abs(s.row.v[19]):0;
    if(s.x1+ex+margin<q.x-20||s.x0-ex-margin>q.x+20||s.y1+ey+margin<q.y-20||s.y0-ey-margin>q.y+20)continue;
    reaction=std::max(reaction,std::clamp(visibleSince(s)+12-tick,0,12));
   }
  }return reaction;
 }
 Event baseEvent(const Capture&c,Point p,Point q,int reaction,int life,int move){
  Event e{tick+reaction,tick+reaction+move,tick+life,life,p,q,false,0,0};
  e.reactionWait=reaction;e.decision=tick;
  for(const auto&r:observed){
   e.maximumId=std::max(e.maximumId,r.v[1]>0?int(r.v[1]):0);
   if(r.v[12]==3&&r.v[3]==3&&r.v[17]==1)e.warnings.push_back(r);
  }
  double sx=0,sy=0;int count=0;std::unordered_map<int,bool> used;
  int t=std::clamp(life,1,c.count()-1);
  size_t begin=c.starts[t],before=c.starts[t-1],n=c.starts[t+1]-begin;
  for(size_t j=0;j<n;++j){const auto&r=c.rows[begin+j];const auto&b=c.rows[before+j];
   if(r.v[11]!=1||r.v[12]!=0||used[int(r.v[1])])continue;
   double vx=r.v[4]-b.v[4],vy=r.v[5]-b.v[5],v=std::hypot(vx,vy);
   if(v<1e-6||seg(r.v[4],r.v[5],p.x,p.y,q.x,q.y)>32+std::max(std::abs(r.v[6]),std::abs(r.v[7])))continue;
   sx+=vx/v;sy+=vy/v;++count;used[int(r.v[1])]=true;
  }
  e.reading=count?180/pi*std::sqrt(-2*std::log(std::clamp(std::hypot(sx,sy)/count,1e-12,1.))):0;
  return e;
 }
 void recordAreaProof(int reaction,bool sameArea,int horizon){
  areaProofs.push_back({double(tick),double(reaction),sameArea?cell.lo:-184.,sameArea?cell.hi:184.,
    sameArea?cell.bottom:-208.,sameArea?cell.top:playerMotion.top,double(horizon),double(horizon),sameArea?cell.angle:0.,
    sameArea&&!cell.mask.empty()?1.:0.});
  if(sameArea&&!cell.mask.empty()){
   MaskProof proof{{double(tick),cell.lo,cell.bottom,double(cell.w),double(cell.h)},{}};
   for(uint32_t at=0;at<cell.mask.size();){if(!cell.mask[at]){++at;continue;}
    uint32_t begin=at;while(at<cell.mask.size()&&cell.mask[at])++at;proof.runs.push_back(begin);proof.runs.push_back(at-begin);}
   maskProofs.push_back(std::move(proof));
  }
 }
 void seedArea(Event&e,const Capture&c,Point p)const{
  if(!interruptedPlan.empty()){
   e.oldPathStart=std::max(0,tick-120);
   for(int at=e.oldPathStart;at<=tick;++at)e.oldPath.push_back({trajectory[at][1],trajectory[at][2]});
   e.oldPath.insert(e.oldPath.end(),interruptedPlan.begin(),interruptedPlan.end());
   e.deadline=tick+interruptedLife;e.visible=interruptedVisible;
  }
  if(cell.contains(p)){
   e.seedCell(cell.lo,cell.hi,cell.bottom,cell.top,cell.angle,&cell.mask,areaDiagnostics);
   e.areaEpoch=cellEpoch;e.areaHorizon=cell.horizon;
  }else{
   // 尚未建立持久区域时，保留实际当前自由分量；不能虚构一个1格区域。
   Cell before=stationaryRegion(c,p,0,1);
   e.seedCell(before.lo,before.hi,before.bottom,before.top,before.angle,&before.mask,areaDiagnostics);
   e.areaEpoch=tick;e.areaHorizon=1;
  }
 }
 void measureEarly(Event&e,const Capture&c)const{
  e.earlyTolerance=0;
  int visible=e.visible;
  if(visible<0){visible=e.decision;int life=std::clamp(e.deadline-tick,0,c.count()-1);
   int hit=c.frame(life).guardedHit(e.p,margin);
   if(hit>=0){const auto&s=c.frame(life).shapes[hit];auto seen=phaseStart.find(int64_t(s.id)*65536+s.part);
    if(seen!=phaseStart.end())visible=seen->second;}e.visible=visible;}
  int atOrigin=e.decision;
  if(!e.oldPath.empty())atOrigin=e.oldPathStart;
  else for(int k=e.decision-1;k>=std::max(0,e.decision-120);--k){
   if(std::hypot(trajectory[k][1]-e.p.x,trajectory[k][2]-e.p.y)>.01)break;atOrigin=k;}
  int first=std::max(atOrigin,visible+12);
  for(int advance=1;advance<=std::min(120,e.depart-first);++advance){
   bool safe=true;
   for(int absolute=e.depart-advance+1;absolute<=e.arrive-advance+12&&safe;++absolute){
    int relative=absolute-tick;const Frame*f=nullptr;
    if(relative>=0&&relative<c.count())f=&c.frame(relative);
    else for(const auto&past:recent)if(past.first==absolute){f=&past.second;break;}
    if(!f){safe=false;break;}
    Point q=e.pose(absolute,-advance),old=e.pose(absolute-1,-advance);
    if(!inside(q)||((relative<0||relative>=c.immune)&&f->guardedHit(q,margin,e.maximumId,&e.warnings,true,&old)>=0))safe=false;
   }
   if(!safe)break;e.earlyTolerance=advance;
  }
 }
 std::deque<std::pair<int,Frame>> recent;
 bool queuedFollow=false;Point previousPose{0,-176};
 struct Phase{size_t begin,end;Point p;bool vulnerable;};std::vector<Phase> phases;
 std::vector<Point> queue;std::vector<Event> events;std::vector<std::array<double,3>> trajectory;
 bool continuingGoal=false,goalNeedsRefresh=false;std::vector<Point> goalTail;int goalKind=0,goalEvent=-1;
 std::vector<Point> interruptedPlan;int interruptedLife=0,interruptedVisible=-1;
 std::vector<int> hitFrames;std::vector<std::pair<int,int>> hitIds;
 std::vector<std::array<double,24>> hitGeometry;
 std::vector<std::array<double,24>> hitContexts;
 struct Snapshot{int tick;Point p;std::vector<Row> rows;};std::vector<Snapshot> snapshots;
 struct LaserHint{double x,y,len,maximum,angle,speed,childSpeed,initial,width;int kind,pending;};
 std::unordered_map<int,LaserHint> laserHints;
 struct PhaseLaserHint{double x,y,angle,length,width,age,start,active,despawn,rotationLeft;};
 std::unordered_map<int,PhaseLaserHint> phaseLasers;
 std::unordered_map<int64_t,int> phaseStart;
 int visibleSince(const Shape&s)const{
  if(s.id<0)for(const auto&r:rings)if(s.id==-r.key-1)return r.birth;
  auto seen=phaseStart.find(int64_t(s.id)*65536+s.part);
  return seen==phaseStart.end()?tick:seen->second;
 }
 void observe(const Row* r,int n){observed.insert(observed.end(),r,r+n);}
 void observeAt(const Row*r,int n,Point p,bool vulnerable){size_t begin=observed.size();observe(r,n);phases.push_back({begin,observed.size(),p,vulnerable});}
 void step(double x,double y,double* output){
  Point p{x,y};Frame actual;
  dumpObserved(p);
  // 执行后端可能暂时锁住输入或推挤自机。旧队列基于上一次预期坐标，
  // 实际反馈不符时必须从实际位置重建，不能输出跨两帧的位移。
  if(tick&&length(p,position)>1e-4){queue.clear();goalTail.clear();continuingGoal=false;goalNeedsRefresh=false;}
  if(cell.valid&&queuedFollow){double dx=p.x-previousPose.x,dy=p.y-previousPose.y;
   double co=std::cos(cell.angle),si=std::sin(cell.angle),u=co*dx+si*dy,v=-si*dx+co*dy;
   cell.lo+=u;cell.hi+=u;cell.bottom+=v;cell.top+=v;
  }
  previousPose=p;
  if(phases.empty())for(const auto&r:observed)actual.add(r,level);
  else for(const auto&phase:phases)if(phase.vulnerable)for(size_t i=phase.begin;i<phase.end;++i)actual.add(observed[i],level);
#ifndef REFUGE_SCORED
  for(const auto&r:observed){int64_t key=int64_t(r.v[1])*65536+int64_t(r.v[2]);
   if(std::abs(r.v[4])<=224&&std::abs(r.v[5])<=256||r.v[3]==3||r.v[3]==11||r.v[3]==12)phaseStart.emplace(key,tick);
   auto old=history.find(key);
   if(old!=history.end()&&r.v[3]<=2&&r.v[12]==0&&r.v[16]==1&&old->second.row.v[16]==1&&r.v[11]==1&&old->second.row.v[11]==1){
    double before=std::hypot(old->second.row.v[14],old->second.row.v[15]),after=std::hypot(r.v[14],r.v[15]);
    bool knownChange=false; // 不能借未观测的加速度/相位状态豁免反应延迟。
    // 仅依据已经发生的静止转运动或明显转向识别新的可见运动阶段。
    if(before<1e-6&&after>1e-6&&!knownChange)phaseStart[key]=tick;
    if(before>1e-6&&after>1e-6){double dot=(r.v[14]*old->second.row.v[14]+r.v[15]*old->second.row.v[15])/(before*after);
     if(dot<std::cos(20*pi/180)&&!knownChange)phaseStart[key]=tick;}
   }
   if(r.v[3]==3&&r.v[12]==1)for(const auto&notice:reflectionNotices){
    const auto&b=notice.birth;
    if(int(r.v[1])==notice.parent||tick!=notice.tick)continue;
    if(std::hypot(r.v[4]-b.v[4],r.v[5]-b.v[5])>.01||
       std::abs(r.v[7]-b.v[7])>.01||std::abs(std::remainder(r.v[8]-b.v[8],360.))>.001)continue;
    phaseStart[key]=std::min(phaseStart[key],notice.visible);
   }
  }
  reflectionNotices.erase(std::remove_if(reflectionNotices.begin(),reflectionNotices.end(),
    [&](const ReflectionNotice&n){return n.tick<tick;}),reflectionNotices.end());
#endif
  // 用实测点集识别完整扩张弹环；只用于安全区的环内外身份，不补进真实碰撞。
  std::unordered_map<int64_t,Moving> motion;
#ifdef REFUGE_METRICS
  // 逐帧判定、历史仍全量更新。外推只在取视野样本或计划更新时需要。
  if(tick%3==0 || localPlanner.needsMotion())
#endif
  for(const auto &r:observed){
   int64_t key=int64_t(r.v[1])*65536+int64_t(r.v[2]);auto old=history.find(key);
   auto m=observedMotion(r,old==history.end()?nullptr:&old->second.row,old==history.end()?0:tick-old->second.tick);
   if(r.v[3]<=2&&r.v[12]==0){auto spread=directionPerceptionSpread({m.vx,m.vy});
    m.uncertaintyX=spread.x;m.uncertaintyY=spread.y;
#if defined(REFUGE_SCORED) && defined(REFUGE_ROOM)
    if(old!=history.end() && old->second.tick==tick-1 && old->second.hasPriorSpeed &&
       r.v[11]==1 && r.v[16]==1 && old->second.row.v[3]==r.v[3]){
      const double *v=old->second.row.v;
      m.arc=ObservedArc::fit(old->second.priorSpeed,{v[14],v[15]},{m.vx,m.vy});
      if(!m.resumeAt)restarts.apply(r,m.arc,p);
      if(m.arc.speed) ++trendSamples;
    }
#endif
   }
#ifndef REFUGE_SCORED
   if(synchronousObservations&&r.v[3]<=2&&r.v[12]==0&&r.v[11]==1){auto&samples=velocityObservations[key];
    auto phase=phaseStart.find(key);
    if((phase!=phaseStart.end()&&phase->second==tick)||std::hypot(m.vx,m.vy)<1e-6)samples.clear();
    while(!samples.empty()&&samples.front().first<tick-15)samples.pop_front();
    Point spread=observedLateralSpread({m.vx,m.vy},samples);
    // 只把已见去向的法向变化用于择位置信度；沿弹道的加减速不扩成一条长尾。
    // 预测中心始终是当前速度、a=0，真实判定和必要移动仍由中心预测检查。
    if(std::hypot(spread.x,spread.y)>std::hypot(m.uncertaintyX,m.uncertaintyY)){
     m.uncertaintyX=spread.x;m.uncertaintyY=spread.y;}
    samples.push_back({tick,{m.vx,m.vy}});
   }
#endif
   motion[key]=m;
  }
#ifndef REFUGE_SCORED
  fireTargets.clear();
  for(const auto&entry:motion){const auto&m=entry.second;const auto&r=m.row;
   if(r.v[12]!=5)continue;
   auto&samples=targetObservations[entry.first];
   while(!samples.empty()&&samples.front().first<tick-120)samples.pop_front();
   samples.push_back({tick,{r.v[4],r.v[5]}});
   if(r.v[11]==1){FireTarget target{r.v[6],r.v[7],{}};
    for(const auto&s:samples){auto&poses=target.observedPositions;
     if(!poses.empty()&&length(poses.back().p,s.second)<1e-9)++poses.back().count;
     else poses.push_back({s.second,1});}
    fireTargets.push_back(std::move(target));}
  }
  for(const auto&r:observed)if((r.v[12]==4||r.v[12]==6)&&r.v[3]==2){int focus=int(r.v[17]);
   if(focus!=fireFocus){fireRays.clear();fireFocus=focus;}break;}
  for(const auto&r:observed)if((r.v[12]==4||r.v[12]==6)&&r.v[3]==2&&r.v[11]==1&&r.v[13]<=2&&std::hypot(r.v[14],r.v[15])>0){
   int interval=std::max(1,int(r.v[19]));
   fireRays[int64_t(r.v[18])]={{r.v[4]-r.v[14]*r.v[13]-p.x,r.v[5]-r.v[15]*r.v[13]-p.y},
    {r.v[14],r.v[15]},r.v[6],r.v[7],std::max(0.,r.v[10])/interval,tick,interval};
  }
  for(auto i=fireRays.begin();i!=fireRays.end();){if(tick-i->second.last>i->second.interval+2)i=fireRays.erase(i);else ++i;}
  // 三角核的正增量量测“进入”，静止不重复计数；高速经过也不会因停留短而漏掉。
  // 仅用于择位的经验预期；评分仍须另行验证真实安全区关闭。
  std::array<double,FLOW_W*FLOW_H> newFlow{};
  for(const auto&entry:motion){const auto&r=entry.second.row;
   if(r.v[2]!=0||r.v[12]!=0||r.v[11]!=1||r.v[3]>2)continue;
   auto before=history.find(entry.first);bool known=before!=history.end()&&before->second.row.v[11]==1;
   double oldx=known?before->second.row.v[4]:r.v[4],oldy=known?before->second.row.v[5]:r.v[5];
   double rx=24+std::max(std::abs(r.v[6]),std::abs(r.v[7])),ry=rx;
   int xl=std::max(0,int(std::ceil((std::min(oldx,r.v[4])-rx+184)/8))),xr=std::min(46,int(std::floor((std::max(oldx,r.v[4])+rx+184)/8)));
   int yl=std::max(0,int(std::ceil((std::min(oldy,r.v[5])-ry+208)/8))),yr=std::min(50,int(std::floor((std::max(oldy,r.v[5])+ry+208)/8)));
   for(int yy=yl;yy<=yr;++yy)for(int xx=xl;xx<=xr;++xx){double qx=-184+8*xx,qy=-208+8*yy;
    auto weight=[&](double x,double y){return std::max(0.,1-std::abs(x-qx)/rx)*std::max(0.,1-std::abs(y-qy)/ry);};
    double delta=weight(r.v[4],r.v[5])-(known?weight(oldx,oldy):0);
    if(delta>0){entryFlow[yy*FLOW_W+xx]+=delta;newFlow[yy*FLOW_W+xx]+=delta;}
   }
  }
  flowHistory.emplace_back(tick,std::move(newFlow));
  while(!flowHistory.empty()&&flowHistory.front().first<=tick-120){
   for(size_t i=0;i<entryFlow.size();++i)entryFlow[i]=std::max(0.,entryFlow[i]-flowHistory.front().second[i]);
   flowHistory.pop_front();
  }
  struct Stream {bool stable=false;double span=0;};
  // 局部速度与法向坐标共同识别沿固定直线通过的弹列，不使用颜色、卡名或发射源。
  auto streamAt=[&](const Shape& shape,Point where){
   int64_t key=int64_t(shape.id)*65536+shape.part;
   auto found=motion.find(key);if(found==motion.end())return Stream{};
   const auto&m=found->second;double speed=std::hypot(m.vx,m.vy);
   int type=int(m.row.v[3]);
   if(type>2||m.row.v[12]!=0||speed<.05||std::abs(m.vr)>.02)return Stream{};

   double ux=m.vx/speed,uy=m.vy/speed,nx=-uy,ny=ux;
   double offset=nx*m.row.v[4]+ny*m.row.v[5],near=ux*where.x+uy*where.y;
   for(auto&s:stableStreams)if(tick-s.last<=120&&s.type==type&&std::abs(s.a-m.row.v[6])<=.25&&std::abs(s.b-m.row.v[7])<=.25
      &&s.ux*ux+s.uy*uy>=std::cos(.5*pi/180)&&std::abs(-s.uy*m.row.v[4]+s.ux*m.row.v[5]-s.offset)<=.25){
    s.last=tick;return Stream{true,s.span};
   }
   int count=0;double lo=1e99,hi=-1e99;
   for(const auto&entry:motion){const auto&q=entry.second;const auto&r=q.row;
    if(r.v[11]!=1||r.v[12]!=0||r.v[3]!=type||std::abs(q.vr)>.02)continue;
    if(std::abs(r.v[6]-m.row.v[6])>.25||std::abs(r.v[7]-m.row.v[7])>.25)continue;
    double v=std::hypot(q.vx,q.vy);if(v<.05||(q.vx*ux+q.vy*uy)/v<std::cos(.5*pi/180))continue;
    if(std::abs(nx*r.v[4]+ny*r.v[5]-offset)>.25)continue;
    double along=ux*r.v[4]+uy*r.v[5];
    // 仅取已见、即将经过该局部位置的弹体，不用全场远处平行弹凑数。
    if(along-near>64||near-along>120*v+16)continue;
    ++count;lo=std::min(lo,along);hi=std::max(hi,along);
   }
   double span=count?hi-lo:0;
   bool stable=count>=3&&span>=std::max(12.,6*std::max(std::abs(m.row.v[6]),std::abs(m.row.v[7])));
   if(stable)stableStreams.push_back({ux,uy,offset,m.row.v[6],m.row.v[7],span,type,tick});
   return Stream{stable,span};
  };
  std::unordered_map<int,std::vector<Moving>> clusters;
  for(const auto&e:motion){const auto&m=e.second;const auto&r=m.row;double speed=std::hypot(m.vx,m.vy);
   auto born=phaseStart.find(e.first);
   if(r.v[12]!=0||r.v[3]>2||r.v[11]!=1||speed<.05||born==phaseStart.end())continue;
   int key=born->second*1024+std::min(1023,int(std::round(speed*20)));clusters[key].push_back(m);
  }
  rings.clear();
  for(const auto&entry:clusters){const auto&points=entry.second;bool known=knownRings.count(entry.first);if(points.size()<(known?8:32))continue;
   double mx=0,my=0;for(const auto&p:points){mx+=p.row.v[4];my+=p.row.v[5];}mx/=points.size();my/=points.size();
   double xx=0,xy=0,yy=0,xz=0,yz=0;
   for(const auto&p:points){double x=p.row.v[4]-mx,y=p.row.v[5]-my,z=x*x+y*y;xx+=x*x;xy+=x*y;yy+=y*y;xz+=x*z;yz+=y*z;}
   double det=xx*yy-xy*xy;if(det<=1e-6*(xx+yy)*(xx+yy))continue;
   Ring r;r.key=entry.first;r.birth=entry.first/1024;r.count=int(points.size());r.tick=tick;
   r.x=mx+(yy*xz-xy*yz)/(2*det);r.y=my+(xx*yz-xy*xz)/(2*det);
   for(const auto&p:points)r.r+=std::hypot(p.row.v[4]-r.x,p.row.v[5]-r.y);r.r/=points.size();if(r.r<16)continue;
   double sx=0,sy=0,v2=0;std::vector<double> angles;
   for(const auto&p:points){double dx=p.row.v[4]-r.x,dy=p.row.v[5]-r.y,d=std::hypot(dx,dy),ux=dx/d,uy=dy/d;
    r.residual+=sq(d-r.r);sx+=ux;sy+=uy;angles.push_back(std::atan2(uy,ux));double v=p.vx*ux+p.vy*uy;r.vr+=v;v2+=v*v;
    double angle=p.row.v[8]*pi/180,co=std::cos(angle),si=std::sin(angle),u=ux*co+uy*si,w=-ux*si+uy*co;
    double a=std::abs(p.row.v[6]),b=std::abs(p.row.v[7]);
    double half=p.row.v[3]==0?a:p.row.v[3]==2?a*std::abs(u)+b*std::abs(w):std::hypot(a*u,b*w);
    r.width=std::max(r.width,half);
   }
   r.vr/=points.size();r.residual=std::sqrt(r.residual/points.size());
   if(r.residual>.5||v2/points.size()-r.vr*r.vr>.0025)continue;
   if(!known){
    std::sort(angles.begin(),angles.end());std::vector<double> gaps;
    for(size_t i=1;i<angles.size();++i)gaps.push_back(angles[i]-angles[i-1]);gaps.push_back(angles.front()+2*pi-angles.back());
    std::sort(gaps.begin(),gaps.end());double median=gaps[gaps.size()/2];
    // 圆弧/马蹄扇本来就有大开口。只有角间距近均匀、真正闭合的整圈才建立环内外身份。
    if(median<=0||gaps.back()>1.6*median||gaps.back()>pi/9)continue;
   }
   if(known){const auto&old=knownRings[r.key];int dt=tick-old.tick;if(dt>0){r.vx=(r.x-old.x)/dt;r.vy=(r.y-old.y)/dt;}}
   knownRings[r.key]=r;rings.push_back(r);if(tick%30==0)ringSamples.push_back(r);
  }
  bool justClosed=false;for(auto &e:events){
   // 同一批固定站位必须在整个观察窗口中存活，不能让候选点任意绕弹。
   // 每次落点的区间都从本次场重新建立；不复制父区间，不累计删格。
   if(e.regionClosed<0&&tick>e.decision&&tick<=e.decision+120&&!e.stationaryCell.empty())
    if(!e.survives(actual,margin,tick))e.regionClosed=tick;
   // 排除预测错报：只有决策时已出现的真实弹体后来确实占据旧站位才确认本次必须离开。
   Point oldPose=e.oldPose(tick),oldBefore=e.oldPose(tick-1);
   if(e.pointClosed<0&&tick>=e.depart&&tick<=e.depart+120&&actual.hit(oldPose,e.maximumId,&e.warnings)>=0)e.pointClosed=tick;
   if(e.closed<0&&tick>=e.depart&&tick<=e.depart+120){int hit=actual.guardedHit(oldPose,margin,e.maximumId,&e.warnings,true,&oldBefore);
     if(hit>=0){e.closed=tick;justClosed=true;const auto&s=actual.shapes[hit];e.causeId=s.id;e.causePart=s.part;int64_t key=int64_t(s.id)*65536+s.part;
     auto born=phaseStart.find(key);if(born!=phaseStart.end())e.warning=tick-born->second;
     if(s.id>e.maximumId)for(const auto&w:e.warnings){int64_t warningKey=int64_t(w.v[1])*65536+int64_t(w.v[2]);auto seen=phaseStart.find(warningKey);
      if(seen!=phaseStart.end())e.warning=std::max(e.warning,tick-seen->second);}
     if(!e.areaBaseline.empty())for(const auto&past:recent)
      if(past.first>=std::max(e.decision,e.closed-12)&&past.first<e.closed)e.measureArea(past.second,margin,past.first);
    }}
   if(!e.areaBaseline.empty()&&e.closed>=0&&tick>=e.closed&&tick<=e.closed+12)e.measureArea(actual,margin,tick);
   if(tick>=e.depart&&tick<=e.depart+120&&e.closed>=0){
    // 检查局部所有接触者：平行弹列后还有横切孤立弹时，不能被边界标签遮掉。
    std::vector<int> nearby;
    for(int cy=actual.celly(e.p.y-margin);cy<=actual.celly(e.p.y+margin);++cy)
     for(int cx=actual.cellx(e.p.x-margin);cx<=actual.cellx(e.p.x+margin);++cx)
      for(int i:actual.cells[cy*Frame::NX+cx])nearby.push_back(i);
    std::sort(nearby.begin(),nearby.end());nearby.erase(std::unique(nearby.begin(),nearby.end()),nearby.end());
    for(int i:nearby){const auto&s=actual.shapes[i];if(s.id>e.maximumId)continue;
     bool contact=false;for(int dx=-1;dx<=1;++dx)for(int dy=-1;dy<=1;++dy)
      if(s.hit(e.p.x+dx*margin,e.p.y+dy*margin))contact=true;
     if(!contact||(s.type==9&&actual.masked(s.id,e.p.x,e.p.y)))continue;
     auto stream=streamAt(s,e.p);
     if(stream.stable){++e.streamContacts;e.streamSpan=std::max(e.streamSpan,stream.span);}
     else ++e.intruderContacts;
    }
   }
   if(e.closed<0&&tick>=e.depart&&tick<=e.depart+120)for(const auto&r:rings)
    if(std::find(e.rings.begin(),e.rings.end(),r.key)!=e.rings.end()){
     Frame wall;wall.add(r.at(),level);if(wall.guardedHit(oldPose,margin)>=0){e.closed=tick;e.warning=tick-r.birth;e.envelopeClosure=true;justClosed=true;break;}}
   if(tick>e.depart&&tick<=e.arrive+132){
    for(int delay=1;delay<=e.delayTolerance;++delay){
     if(tick>e.arrive+delay+12)continue;
     Point delayed=e.pose(tick,delay),before=e.pose(tick-1,delay);
     if(!inside(delayed)||actual.guardedHit(delayed,margin,e.maximumId,&e.warnings,true,&before)>=0){e.delayTolerance=delay-1;break;}
    }
   }
   if(tick>e.depart&&tick<=e.arrive&&!commands.empty()&&commands.back().event==int(&e-events.data())){
    double dx=x-commands.back().p.x,dy=y-commands.back().p.y,l=std::hypot(dx,dy);
    if(l>.001){double edges[2]={32,32};
     for(int sign:{-1,1}){int side=sign>0?1:0;
      for(double d=.25;d<=32;d+=.25){Point q{x-sign*dy/l*d,y+sign*dx/l*d};
       if(!inside(q)||actual.guardedHit(q,margin)>=0){edges[side]=std::max(0.,d-.25);break;}}
      e.traversalEdges[side]=std::min(e.traversalEdges[side],edges[side]);
     }
     // 按实际走过的路程累计局部控制精度；不把全屏密度、弹速或发射源乘进来。
     // 通道随时间改变，因此横切弹的速度与叠波密度通过每帧可用宽度产生影响。
     double width=edges[0]+edges[1],sigma=std::max(.25,margin);
     e.routeWork+=l/std::max(.01,playerMotion.slow*playerMotion.rate)*sq(2*sigma/(width+2*sigma));
     e.actualDistance+=l;++e.movementSamples;
    }
   }
   // 落脚精度取到达后15帧的短期可停留范围；60/120帧用于后续规划。
   // 下一波关闭这里应产生下一次必要操作，不能倒算成这次落脚必须选窄缝。
   // 只有实际执行的下一次换位结束观察，未执行的计划不是离开。
   if(tick>=e.arrive&&tick<e.arrive+15){
    bool stillHere=true;
    for(const auto&later:events)if(later.executed&&later.depart>e.depart&&tick>later.depart){stillHere=false;break;}
    if(stillHere){
     for(int axis=0;axis<2;++axis)for(int sign:{-1,1}){
      int slot=axis*2+(sign>0?1:0);double bound=e.edges[slot];
      // 落点进入同一安全区的跟随后，量测邻域也随真实自机移动；不能继续量早已离开的旧点。
      for(double d=.25;d<=bound;d+=.25){Point q{x,y};if(axis)q.y+=sign*d;else q.x+=sign*d;
       if(!inside(q)||actual.guardedHit(q,margin)>=0){e.edges[slot]=std::max(0.,d-.25);break;}
      }
     }
    }
   }
  }
#endif
  bool shifted=false;for(const auto&phase:phases)if(phase.p.x!=p.x||phase.p.y!=p.y){shifted=true;break;}
  // 同一实体若在一个宿主帧内检查多次，也须保持各次位移上下文独立。
  for(const auto&r:observed)if(r.v[3]==15){shifted=true;break;}
  int h=-1;Row hitRow{},hitContext{};Point hitPoint=p;bool hasContext=false;
  auto keepHit=[&](const Frame&f,int index,Point where){hitRow=f.shapes[index].row;hitPoint=where;
   auto context=f.volumeContexts.find(int(hitRow.v[1]));if(context!=f.volumeContexts.end()){hitContext=context->second;hasContext=true;}};
  if(!shifted){h=actual.observedHit(p);if(h>=0)keepHit(actual,h,p);}
  else for(const auto&phase:phases){if(!phase.vulnerable)continue;Frame test;for(size_t i=phase.begin;i<phase.end;++i)test.add(observed[i],level);
   h=test.observedHit(phase.p);if(h>=0){keepHit(test,h,phase.p);break;}}
  if(h>=0){++collisions;hitFrames.push_back(tick);hitIds.push_back({tick,int(hitRow.v[1])});
   std::array<double,24> detail;detail[0]=tick;detail[1]=hitPoint.x;detail[2]=hitPoint.y;detail[3]=h;
   std::copy(hitRow.v,hitRow.v+20,detail.begin()+4);hitGeometry.push_back(detail);}
  if(h>=0&&hasContext){std::array<double,24> detail;detail[0]=tick;detail[1]=hitPoint.x;detail[2]=hitPoint.y;detail[3]=h;
   std::copy(hitContext.v,hitContext.v+20,detail.begin()+4);hitContexts.push_back(detail);}
  bool marginHit=false;
  if(!shifted)marginHit=actual.guardedHit(p,margin)>=0;
  else for(const auto&phase:phases){if(!phase.vulnerable)continue;Frame test;for(size_t i=phase.begin;i<phase.end;++i)test.add(observed[i],level);
   if(test.guardedHit(phase.p,margin)>=0){marginHit=true;break;}}
  if(marginHit)++marginCollisions;
  trajectory.push_back({double(tick),x,y});
#ifndef REFUGE_SCORED
  if(!queue.empty()&&protection<=1){
   // 三帧择位间隔内也使用当帧已观测速度重验下一步；仍然取a=0。
   // 速度已经改变时不能继续盲走旧队列，直到实际侵入容错范围才发现。
   Frame imminent;
   for(const auto&entry:motion){const auto&m=entry.second;Row r=m.row;int type=int(r.v[3]);
    if((type>2&&type!=5)||r.v[12]!=0)continue;
    r.v[4]+=m.vx;r.v[5]+=m.vy;r.v[8]+=m.vr;imminent.add(r,level);
   }
   if(imminent.guardedHit(queue.front(),margin,INT32_MAX,nullptr,true,&p)>=0){
    if(!continuingGoal){goalTail.clear();goalKind=queueKind;goalEvent=queueEvent;}
    goalTail.insert(goalTail.begin(),queue.begin(),queue.end());
    continuingGoal=true;queue.clear();++imminentReplans;
   }
  }
#endif
#if defined(REFUGE_SCORED) && defined(REFUGE_ROOM)
  localPlanner.stream.begin(p);
#endif
  // 只保存本局观测。分部、激活状态或连续性改变后重新积累速度样本。
  for(const auto &r:observed){
   int64_t key=int64_t(r.v[1])*65536+int64_t(r.v[2]);
#if defined(REFUGE_SCORED) && defined(REFUGE_ROOM)
   localPlanner.cycle.add(r,tick);
   auto &h=history[key];
   const auto *v=h.row.v;
   bool active=r.v[3]<=2 && r.v[12]==0 && r.v[11]==1 && r.v[16]==1;
   bool adjacent=active && h.tick==tick-1 && v[3]==r.v[3] && v[12]==0 && v[11]==1 && v[16]==1;
   if(adjacent && h.hasPriorSpeed && !bulletTiming(r.v))
    restarts.observe(r,h.priorSpeed,{v[14],v[15]},key,p);
   if(active){
    Point current{r.v[14],r.v[15]};
    if(!adjacent || std::hypot(current.x-v[14],current.y-v[15])>.65)
     localPlanner.stream.detect(tick,{r.v[4]-current.x,r.v[5]-current.y},current,!adjacent);
   }
   h.hasPriorSpeed=adjacent;
   h.priorSpeed={v[14],v[15]};
   h.row=r;h.tick=tick;
#else
   history[key]={r,double(tick)};
#endif
  }
#if defined(REFUGE_SCORED) && defined(REFUGE_ROOM)
  // 空帧也要推进采样，避免已消失的周期继续影响像素危险分。
  localPlanner.cycle.finish(tick);
#endif
  // 逐帧换编号时，失效历史会远多于场上对象。只在大量堆积时提早回收已断采的键。
  int retention=300;
#ifdef REFUGE_ROOM
  if(history.size()>std::max<size_t>(16000,observed.size()*8)) retention=24;
#endif
  if(tick%retention==0) {
   for(auto i=history.begin(); i!=history.end();) {
    if(i->second.tick<tick-retention) {
     velocityObservations.erase(i->first);targetObservations.erase(i->first);i=history.erase(i);
    }else ++i;
   }
  }
#ifdef REFUGE_SCORED
  ++decisions;
  queueKind=0;queueEvent=-1;
  queue.push_back(localPlanner.step(p,motion,level,margin,phaseLasers));
#else
  if(queue.empty()){
   ++decisions;
   queueKind=0;queueEvent=-1;
   Capture forecast(level);forecast.margin=margin;forecast.preferenceFromPrediction=true;forecast.immune=std::max(0,int(std::ceil(protection)));constexpr int H=120;forecast.rows.reserve(motion.size()*(H+1));
   // a=0，不从速度变化推测加速度，也不加入人为速度/方向扩张。
   forecast.barriers.resize(H+1);
   std::unordered_map<int,std::vector<Row>> laserParents;
   std::vector<std::vector<Row>> reflected(H+1);std::vector<Row> reflectionWarnings;
   for(const auto&entry:laserHints){int id=entry.first;const auto&hint=entry.second;
    auto found=motion.find(int64_t(id)*65536);if(found==motion.end())continue;
    struct Segment{double x,y,len,maximum,angle,speed,width;int id,pending,kind,birth;};
    std::vector<Segment> segments{{hint.x,hint.y,hint.len,hint.maximum,hint.angle,hint.speed,hint.width,id,hint.pending,hint.kind,-1}};
    auto geometry=[&](const Segment&s){Row r=found->second.row;
     r.v[1]=s.id;r.v[4]=float(s.x+std::cos(s.angle)*s.len*.1);r.v[5]=float(s.y+std::sin(s.angle)*s.len*.1);
     r.v[6]=r.v[14]=0;r.v[7]=s.len*.8;r.v[8]=double(float(s.angle))*180/pi;r.v[15]=s.width;r.v[11]=s.len>16&&s.width>0?1:0;return r;};
    laserParents[id].push_back(found->second.row);
    for(int k=1;k<=H;++k){size_t count=segments.size();
     for(size_t i=0;i<count;++i){auto&s=segments[i];
      if(s.pending>0){double hx=s.x+std::cos(s.angle)*s.len,hy=s.y+std::sin(s.angle)*s.len;std::vector<double> angles;
       if(hx< -192||hx>=192)angles.push_back(std::remainder(-s.angle-pi,2*pi));
       if(s.kind!=0x8000000&&(hy>224||(hy<=-224&&s.kind==0x400)))angles.push_back(-s.angle);
       if(!angles.empty()){s.pending=0;for(double angle:angles){
        Segment child{double(float(hx)),double(float(hy)),hint.initial,hint.maximum,angle,hint.childSpeed,hint.width,
                      0x10000000+id*4+int(segments.size()),0,0,k};
        auto parentSeen=phaseStart.find(int64_t(id)*65536);
        if(parentSeen!=phaseStart.end())phaseStart[int64_t(child.id)*65536]=parentSeen->second;
        Row warning=geometry(child);warning.v[1]=id;warning.v[11]=0;warning.v[12]=3;
        warning.v[7]=hint.maximum+H*hint.childSpeed;reflectionWarnings.push_back(warning);
        segments.push_back(child);
       }}
      }
     }
     for(auto&s:segments){if(s.len<s.maximum)s.len=std::min(s.maximum,s.len+s.speed);
      else{s.x=float(s.x+std::cos(s.angle)*s.speed);s.y=float(s.y+std::sin(s.angle)*s.speed);}
      Row r=geometry(s);if(s.id==id)laserParents[id].push_back(r);else{
       reflected[k].push_back(r);
       if(k==s.birth){bool known=false;
        for(const auto&n:reflectionNotices)if(n.parent==id&&n.tick==tick+k&&
          std::abs(std::remainder(n.birth.v[8]-r.v[8],360.))<.001){known=true;break;}
        if(!known)reflectionNotices.push_back({r,tick+k,phaseStart[int64_t(s.id)*65536],id});
       }
      }
     }
    }
   }
   for(const auto&rows:reflected)if(!rows.empty()&&firstReflectionPrediction<0)firstReflectionPrediction=tick;
   auto appendForecast=[&](int begin,int end){for(int k=begin;k<end;++k){forecast.starts.push_back(forecast.rows.size());
    for(const auto &entry:motion){const auto&m=entry.second;Row r=m.row;
     if(m.expired(k)||m.paused(k))continue;
     auto phaseLaser=phaseLasers.find(int(r.v[1]));
     if(phaseLaser!=phaseLasers.end()&&r.v[3]==3){
      const auto&h=phaseLaser->second;
      // 完整可见预警不是预热时实际的短判定；不能另添一束提前激活的光柱。
      if(r.v[12]==3){r.v[11]=0;forecast.rows.push_back(r);continue;}
      double age=h.age+k,angle=h.angle+m.vr*std::min(double(k),h.rotationLeft);
      bool full=age>h.start&&age<=h.start+h.active;
      double drawWidth=h.width;
      if(age<=h.start)drawWidth=age>h.start-30?age*h.width/h.start:1.2;
      if(age>h.start+h.active)drawWidth=h.width*(1-(age-h.start-h.active)/h.despawn);
      double len=full?h.length:std::max(0.,drawWidth/2),offset=full?0:(h.length-len)/2;
      r.v[4]=h.x+std::cos(angle*pi/180)*offset;r.v[5]=h.y+std::sin(angle*pi/180)*offset;
      r.v[6]=r.v[14]=0;r.v[7]=len;r.v[8]=angle;r.v[15]=h.width/2;
      r.v[11]=age>=h.start&&age<h.start+h.active+h.despawn?1:0;
      forecast.rows.push_back(r);continue;
     }
     if(r.v[3]==15){auto parent=motion.find(int64_t(r.v[1])*65536+2);if(parent!=motion.end()){
       double dx=parent->second.vx*k/(2./3),dy=-parent->second.vy*k/(2./3);
       r.v[6]+=dx;r.v[7]+=dy;r.v[8]+=dx;r.v[14]+=dy;
      }r.v[16]=1;forecast.rows.push_back(r);continue;}
     auto laser=laserParents.find(int(r.v[1]));
     if(laser!=laserParents.end()&&r.v[2]==0){forecast.rows.push_back(laser->second[k]);continue;}
     r=extrapolateObserved(m,k);
     // 使魔已到位且带明确倒计时的射月预警，属于当前已经看见的信息。
     if(r.v[12]==3&&r.v[3]==3&&r.v[17]==1&&k>=r.v[16]){r.v[11]=1;r.v[12]=1;}
     // 旋转预警的完整已见线段用于保守规划，不能冻结为永不激活的短段。
     if(r.v[12]==3&&r.v[3]==3&&r.v[17]==2&&std::abs(m.vr)>.05){r.v[11]=1;r.v[12]=1;}
     forecast.rows.push_back(r);
    }
   }};
   // 多方向长光段围出的宽通道：跟踪同一竖向自由区，而非等待其中某个点失效。
   // 要求连续区间相交、足够宽且整条慢速路线通过容错检查；普通侵入弹截断后回退换位规划。
   int laserCount=0;double ax=0,ay=0,ceiling=playerMotion.top;
   for(const auto&e:motion){const auto&r=e.second.row;
    if(r.v[12]==2)ceiling=std::min(ceiling,r.v[5]-8);
    if(r.v[3]==3&&r.v[11]==1&&r.v[7]>48){++laserCount;ax+=std::cos(r.v[8]*pi/90);ay+=std::sin(r.v[8]*pi/90);}}
   bool laneCandidate=margin>0&&laserCount>=8&&std::hypot(ax,ay)/laserCount<.9&&p.y<=ceiling;
   // 离散圆环本身并不把普通弹场分成不连通区域。只在连续激光通道内
   // 维护环内外身份，不能把荷取螺旋中的稀疏圆弧补成逼迫向Boss逃跑的实心墙。
   if(laneCandidate)for(int k=0;k<=H;++k)for(const auto&r:rings)forecast.barriers[k].push_back(r.at(k));
   bool laneFollowing=false;
   bool wantSetup=!setupComplete&&!setupAbandoned&&length(p,setupGoal)>.01;
   int initialForecast=H+1;
   appendForecast(0,initialForecast);forecast.starts.push_back(forecast.rows.size());
   for(int k=0;k<=H;++k)for(const auto&r:reflected[k])forecast.barriers[k].push_back(r);
   // 粗粒度初始择位从实际起点步行到达；不是瞬移，也不是按卡名指定安定点。
   // 有已激活来弹后不再强行追求预设区域，交回反应规划。
   bool setupMoving=false;
   if(wantSetup){
    bool attack=false;for(const auto&r:observed)if(r.v[11]==1&&(r.v[12]==0||r.v[12]==1)){attack=true;break;}
    if(attack)setupAbandoned=true;
    else{
     int reaction=std::max(0,12-tick);auto path=playerMotion.route(p,setupGoal,true);int move=int(path.size()),arrive=reaction+move;
     Point end=path.empty()?p:path.back();
     if(arrive<H-12&&forecast.inputPath(p,path,reaction)&&forecast.life(end,arrive,12)==12){
      queue.assign(reaction,p);queue.insert(queue.end(),path.begin(),path.end());
      setupFrames=int(queue.size());setupComplete=true;setupMoving=true;queuedFollow=false;queueKind=5;
     }else setupAbandoned=true;
    }
   }else if(!wantSetup&&length(p,setupGoal)<=.01)setupComplete=true;
   // 同一份新观测只建一次安全区。旧路线只更新其区域/通道时间窗。
   std::unique_ptr<SafetyRegions> decisionAtlas;
   auto regions=[&]() -> const SafetyRegions& {if(!decisionAtlas)decisionAtlas=std::make_unique<SafetyRegions>(forecast,p);return *decisionAtlas;};
   bool resumingGoal=false;
   if(!setupMoving&&continuingGoal&&goalKind==1&&goalEvent>=0&&!events[goalEvent].executed&&tick<=events[goalEvent].depart){
    // a=0的预测随当前速度更新。尚未起步时，旧的接触时刻若已经顺延，
    // 就撤掉旧计划重新判断；不能将减速前的预警冻结成一次无必要的移动。
    int updatedLife=forecast.nominalLife(p,0,H);
    if(tick+updatedLife>events[goalEvent].deadline+3){
     continuingGoal=false;goalNeedsRefresh=false;goalTail.clear();goalEvent=-1;
    }
   }
   if(!setupMoving&&continuingGoal){
    if(goalTail.empty()){
     if(goalEvent>=0)measureEarly(events[goalEvent],forecast);
     continuingGoal=false;goalNeedsRefresh=false;
     if(forecast.life(p,0,H)==H){cell=stationaryRegion(forecast,p,0,H);cellEpoch=tick;}
    }else{
     bool waitingToStart=goalEvent>=0&&tick<events[goalEvent].depart;
     int validationEnd=std::min(H,int(goalTail.size())+(waitingToStart||goalNeedsRefresh?60:15));
     std::vector<Point> remaining=goalTail;remaining.resize(validationEnd,goalTail.back());
     RegionCorridors certificate(regions(),p,remaining);bool safe=certificate.valid();int invalidAt=-1;
     if(!safe)invalidAt=certificate.firstInvalid(0,remaining.size());
     int wait=safe?0:regionReaction(forecast,remaining),visible=tick+wait-12;
     if(!safe&&waitingToStart)goalNeedsRefresh=true;
     // 对新出现的威胁，反应期间沿原定路线走，不能瞬间停车来偷掉反应时间。
     if(!safe&&wait>0&&invalidAt>wait){
      int n=std::min({3,wait,int(goalTail.size())});
      queue.assign(goalTail.begin(),goalTail.begin()+n);goalTail.erase(goalTail.begin(),goalTail.begin()+n);
      queueKind=goalKind;queueEvent=goalEvent;queuedFollow=false;resumingGoal=true;
      if(goalKind==6||goalKind==7)recordAreaProof(wait,goalKind==6,invalidAt-1);
     }
     if(safe&&(goalKind==1||goalKind==2)&&!goalTail.empty()){
      const auto&atlas=regions();int reaction=regionReaction(forecast,goalTail);
      // 更新通道证书不等于重做优化。总代价未变坏且等待也不更便宜时，
      // 继续已选区域路线；新威胁使费用增加或当前宽区可等时才重新搜索。
      auto current=measureRegionPlan(forecast,atlas,p,goalTail,nullptr,1e99,reaction);
      auto holding=measureRegionPlan(forecast,atlas,p,{p},nullptr,1e99,reaction);
      bool changedCost=current.cost>=1e98||current.cost>goalPlanCost+1e-6||holding.cost<current.cost-1e-7;
      auto refined=changedCost?chooseRegion(forecast,p,reaction,&goalTail,&atlas):RegionPlan{};
      goalPlanCost=current.cost;

      if(!refined.path.empty()&&refined.cost<refined.previousCost-1e-7){
       goalPlanCost=refined.cost;
       bool changed=refined.path.size()!=goalTail.size();
       for(size_t k=0;!changed&&k<goalTail.size();++k)changed=length(refined.path[k],goalTail[k])>1e-5;
       if(changed){Point oldGoal=goalTail.back(),newGoal=refined.path.back();
        regionRefinements.push_back({double(tick),double(reaction),refined.previousCost,refined.cost,
          regionExposure(atlas,horizonPath(forecast,goalTail)),regionExposure(atlas,horizonPath(forecast,refined.path)),oldGoal.x,oldGoal.y,newGoal.x,newGoal.y,refined.area});
        goalTail=std::move(refined.path);goalRegion=std::move(refined.region);
        if(goalEvent>=0){auto&e=events[goalEvent];e.q=goalTail.back();e.arrive=tick+int(goalTail.size());e.life=refined.end-int(goalTail.size());e.recordedPath.clear();
         if(e.executed){for(int at=e.depart+1;at<=tick;++at)e.recordedPath.push_back({trajectory[at][1],trajectory[at][2]});
          e.recordedPath.insert(e.recordedPath.end(),goalTail.begin(),goalTail.end());
         }else{int first=0;while(first<int(goalTail.size())&&length(goalTail[first],p)<.01)++first;
          e.depart=tick+first;e.p=p;e.recordedPath.assign(goalTail.begin()+first,goalTail.end());}
        }
       }
      }
     }
     bool onlyHolding=std::all_of(goalTail.begin(),goalTail.end(),[&](Point q){return length(p,q)<.01;});
     if(safe&&onlyHolding){
      // 已进入可持续停留的缝，原落点不再是必须完成的位移任务。
      // 新威胁令原路线失效时仍走下面的反应流程，不能用此分支瞬间停车。
      if(goalEvent>=0){auto&e=events[goalEvent];e.arrive=std::max(e.depart,tick);e.q=p;e.recordedPath.clear();
       for(int at=e.depart+1;at<=tick;++at)e.recordedPath.push_back({trajectory[at][1],trajectory[at][2]});
       if(e.executed)measureEarly(e,forecast);
      }
      continuingGoal=false;goalNeedsRefresh=false;goalTail.clear();
      cell=stationaryRegion(forecast,p,0,H);cellEpoch=tick;
     }else if(safe){int n=std::min(3,int(goalTail.size()));queue.assign(goalTail.begin(),goalTail.begin()+n);
      goalTail.erase(goalTail.begin(),goalTail.begin()+n);queueKind=goalKind;queueEvent=goalEvent;
      queuedFollow=false;resumingGoal=true;
      if(goalKind==2)followingFrames+=n;
      if(goalKind==6||goalKind==7)recordAreaProof(0,goalKind==6,validationEnd);
     }else if(!resumingGoal){
      if(wait>0){++late;lateDiagnostics.push_back({tick,3,invalidAt,wait,-1,-1,visible});}
      interruptedPlan=goalTail;interruptedLife=invalidAt;interruptedVisible=visible;
      if(goalEvent>=0){auto&e=events[goalEvent];e.arrive=std::max(e.depart,tick);e.q=p;e.recordedPath.clear();
       for(int at=e.depart+1;at<=tick;++at)e.recordedPath.push_back({trajectory[at][1],trajectory[at][2]});
       e.earlyTolerance=0;if(e.executed)measureEarly(e,forecast);
      }
      continuingGoal=false;goalNeedsRefresh=false;goalTail.clear();
     }
    }
   }
   if(!setupMoving&&!resumingGoal){
   if(laneCandidate){
    double lo,hi;bool ok=forecast.frame(0).verticalBand(p,margin,ceiling,lo,hi)&&hi-lo>=1;
    Point q=p;std::vector<Point> path;int wait=laneActive?0:12;
    for(int k=1;ok&&k<H;++k){const auto&f=forecast.frame(k);Point from=q;
     if(k<=wait){if(f.guardedHit(q,margin)>=0)ok=false;path.push_back(q);continue;}
     if(f.guardedHit(q,margin)>=0){bool found=false;
      for(int sign:{-1,1}){Point test=playerMotion.step(q,0,sign);
       if(test.y>=lo&&test.y<=hi&&f.guardedHit(test,margin)<0){q=test;found=true;break;}}
      if(!found){ok=false;break;}}
     double low,high;if(!f.verticalBand(q,margin,ceiling,low,high)||high-low<1){ok=false;break;}
     double overlap=std::max(0.,std::min(hi,high)-std::max(lo,low));
     if(overlap<.5*std::min(hi-lo,high-low)){ok=false;break;}
     double target=(low+high)/2;q=playerMotion.toward(from,{from.x,target});
     if(q.y<low||q.y>high||f.guardedHit(q,margin)>=0){ok=false;break;}
     path.push_back(q);lo=low;hi=high;
    }
    if(ok){int reaction=regionReaction(forecast,path);auto selected=chooseRegion(forecast,p,reaction,&path,&regions());
     if(!selected.path.empty()){path=selected.path;path.resize(selected.end-1,path.back());int n=std::min(3,int(path.size()));
      queue.assign(path.begin(),path.begin()+n);followingFrames+=n;laneFollowing=true;
      goalTail.assign(path.begin()+n,path.end());continuingGoal=!goalTail.empty();goalKind=2;goalEvent=-1;goalNeedsRefresh=false;goalPlanCost=selected.cost;
     }
    }
   }
   laneActive=laneFollowing;
   if(laneCandidate&&!laneFollowing){
    // 环形轮廓只能辅助连续通道的跟随。跟随不可用时回到真实弹体，
    // 不能把离散弹之间的安全空隙补成迫使自机行动的实心墙。
    int identity=forecast.frame(0).guardedHit(p,margin);
    if(identity>=0&&forecast.frame(0).shapes[identity].id<0){
     const auto&s=forecast.frame(0).shapes[identity];int contact=H,react=0;
     for(int k=0;k<H;++k)if(k>=forecast.immune){int h=forecast.frame(k).guardedHit(p,margin,INT32_MAX,nullptr,true);
      if(h>=0){contact=k;react=std::clamp(visibleSince(forecast.frame(k).shapes[h])+12-tick,0,12);break;}}
     if(contact>react)identityDiagnostics.push_back({tick,4,s.id,0,contact,react,visibleSince(s)});
    }
    for(auto&rows:forecast.barriers)rows.erase(std::remove_if(rows.begin(),rows.end(),[](const Row&r){return r.v[1]<0;}),rows.end());
    forecast.cache.clear();decisionAtlas.reset();
   }
   RegionPlan idlePlan;bool idleRegionMove=false;
   if(!laneFollowing){
    std::vector<Point> holding{p};const auto&atlas=regions();
    auto incumbent=measureRegionPlan(forecast,atlas,p,holding);
    // 只有数学下界已证明任何非零输入都更贵，才省去区域搜索。
    // 等待同样计入区域面积、输出和停留代价，没有“不碰撞即直接等”的旁路。
    double moveLower=1e99;int oldDirection=commands.empty()||!(commands.back().input&240)?4:commands.back().input;
    for(bool focus:{true,false})for(int dy=-1;dy<=1;++dy)for(int dx=-1;dx<=1;++dx){
     Point q=playerMotion.step(p,dx,dy,focus);double d=length(p,q);if(d<=.01)continue;
     int dir=playerMotion.keys(p,q);
     moveLower=std::min(moveLower,d/20+.25*__builtin_popcount(unsigned(dir&240))/60+.5*(__builtin_popcount(unsigned(dir&~oldDirection&240))+int(bool((dir^oldDirection)&4))));}
    if(incumbent.cost>moveLower+1e-7){
     if(initialForecast==61){forecast.starts.pop_back();appendForecast(61,H+1);forecast.starts.push_back(forecast.rows.size());initialForecast=H+1;}
     const auto&full=regions();int reaction=regionReaction(forecast,holding);
     idlePlan=chooseRegion(forecast,p,reaction,&holding,&full);
     idleRegionMove=idlePlan.cost<idlePlan.previousCost-1e-7&&std::any_of(idlePlan.path.begin(),idlePlan.path.end(),[&](Point q){return length(q,p)>.01;});
    }
   }
   if(laneFollowing){queuedFollow=true;queueKind=2;}
   else if(!idleRegionMove&&forecast.unmaskedLife(p,61)==61){
    if(forecast.count()>H&&forecast.life(p,0,H)==H){
     cell=stationaryRegion(forecast,p,0,H);cellEpoch=tick;areaFollowing=false;}
    queue.assign(3,p);
    if(!interruptedPlan.empty()){
     // 停步也可能是必须做的避弹操作。确认对象是“继续原路线会碰到什么”，
     // 而不是远处某块自由空间是否被占据。
     Event e=baseEvent(forecast,p,p,0,interruptedLife,0);e.kind=1;
     seedArea(e,forecast,p);e.baseline(forecast.frame(0),margin);measureEarly(e,forecast);
     e.executed=length(p,interruptedPlan.front())>.01;
     events.push_back(e);queueEvent=int(events.size())-1;queueKind=1;
    }
   }
   else {
   if(initialForecast==61){forecast.starts.pop_back();appendForecast(61,H+1);forecast.starts.push_back(forecast.rows.size());}
   int life=forecast.life(p,0,H);
   bool following=false;
   if(life>0&&life<=60){
    const auto &f=forecast.frame(life);int hit=f.guardedHit(p,margin);
    if(hit>=0){const auto &s=f.shapes[hit];int64_t key=int64_t(s.id)*65536+s.part;auto found=motion.find(key);
     if(found!=motion.end()){
      const auto &m=found->second;double tx=0,ty=0;bool boundary=false;
      double a=std::abs(m.row.v[6]),b=std::abs(m.row.v[7]);
      if(s.type==3||s.type==4||s.type==11||s.type==12||((s.type==1||s.type==2)&&std::max(a,b)>8*std::max(1.,std::min(a,b)))){
       tx=s.co;ty=s.si;if((s.type==1||s.type==2||s.type==11)&&b>a){tx=-s.si;ty=s.co;}boundary=true;
       if(s.type==4){tx=m.row.v[6]-m.row.v[4];ty=m.row.v[7]-m.row.v[5];double l=std::hypot(tx,ty);if(l>0){tx/=l;ty/=l;}}
      }else if(s.type==0||s.type==2||s.type==6){
       // 普通弹构成的长排：在当前位置附近检验共线和同运动，不能按发弹源归组。
       std::vector<Point> cluster;double sx=0,sy=0;
       for(const auto&e:motion){const auto&v=e.second;if(v.row.v[11]!=1||v.row.v[12]!=0||v.row.v[3]!=m.row.v[3])continue;
        if(std::hypot(v.vx-m.vx,v.vy-m.vy)>.1||std::hypot(v.row.v[4]-m.row.v[4],v.row.v[5]-m.row.v[5])>64)continue;
        cluster.push_back({v.row.v[4],v.row.v[5]});sx+=v.row.v[4];sy+=v.row.v[5];
       }
       if(cluster.size()>=3){sx/=cluster.size();sy/=cluster.size();double xx=0,xy=0,yy=0;
        for(auto q:cluster){xx+=sq(q.x-sx);yy+=sq(q.y-sy);xy+=(q.x-sx)*(q.y-sy);}
        double theta=.5*std::atan2(2*xy,xx-yy),trace=xx+yy,delta=std::hypot(xx-yy,2*xy);
        double major=(trace+delta)/2,minor=(trace-delta)/2;
        if(major>144&&major>64*std::max(.01,minor)){tx=std::cos(theta);ty=std::sin(theta);boundary=true;}
       }
      }
      if(boundary){
       double vx=m.vx,vy=m.vy;
       // 转动边界只跟随其在本地的法向位移；沿边界的高速滑动不迫使自机移动。
       double omega=m.vr*pi/180;vx-=omega*(p.y-m.row.v[5]);vy+=omega*(p.x-m.row.v[4]);
       double along=vx*tx+vy*ty;vx-=along*tx;vy-=along*ty;
       double speed=std::hypot(vx,vy);Point end{p.x+vx*(H-1),p.y+vy*(H-1)};
       if(speed>1e-6&&speed<=playerMotion.slow*playerMotion.rate&&inside(end)){
        Point q=p;std::vector<Point> path;int reaction=regionReaction(forecast,{p});
        for(int k=1;k<H;++k){if(k>reaction)q=playerMotion.toward(q,{p.x+boundaryRemainder.x+vx*k,p.y+boundaryRemainder.y+vy*k});path.push_back(q);}
        auto proposed=measureRegionPlan(forecast,regions(),p,path,nullptr,1e99,reaction);
        // 跟随只提供另一条区域路线，不能跳过综合代价覆盖更便宜的宽区方案。
        bool useSelected=!idlePlan.path.empty()&&idlePlan.cost<proposed.cost;
        const auto&selected=useSelected?idlePlan:proposed;
        if(!selected.path.empty()){path=selected.path;path.resize(selected.end-1,path.back());int n=std::min(3,int(path.size()));
         queue.assign(path.begin(),path.begin()+n);following=true;followingFrames+=n;
         goalTail.assign(path.begin()+n,path.end());continuingGoal=!goalTail.empty();goalKind=2;goalEvent=-1;goalNeedsRefresh=false;goalPlanCost=selected.cost;
         boundaryRemainder=useSelected?Point{0,0}:Point{p.x+boundaryRemainder.x+vx*n-path[n-1].x,p.y+boundaryRemainder.y+vy*n-path[n-1].y};
        }
       }
      }
     }
    }
   }
   // 先在原区域的剩余自由部分中延续；旧站位失效不等于原区域失效。
   auto planContinuation=[&](bool global){
    int reaction=12;int hit=forecast.frame(life).guardedHit(p,margin);
    if(hit>=0)reaction=std::clamp(visibleSince(forecast.frame(life).shapes[hit])+12-tick,0,12);
    bool sameArea=!global&&cell.contains(p);
    auto path=(global||sameArea)?insideContinuation(forecast,p,reaction,global):std::vector<Point>{};
    if(path.size()>=3){
     int n=3;
     bool moved=false;for(int k=0;k<3;++k)moved=moved||length(path[k],p)>.01;
     if(moved)while(n<12&&forecast.life(path[n-1],n,12)<12)++n;
     queue.assign(path.begin(),path.begin()+n);queueKind=sameArea?6:7;queuedFollow=false;
     areaFollowingFrames+=n;areaFollowing=true;
     recordAreaProof(reaction,sameArea,int(path.size()));
     int first=0;while(first<n&&length(path[first],p)<.01)++first;
     if(first<n){
      int goalEnd=int(path.size());
      while(goalEnd>1&&length(path[goalEnd-2],path.back())<.01)--goalEnd;
      bool stableGoal=int(path.size())-goalEnd>=12;
      int intendedEnd=stableGoal?std::max(n,goalEnd):n;
      Event e=baseEvent(forecast,p,path[intendedEnd-1],first,life,std::max(1,intendedEnd-first));
      e.kind=queueKind;e.recordedPath.assign(path.begin()+first,path.begin()+intendedEnd);
      e.warnings.insert(e.warnings.end(),reflectionWarnings.begin(),reflectionWarnings.end());
      seedArea(e,forecast,p);
      e.baseline(forecast.frame(0),margin);
      measureEarly(e,forecast);
      events.push_back(e);queueEvent=int(events.size())-1;
      if(stableGoal&&intendedEnd>n){
       goalTail.assign(path.begin()+n,path.begin()+intendedEnd);
       continuingGoal=true;goalNeedsRefresh=false;goalKind=queueKind;goalEvent=queueEvent;
      }
     }
     // 暂时不能原地停12帧不代表整个区域消失。沿已验证路径继续，
     // 到达可停留部分后才用新弹场重建区域，禁止退化成虚构的单点安全区。
     if(moved&&!sameArea&&forecast.life(path[n-1],n,H-n)==H-n){
      cell=stationaryRegion(forecast,path[n-1],n,H);cellEpoch=tick;
     }
    }
   };
   if(following){queuedFollow=true;queueKind=2;}
   // 先寻找一次移动后可停留的落点；完整时空搜索只作后备。
   // 缺少旧区域缓存不应使最简单的横移退化成绕行或斜向连续移动。
   if(!queue.empty()){}
   else if(!idleRegionMove&&life>15){
    if(forecast.count()>H&&forecast.life(p,0,H)==H){
     cell=stationaryRegion(forecast,p,0,H);cellEpoch=tick;areaFollowing=false;}
    queue.assign(std::min(3,life-15),p);
   }else {
    // 反应延迟从这次威胁首次可见时起算；完成一次移动不能把已付出的12帧重新归零。
    int reaction=12;
    if(life<H){int impending=forecast.frame(life).guardedHit(p,margin);

     if(impending>=0)reaction=std::clamp(visibleSince(forecast.frame(life).shapes[impending])+12-tick,0,12);
    }
    auto markLate=[&](int reason){int hit=forecast.frame(std::min(life,H-1)).guardedHit(p,margin),id=-1,part=-1,seen=-1;
     // 模糊范围触及旧点只是预警，不是已经证明的反应不足或真实碰撞。
     if(hit<0)return;
     if(hit>=0){const auto&s=forecast.frame(std::min(life,H-1)).shapes[hit];id=s.id;part=s.part;seen=visibleSince(s);}
     if(id< -1){
      int physicalLife=H,physicalReaction=0,physicalHit=-1;
      for(int k=0;k<H;++k)if(k>=forecast.immune){int h=forecast.frame(k).guardedHit(p,margin,INT32_MAX,nullptr,true);
       if(h>=0){physicalLife=k;physicalHit=h;physicalReaction=std::clamp(visibleSince(forecast.frame(k).shapes[h])+12-tick,0,12);break;}}
      identityDiagnostics.push_back({tick,reason,id,life,physicalLife,physicalReaction,seen});
      if(physicalLife>physicalReaction)return;
      const auto&s=forecast.frame(physicalLife).shapes[physicalHit];id=s.id;part=s.part;seen=visibleSince(s);
      lateDiagnostics.push_back({tick,reason,physicalLife,physicalReaction,id,part,seen});++late;return;
     }
     lateDiagnostics.push_back({tick,reason,life,reaction,id,part,seen});++late;};
    if(life<=reaction){
     int nominal=forecast.nominalLife(p,0,H);
     if(nominal>reaction)life=nominal;
     else{life=nominal;markLate(1);reaction=0;}
    }
    Point best=p;int bestMove=0,bestStay=-1,bestDeparture=reaction;
    std::vector<Point> bestPath;
    auto selectedRegion=idleRegionMove?std::move(idlePlan):chooseRegion(forecast,p,reaction,nullptr,&regions());
    if(!selectedRegion.path.empty()){
     goalPlanCost=selectedRegion.cost;
     goalRegion=std::move(selectedRegion.region);
     int waiting=0;while(waiting<int(selectedRegion.path.size())&&length(selectedRegion.path[waiting],p)<.01)++waiting;
     if(waiting<int(selectedRegion.path.size())){
      bestPath.assign(selectedRegion.path.begin()+waiting,selectedRegion.path.end());best=bestPath.back();
      bestMove=int(bestPath.size());bestDeparture=waiting;
      bestStay=selectedRegion.end-int(selectedRegion.path.size());
     }
    }
    bool sameArea=cell.contains(p);
    if(sameArea&&bestStay<0)planContinuation(false);
    bool earlierContinuation=!queue.empty();
    // 固定站位找不到长寿命，不代表必须离开当前高度：先检验随时间移动的横向通道。
    // 只执行3帧后重新观察，不能把未来两秒的整条路线盲目提交。
    bool horizontalFallback=false;
    if(!earlierContinuation&&bestStay<0)planContinuation(true);
    if(earlierContinuation||horizontalFallback||!queue.empty()){}
    else if(bestStay<0){queue.assign(1,p);markLate(2);}
    else if(!idleRegionMove&&bestStay<60&&life>reaction+bestMove+3){
     // 仅有短落脚时先等待；不能因120帧范围内有来弹而立刻开启连续微移。
     queue.assign(std::min(3,life-reaction-bestMove-3),p);
    }
    else {
     queuedFollow=false;
     // 持续落点已选好时，等到确需出发再动。保留既定的3帧迟按容错；
     // 不因为查询窗口固定为36帧，就总在碰撞前36帧抢先移动。
     int departure=bestDeparture;
     queue.assign(departure,p);
     queue.insert(queue.end(),bestPath.begin(),bestPath.end());
     // 事件仅在真的将失去原站位时产生；没有离散边界弹速度/弹数的持续加分。
     Event e{tick+departure,tick+departure+bestMove,tick+life,bestStay,p,best,false,0,0};
     e.recordedPath=bestPath;
     e.kind=1;
     e.reactionWait=reaction;
     e.decision=tick;
     seedArea(e,forecast,p);
     // U只取已见弹体的观测速度来向；静止弹不借隐藏加速度生成未来方向。
     // 仍不含未来新生弹或尚未选择的随机角，也不读取发弹源位置。
     double sx=0,sy=0;int count=0;std::unordered_map<int,bool> used;
     int stride=int(motion.size()),readingTime=std::clamp(life,1,H-1);
     for(int j=0;j<stride;++j){const auto&r=forecast.rows[readingTime*stride+j];const auto&before=forecast.rows[(readingTime-1)*stride+j];
      if(r.v[11]!=1||r.v[12]!=0||used[int(r.v[1])])continue;
      double vx=r.v[4]-before.v[4],vy=r.v[5]-before.v[5],v=std::hypot(vx,vy);if(v<1e-6)continue;
      double d=seg(r.v[4],r.v[5],p.x,p.y,best.x,best.y);
      if(d>32+std::max(std::abs(r.v[6]),std::abs(r.v[7])))continue;
      // 未来实际可能接近本次移动走廊，才属于待处理来弹。
      double lo=1e99;for(int k=0;k<=readingTime;++k){const auto&q=forecast.rows[k*stride+j];lo=std::min(lo,seg(q.v[4],q.v[5],p.x,p.y,best.x,best.y));}
      if(lo>16+std::max(std::abs(r.v[6]),std::abs(r.v[7])))continue;
      sx+=vx/v;sy+=vy/v;++count;used[int(r.v[1])]=true;
     }
     e.reading=count?180/pi*std::sqrt(-2*std::log(std::clamp(std::hypot(sx,sy)/count,1e-12,1.))):0;
     // 目标区沿水平/竖直截面的最小通行宽度；只在事件时用于次要精度因子。
     int arrive=bestMove+departure;double widths[2]={0,0};
     for(int axis=0;axis<2;++axis)for(int sign:{-1,1})for(double d=.25;d<=64;d+=.25){Point q=best;if(axis)q.y+=sign*d;else q.x+=sign*d;
      if(!inside(q)||forecast.life(q,arrive,H-arrive)<H-arrive)break;widths[axis]+=.25;}
     for(const auto&entry:motion)e.maximumId=std::max(e.maximumId,entry.second.row.v[1]>0?int(entry.second.row.v[1]):0);
     for(const auto&entry:motion){const auto&r=entry.second.row;if(r.v[12]==3&&r.v[3]==3&&r.v[17]==1)e.warnings.push_back(r);}
     e.warnings.insert(e.warnings.end(),reflectionWarnings.begin(),reflectionWarnings.end());
     e.baseline(forecast.frame(0),margin);
     if(laneCandidate)for(const auto&r:rings)e.rings.push_back(r.key);
     // 操作窗口包含可提前出发的时间。只测“晚一帧”会把已经选得很晚的简单动作
     // 误称为一帧精度；提前路线使用实际过去帧与已见弹体核对，不读取未来随机数。
     measureEarly(e,forecast);
     // 新的持续可停留区：当前落点所在的完整横向连通分量。
     // 这只是该高度的切片；不存在持续分量时保留单点事件，不伪称宽安全区。
     Cell landing=stationaryRegion(forecast,best,arrive,std::min(H,arrive+bestStay));
     e.regionAfter=landing.valid?int(std::round(landing.area()/.25)):0;
     e.gap=std::min(widths[0],widths[1]);events.push_back(e);
     queueKind=1;queueEvent=int(events.size())-1;
     if(queue.size()>3){goalTail.assign(queue.begin()+3,queue.end());queue.resize(3);
      continuingGoal=true;goalNeedsRefresh=false;goalKind=1;goalEvent=queueEvent;
     }else{cell=std::move(landing);cellEpoch=tick;}
    }
   }
  }
  }
   if(std::getenv("BOSSRUSH_REFUGE_REGIONS"))dumpRegions(forecast,p,&regions());
   }
  if(justClosed&&snapshots.size()<8)snapshots.push_back({tick,p,observed});
#endif
  Point next=queue.front();queue.erase(queue.begin());distance+=length(p,next);position=next;
  int input=playerMotion.keys(p,next);if(input<0)++illegalMotionFrames;
  if(queueKind!=2)boundaryRemainder={0,0};
  commands.push_back({tick,queueKind,queueEvent,p,next,input,playerMotion.rate});
#ifdef REFUGE_METRICS
  measurements.inventory(observed);
#endif
  if(queueEvent>=0&&tick>=events[queueEvent].depart&&length(p,next)>.01)events[queueEvent].executed=true;
  output[0]=next.x;output[1]=next.y;observed.clear();phases.clear();laserHints.clear();phaseLasers.clear();interruptedPlan.clear();++tick;
  recent.emplace_back(tick-1,std::move(actual));
#ifdef REFUGE_METRICS
  measurements.record(tick-1,p,h>=0,motion,recent,commands);
  while(recent.size()>22)recent.pop_front();
#else
  while(recent.size()>120)recent.pop_front();
#endif
 }
};
Driver driver;
}
extern "C" {
void refuge_reset(int level){refuge::driver=refuge::Driver();refuge::driver.level=level;
 refuge::playerMotion=refuge::PlayerMotion(level);
 refuge::playerMotion.hostStorage=true;
 if(const char*value=std::getenv("BOSSRUSH_REFUGE_MARGIN"))refuge::driver.margin=std::clamp(std::atof(value),0.,4.);
 if(const char*value=std::getenv("BOSSRUSH_REFUGE_AREA_X"))refuge::driver.setupGoal.x=std::atof(value);
 if(const char*value=std::getenv("BOSSRUSH_REFUGE_AREA_Y"))refuge::driver.setupGoal.y=std::atof(value);
 if(const char*value=std::getenv("BOSSRUSH_REFUGE_TARGET_POLICY"))refuge::driver.preferReserve=std::string(value)!="nearest";
 if(const char*value=std::getenv("BOSSRUSH_REFUGE_AREA_DIAGNOSTICS"))refuge::driver.areaDiagnostics=std::string(value)=="1";
 if(!refuge::inside(refuge::driver.setupGoal))throw std::runtime_error("初始择位超出实际可动范围");}
// 移植宿主练习模式的开卡配置。原版录像仍使用对应原作的移动范围。
void refuge_configure_capture(int firing,double top){
 if(refuge::driver.tick || !std::isfinite(top) || top<0 || top>224)
  throw std::runtime_error("采集边界或设置时机无效");
 refuge::playerMotion.top=std::min(refuge::playerMotion.top,top);
#if defined(REFUGE_SCORED) && defined(REFUGE_ROOM)
 refuge::driver.localPlanner.aimEnabled=firing!=0;
#endif
}
void refuge_observe(const double* rows,int n){refuge::driver.observe(reinterpret_cast<const refuge::Row*>(rows),n);}
void refuge_observe_at(const double* rows,int n,double x,double y,int vulnerable){refuge::driver.observeAt(reinterpret_cast<const refuge::Row*>(rows),n,{x,y},vulnerable!=0);}
// 旧探针ABI保留为空操作，防止外部旧调用把不可知的加速度/倒计时重新传入规划。
void refuge_hint(int,double,double,double,double,double,double){}
void refuge_th10_vector_hint(int id,double vx,double vy,double ax,double ay,double remaining,double spawn,double spawnVx,double spawnVy,double accelStart){
 // 不读取或保存加速度、出生倒计时及未来变换。
}
void refuge_laser_hint(int id,double x,double y,double len,double maximum,double angle,double speed,double childSpeed,double initial,double width,int kind,int pending){
 refuge::driver.laserHints[id]={x,y,len,maximum,angle,speed,childSpeed,initial,width,kind,pending};}
void refuge_phase_laser_hint(int id,double x,double y,double angle,double length,double width,double age,double start,double active,double despawn,double rotationLeft){
#ifndef REFUGE_SCORED
 refuge::driver.phaseLasers[id]={x,y,angle,length,width,age,start,active,despawn,rotationLeft};
#endif
}
void refuge_step(double x,double y,double* output){refuge::driver.step(x,y,output);}
void refuge_synchronous_observations(int enabled){
 if(refuge::driver.tick)throw std::runtime_error("观测时序模型只能在开始运行前设置");
 refuge::driver.synchronousObservations=enabled!=0;
}
// 移植宿主属性另存float，原版TH10则保存百分之一整数；由执行后端声明，不能按卡名切换。
void refuge_host_float_storage(int enabled){
 if(refuge::driver.tick)throw std::runtime_error("坐标存储模型只能在开始运行前设置");
 refuge::playerMotion.hostStorage=enabled!=0;
}
void refuge_protect(double frames){refuge::driver.protection=frames;}
void refuge_move_rate(double rate){
 if(!(rate>0&&rate<=1))throw std::runtime_error("无效的实际自机移速倍率");
 if(std::abs(rate-refuge::playerMotion.rate)>1e-9){
  auto&d=refuge::driver;d.queue.clear();d.goalTail.clear();d.continuingGoal=false;
  refuge::playerMotion.rate=rate;
 }
}
void refuge_motion_sample(int level,double rate,double x,double y,unsigned input,double*out){
 refuge::PlayerMotion m(level);m.rate=rate;
 auto q=m.step({x,y},int(bool(input&128))-int(bool(input&64)),int(bool(input&16))-int(bool(input&32)),input&4);
 out[0]=q.x;out[1]=q.y;
}
void refuge_finish(const char* prefix){
 using namespace refuge;auto&d=driver;
#ifdef REFUGE_METRICS
 d.measurements.finish(prefix,d.recent,d.commands);
#endif
 if(d.regionView){gzclose(d.regionView);d.regionView=nullptr;}
 if(d.observedView){gzclose(d.observedView);d.observedView=nullptr;}
 std::ofstream refinements(std::string(prefix)+".region_choices.tsv");
 refinements<<"frame\treaction\told_cost\tnew_cost\told_region_wait_work\tnew_region_wait_work\told_path_end_x\told_path_end_y\tnew_path_end_x\tnew_path_end_y\tregion_area\n";
 refinements<<std::setprecision(17);for(const auto&r:d.regionRefinements){for(size_t i=0;i<r.size();++i)refinements<<(i?"\t":"")<<r[i];refinements<<'\n';}
 std::ofstream route(std::string(prefix)+".route.tsv");route<<std::setprecision(17)<<"frame\tx\ty\n";for(auto p:d.trajectory)route<<p[0]<<'\t'<<p[1]<<'\t'<<p[2]<<'\n';
 std::ofstream events(std::string(prefix)+".events.tsv");events<<"depart\tarrive\tdeadline\tpredicted_life\tx0\ty0\tx1\ty1\tgap\tU\tactual_closure\tactual_gap\tdelay_tolerance\twarning\ttraversal_gap\tpoint_closure\tenvelope_closure\tstream_selection\tstream_contacts\tintruder_contacts\tstream_span\tearly_tolerance\tregion_closure_tick\tregion_before_cells\tregion_after_cells\tregion_window_complete\treaction_wait\tkind\texecuted\tcause_id\tcause_part\tarea_before_cells\tmax_area_lost_cells\tarea_loss_tick\tcell_u0\tcell_v0\tcell_width\tcell_height\tcell_angle_radians\tarea_epoch\tarea_horizon\tactual_distance\tmovement_samples\troute_work\tdecision\n";
 events<<std::setprecision(17);for(auto e:d.events)if(e.depart<d.tick)events<<e.depart<<'\t'<<e.arrive<<'\t'<<e.deadline<<'\t'<<e.life<<'\t'<<e.p.x<<'\t'<<e.p.y<<'\t'<<e.q.x<<'\t'<<e.q.y<<'\t'<<e.gap<<'\t'<<e.reading<<'\t'<<e.closed<<'\t'<<std::min(e.edges[0]+e.edges[1],e.edges[2]+e.edges[3])<<'\t'<<e.delayTolerance<<'\t'<<e.warning<<'\t'<<e.traversalEdges[0]+e.traversalEdges[1]<<'\t'<<e.pointClosed<<'\t'<<e.envelopeClosure<<'\t'<<e.streamSelection()<<'\t'<<e.streamContacts<<'\t'<<e.intruderContacts<<'\t'<<e.streamSpan<<'\t'<<e.earlyTolerance<<'\t'<<e.regionClosed<<'\t'<<e.regionBefore<<'\t'<<e.regionAfter<<'\t'<<(!e.stationaryCell.empty()&&d.tick>e.decision+120)<<'\t'<<e.reactionWait<<'\t'<<e.kind<<'\t'<<e.executed<<'\t'<<e.causeId<<'\t'<<e.causePart<<'\t'<<e.areaBefore<<'\t'<<e.maxAreaLost<<'\t'<<e.areaLossTick<<'\t'<<e.cellX0<<'\t'<<e.cellY<<'\t'<<e.cellW<<'\t'<<e.cellH<<'\t'<<e.cellAngle<<'\t'<<e.areaEpoch<<'\t'<<e.areaHorizon<<'\t'<<e.actualDistance<<'\t'<<e.movementSamples<<'\t'<<e.routeWork<<'\t'<<e.decision<<'\n';
 std::ofstream commands(std::string(prefix)+".commands.tsv");commands<<std::setprecision(17)<<"tick\tkind\tevent\tx\ty\tnext_x\tnext_y\tinput\tmove_rate\n";
 for(const auto&c:d.commands)commands<<c.tick<<'\t'<<c.kind<<'\t'<<c.event<<'\t'<<c.p.x<<'\t'<<c.p.y<<'\t'<<c.q.x<<'\t'<<c.q.y<<'\t'<<c.input<<'\t'<<c.rate<<'\n';
 std::ofstream areas(std::string(prefix)+".continuations.tsv");areas<<std::setprecision(17)<<"tick\treaction\tleft\tright\tbottom\ttop\thorizon\tvalidated_frames\tangle_radians\tcomponent_mask\n";
 for(const auto&p:d.areaProofs){for(size_t i=0;i<p.size();++i){if(i)areas<<'\t';areas<<p[i];}areas<<'\n';}
 gzFile masks=gzopen((std::string(prefix)+".region_masks.bin.gz").c_str(),"wb3");
 gzwrite(masks,"RFGMASK1",8);
 for(const auto&p:d.maskProofs){gzwrite(masks,p.header.data(),sizeof(p.header));uint32_t n=p.runs.size()/2;
  gzwrite(masks,&n,sizeof(n));gzwrite(masks,p.runs.data(),p.runs.size()*sizeof(uint32_t));}gzclose(masks);
 std::ofstream hits(std::string(prefix)+".hits.tsv");hits<<"frame\tobject_id\n";for(auto h:d.hitIds)hits<<h.first<<'\t'<<h.second<<'\n';
 std::ofstream notices(std::string(prefix)+".late.tsv");notices<<"frame\treason\tlife\treaction\tobject_id\tpart\tvisible\n";
 for(const auto&n:d.lateDiagnostics){for(int i=0;i<7;++i){if(i)notices<<'\t';notices<<n[i];}notices<<'\n';}
 std::ofstream identities(std::string(prefix)+".identity.tsv");identities<<"frame\treason\tidentity_id\tidentity_contact\tphysical_contact\tphysical_reaction\tvisible\n";
 for(const auto&n:d.identityDiagnostics){for(int i=0;i<7;++i){if(i)identities<<'\t';identities<<n[i];}identities<<'\n';}
 std::ofstream geometry(std::string(prefix)+".hit_geometry.tsv");geometry<<std::setprecision(17);for(auto row:d.hitGeometry){for(auto v:row)geometry<<v<<'\t';geometry<<'\n';}
 std::ofstream contexts(std::string(prefix)+".hit_context.tsv");contexts<<std::setprecision(17);for(auto row:d.hitContexts){for(auto v:row)contexts<<v<<'\t';contexts<<'\n';}
 std::ofstream rings(std::string(prefix)+".rings.tsv");rings<<std::setprecision(17)<<"frame\tkey\tbirth\tpoints\tx\ty\tradius\tradial_speed\thalf_width\trms\n";
 for(const auto&r:d.ringSamples)rings<<r.tick<<'\t'<<r.key<<'\t'<<r.birth<<'\t'<<r.count<<'\t'<<r.x<<'\t'<<r.y<<'\t'<<r.r<<'\t'<<r.vr<<'\t'<<r.width<<'\t'<<r.residual<<'\n';
 std::ofstream flow(std::string(prefix)+".entry_flow.tsv");flow<<std::setprecision(17)<<"x\ty\tobserved_entry_flow\n";
 for(int y=0;y<Driver::FLOW_H;++y)for(int x=0;x<Driver::FLOW_W;++x)flow<<-184+8*x<<'\t'<<-208+8*y<<'\t'<<d.entryFlow[y*Driver::FLOW_W+x]<<'\n';
 gzFile snapshots=gzopen((std::string(prefix)+".snapshots.f64.gz").c_str(),"wb3");
 for(const auto&s:d.snapshots){double header[]={double(s.tick),s.p.x,s.p.y,double(s.rows.size())};gzwrite(snapshots,header,sizeof(header));gzwrite(snapshots,s.rows.data(),unsigned(s.rows.size()*sizeof(Row)));}gzclose(snapshots);
#ifdef REFUGE_SCORED
 std::ofstream meta(std::string(prefix)+".refuge.json");
#ifdef REFUGE_ROOM
 meta<<R"({"route_planner":"scored_safety_room_v21","projection":"observed_motion","warning_schema":3,"workload_schema":0,"frames":)"<<d.tick
#ifdef REFUGE_METRICS
     <<R"(,"vision_schema":1,"motor_margin":"one_frame","motor_schema":2,"action_schema":3,"reading_schema":1,"vision_margin_frames":1.5)"
#endif
     <<R"(,"player_top":)"<<playerMotion.top<<R"(,"aim_enabled":)"<<(d.localPlanner.aimEnabled?"true":"false")
     <<R"(,"low_band_top":)"<<LocalPlanner::lowBandTop<<R"(,"height_step":)"<<LocalPlanner::heightStep
     <<R"(,"direction_error_degrees":)"<<directionErrorDegrees<<R"(,"position_margin":)"<<d.margin
     <<R"(,"clearance_curve_pixels":)"<<LocalPlanner::clearance<<R"(,"clearance_curve_scale":)"<<LocalPlanner::edgeScale
     <<R"(,"safety_width":)"<<LocalPlanner::side<<R"(,"safety_height":)"<<LocalPlanner::height
     <<R"(,"timing_frames":)"<<LocalPlanner::timing<<R"(,"timing_cap":)"<<LocalPlanner::timingCap
     <<R"(,"max_timing_frames":)"<<LocalPlanner::maxTiming
     <<R"(,"pass_timing":)"<<LocalPlanner::passTiming<<R"(,"max_pass_timing":)"<<LocalPlanner::maxPassTiming
     <<R"(,"pass_cap":)"<<LocalPlanner::passCap<<R"(,"pass_begin":)"<<LocalPlanner::passBegin<<R"(,"pass_full":)"<<LocalPlanner::passFull
     <<R"(,"direction_window":)"<<LocalPlanner::directionWindow<<R"(,"fast_hold":)"<<LocalPlanner::fastHold
     <<R"(,"cluster_cost":)"<<LocalPlanner::clusterCost<<R"(,"short_cost":)"<<LocalPlanner::shortCost
     <<R"(,"precision_radius":)"<<LocalPlanner::precisionRadius<<R"(,"release_look":)"<<LocalPlanner::releaseLook
     <<R"(,"path_scale":)"<<LocalPlanner::pathScale<<R"(,"release_scale":)"<<LocalPlanner::releaseScale
     <<R"(,"diagonal_effort":)"<<LocalPlanner::diagonalEffort
     <<R"(,"hold_extra_margin":)"<<LocalSafety::holdMargin<<R"(,"hold_radius":)"<<LocalPlanner::holdRadius
     <<R"(,"hold_cap":)"<<LocalPlanner::holdCap<<R"(,"spread_limit":)"<<LocalSafety::spreadLimit
     <<R"(,"spread_per_refresh":)"<<LocalSafety::spreadPerRefresh
     <<R"(,"distant_cost":)"<<LocalSafety::distantCost<<R"(,"change_scale":)"<<LocalPlanner::changeScale
     <<R"(,"tiny_gap_below":)"<<LocalPlanner::tiny / double(LocalPlanner::pixel)<<R"(,"closing_frames":)"<<LocalPlanner::timing
     <<R"(,"input_candidates":)"<<LocalPlanner::keep<<R"(,"input_lookahead":)"<<LocalPlanner::look
     <<R"(,"reserved_candidates":)"<<LocalPlanner::reservedCount<<R"(,"group_pixels":)"<<LocalPlanner::groupSize
     <<R"(,"renewed_matches":)"<<d.renewed.matches<<R"(,"beam_previews":)"<<d.localPlanner.preparation.updates
     <<R"(,"curve_samples":)"<<d.paths.curved<<R"(,"beam_samples":)"<<d.paths.beams
     <<R"(,"body_samples":)"<<d.paths.bodies
     <<R"(,"beam_period":)"<<d.localPlanner.cycle.period*BeamCycle::step
     <<R"(,"period_matches":)"<<d.localPlanner.cycle.matches
     <<R"(,"pulse_updates":)"<<d.localPlanner.pulseUpdates<<R"(,"convergences":)"<<d.localPlanner.fronts.warnings
     <<R"(,"trend_samples":)"<<d.trendSamples
     <<R"(,"direct_waves":)"<<d.localPlanner.stream.directWaves
     <<R"(,"fan_waves":)"<<d.localPlanner.stream.fanWaves
     <<R"(,"stream_updates":)"<<d.localPlanner.stream.priced
     <<R"(,"stream_pulls":)"<<d.localPlanner.stream.pulls
     <<R"(,"stream_turns":)"<<d.localPlanner.stream.turns
     <<R"(,"escape_plans":)"<<d.localPlanner.escapes
     <<R"(,"short_horizons":)"<<d.localPlanner.shortHorizons
     <<R"(,"review_interval":)"<<LocalPlanner::review<<R"(,"early_updates":)"<<d.localPlanner.earlyUpdates
     <<R"(,"aimed_updates":)"<<d.localPlanner.aimedUpdates<<R"(,"aim_gain":)"<<LocalPlanner::aimGain
     <<R"(,"survey_period":)"<<LocalPlanner::surveyPeriod<<R"(,"survey_count":)"<<LocalPlanner::surveyCount
     <<R"(,"recent_decay":)"<<LocalPlanner::recentDecay<<R"(,"recent_limit":)"<<LocalPlanner::recentLimit
     <<R"(,"recent_scale":)"<<LocalPlanner::recentScale
     <<R"(,"aim_cap":)"<<LocalPlanner::aimCap<<R"(,"border_width":)"<<LocalPlanner::borderWidth
     <<R"(,"border_cap":)"<<LocalPlanner::borderCap
     <<R"(,"motion_costs":[)"<<LocalPlanner::slowAxis<<','<<LocalPlanner::slowDiagonal<<','
     <<LocalPlanner::fastAxis<<','<<LocalPlanner::fastDiagonal<<']'
#else
 meta<<R"({"route_planner":"scored_safety_v1","workload_schema":0,"frames":)"<<d.tick
#endif
     <<R"(,"collision_frames":)"<<d.collisions<<R"(,"margin_violation_frames":)"<<d.marginCollisions
     <<R"(,"illegal_motion_frames":)"<<d.illegalMotionFrames<<R"(,"incomplete_plans":)"<<d.localPlanner.noClearPlan
     <<R"(,"updates":)"<<d.localPlanner.updates<<R"(,"horizon":)"<<LocalPlanner::horizon
     <<R"(,"refresh":)"<<LocalPlanner::refresh<<R"(,"reaction_frames":)"<<LocalPlanner::delay<<"}";
#else
 std::ofstream meta(std::string(prefix)+".refuge.json");meta<<"{\"workload_schema\":1,\"frames\":"<<d.tick<<",\"events\":"<<d.events.size()<<",\"collision_frames\":"<<d.collisions<<",\"illegal_motion_frames\":"<<d.illegalMotionFrames<<",\"imminent_replans\":"<<d.imminentReplans<<",\"margin_violation_frames\":"<<d.marginCollisions<<",\"late_notices\":"<<d.late<<",\"decisions\":"<<d.decisions<<",\"following_frames\":"<<d.followingFrames<<",\"distance\":"<<d.distance<<",\"position_margin\":"<<d.margin<<",\"direction_error_degrees\":"<<refuge::directionErrorDegrees<<",\"route_planner\":\"safe_interval_regions_v1\",\"minimum_certified_horizon\":"<<d.minimumPlanHorizon<<",\"region_searches\":"<<d.regionSearches<<",\"region_raster_cell_margin\":0.5,\"region_space_weight\":"<<refuge::Driver::spaceWeight<<",\"region_area_power\":"<<refuge::Driver::areaPower<<",\"region_area_penalty\":\""<<refuge::Driver::areaPenaltyFormula<<"\",\"region_area_measure\":\""<<refuge::Driver::areaMeasure<<"\",\"first_reflection_prediction\":"<<d.firstReflectionPrediction<<",\"setup_goal\":["<<d.setupGoal.x<<','<<d.setupGoal.y<<"],\"setup_frames\":"<<d.setupFrames<<",\"setup_complete\":"<<d.setupComplete<<",\"setup_abandoned\":"<<d.setupAbandoned<<",\"horizontal_fallback_frames\":"<<d.horizontalFallbackFrames<<",\"horizontal_fallback_moving_frames\":"<<d.horizontalFallbackMovingFrames<<",\"target_policy\":\""<<(d.preferReserve?"reserve":"nearest")<<"\"}";
#endif
}
int refuge_hit(const float* row,double x,double y){refuge::Row r;std::copy(row,row+20,r.v);return refuge::Shape(r).hit(x,y);}
int refuge_hit64(const double* row,double x,double y){return refuge::Shape(*reinterpret_cast<const refuge::Row*>(row)).hit(x,y);}
int refuge_volume_hit(const double* row,const double* context,double x,double y){return refuge::volumeContact(*reinterpret_cast<const refuge::Row*>(row),*reinterpret_cast<const refuge::Row*>(context),{x,y});}
}
#endif
#ifndef REFUGE_LIBRARY
int main(int argc,char**argv){
 using namespace refuge;
 try{if(argc<4)throw std::runtime_error("用法: refuge_kernel geometry.gz level output_prefix [horizon] [vertical]");
  Capture capture(argv[1],std::stoi(argv[2]));Run result=run(capture,argc>4?std::stoi(argv[4]):120,argc>5?std::stoi(argv[5])!=0:true);
  std::ofstream route(std::string(argv[3])+".route.f64",std::ios::binary);for(auto p:result.route){route.write((char*)&p,sizeof(p));}
  std::ofstream events(std::string(argv[3])+".events.tsv");events<<"depart\tarrive\tdeadline\tlife\tx0\ty0\tx1\ty1\n";
  for(auto e:result.events)events<<e.depart<<'\t'<<e.arrive<<'\t'<<e.deadline<<'\t'<<e.life<<'\t'<<e.p.x<<'\t'<<e.p.y<<'\t'<<e.q.x<<'\t'<<e.q.y<<'\n';
  int actual=0;for(int t=0;t<capture.count();++t)actual+=capture.frame(t).hit(result.route[t])>=0;
  std::cout<<"{\"frames\":"<<capture.count()<<",\"events\":"<<result.events.size()<<",\"search_failures\":"<<result.failures.size()<<",\"collision_frames\":"<<actual<<",\"records\":"<<capture.rows.size()<<"}\n";
 }catch(const std::exception&e){std::cerr<<e.what()<<'\n';return 1;}
}
#endif
