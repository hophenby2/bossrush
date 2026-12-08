// 安全区工具：只回答实际判定是否占据某点，不计算弹速/密度压力。
// schema4 的全部正式形状；无缺省圆形。编译为独立离线工具，原发弹逻辑不变。
#include <algorithm>
#include <array>
#include <cmath>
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
#include <unordered_map>
#include <vector>
#include <zlib.h>
namespace refuge {
constexpr double pi=3.14159265358979323846;
struct Row {double v[20];};
struct Point {double x,y;};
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
  const double* v=r.v;double a=std::abs(v[6]),b=std::abs(v[7]);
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
 int cellx(double x)const{return std::clamp(int(std::floor((x+192)/CELL)),0,NX-1);}
 int celly(double y)const{return std::clamp(int(std::floor((y+224)/CELL)),0,NY-1);}
 void add(const Row& r,int level){
  if(r.v[3]==15){volumeContexts[int(r.v[1])]=r;return;}
  if(r.v[3]==10){auto &m=masks[int(r.v[1])];m.emplace_back(r);
   std::sort(m.begin(),m.end(),[](const Shape&a,const Shape&b){return a.row.v[15]<b.row.v[15];});return;}
  if(r.v[11]!=1||r.v[12]>=3)return;
  if(level==29&&r.v[12]==2&&r.v[9]==6)return; // TH08 NONTJT只可受弹，没有体术。
  Shape s(r);if(s.x1< -224||s.x0>224||s.y1< -256||s.y0>256)return;
  int i=int(shapes.size());shapes.push_back(s);
  for(int y=celly(s.y0);y<=celly(s.y1);++y)for(int x=cellx(s.x0);x<=cellx(s.x1);++x)cells[y*NX+x].push_back(i);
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
 // 规划用的站位误差验收，与真实自机碰撞分开。中心和八个固定偏移均需安全。
 int guardedHit(Point p,double margin,int maximumId=std::numeric_limits<int>::max(),const std::vector<Row>* warnings=nullptr,bool physicalOnly=false,const Point* previous=nullptr)const{
  int h=hit(p,maximumId,warnings,physicalOnly,previous);if(h>=0||margin<=0)return h;
  for(int dx=-1;dx<=1;++dx)for(int dy=-1;dy<=1;++dy)if(dx||dy){Point old=previous?Point{previous->x+dx*margin,previous->y+dy*margin}:p;h=hit({p.x+dx*margin,p.y+dy*margin},maximumId,warnings,physicalOnly,previous?&old:nullptr);if(h>=0)return h;}
  return -1;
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
   if(s.type==0||s.type==5)d=std::max(0.,std::hypot(p.x-v[4],p.y-v[5])-std::abs(v[6]));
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
  auto &f=cache[t];for(size_t i=starts[t];i<starts[t+1];++i)f.add(rows[i],level);
  if(t<int(barriers.size()))for(const auto&r:barriers[t])f.add(r,level);
  return f;
 }
 int life(Point p,int t,int n)const {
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
};
bool inside(Point p){return p.x>=-184&&p.x<=184&&p.y>=-208&&p.y<=192;}
double length(Point p,Point q){return std::hypot(p.x-q.x,p.y-q.y);}
// 择位的二维后备空间：同一预测窗口内始终可停留的局部点集占比。
// 24=低速2×反应12，仅为比较站位周围空间的观察尺度，不用于定义区域身份或计分。
struct HoldingStrip {
 static constexpr int W=737,H=97;static constexpr double step=.5;
 double y0;std::vector<unsigned char> free,valid;std::vector<int> freeSum,validSum;
 HoldingStrip(const Capture& c,double y):y0(std::floor(y/step)*step-24),free(W*H,1),valid(W*H,1){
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
 }
 double reserve(double x)const{
  int lo=std::max(0,int(std::ceil((x-24+184)/step))),hi=std::min(W,int(std::floor((x+24+184)/step))+1);
  return double(freeSum[hi]-freeSum[lo])/std::max(1,validSum[hi]-validSum[lo]);
 }
};
struct Event {int depart,arrive,deadline,life;Point p,q;bool follow;double gap,reading;
 int maximumId=0,closed=-1,delayTolerance=120,warning=-1,pointClosed=-1;std::array<double,4> edges{32,32,32,32};
 std::array<double,2> traversalEdges{32,32};std::vector<Row> warnings;std::vector<int> rings;bool envelopeClosure=false;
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
struct Motion {Row row;double tick;};
struct Driver {
 int level=0,tick=0,collisions=0,marginCollisions=0,late=0,decisions=0,followingFrames=0; double distance=0;
 double protection=0;
 double margin=1;
 bool laneActive=false;
 struct StreamMemory {double ux,uy,offset,a,b,span;int type,last;};std::vector<StreamMemory> stableStreams;
 std::unordered_map<int,Ring> knownRings;std::vector<Ring> rings,ringSamples;
 Point position{0,-176};std::vector<Row> observed;std::unordered_map<int64_t,Motion> history;
 Point setupGoal{0,-176};bool setupComplete=false,setupAbandoned=false;int setupFrames=0;
 bool preferReserve=true,areaDiagnostics=false;
 struct Cell {double lo=0,hi=0,bottom=-176,top=-176;bool valid=false;double angle=0;
  int w=0,h=0,horizon=0;std::vector<unsigned char> mask;
  double area()const{return mask.empty()?(hi-lo+.5)*(top-bottom+.5):.25*std::count(mask.begin(),mask.end(),1);}
  bool contains(Point p)const{double co=std::cos(angle),si=std::sin(angle),u=co*p.x+si*p.y,v=-si*p.x+co*p.y;
   if(!(valid&&inside(p)&&v>=bottom-.01&&v<=top+.01&&u>=lo-.01&&u<=hi+.01))return false;
   if(mask.empty())return true;int x=std::clamp(int(std::round((u-lo)/.5)),0,w-1),y=std::clamp(int(std::round((v-bottom)/.5)),0,h-1);
   return mask[y*w+x];}
 }cell;
 int areaFollowingFrames=0,cellEpoch=0;bool areaFollowing=false;
 std::vector<std::array<double,10>> areaProofs;
 struct MaskProof{std::array<double,5> header;std::vector<uint32_t> runs;};std::vector<MaskProof> maskProofs;
 std::vector<Point> insideContinuation(const Capture&c,Point p,int reaction,bool global=false)const{
  if(!global&&!cell.contains(p))return {};
  struct Node {Point p;double distance,clearance,gap,timeCost;int parent;int direction=4,changes=0,holding=0;};
  std::vector<std::vector<Node>> layers(1);layers[0].push_back({p,0,0,8,0,-1});
  if(!commands.empty()){
   const auto&last=commands.back();double dx=last.q.x-last.p.x,dy=last.q.y-last.p.y;
   auto sign=[](double d){return d>1e-6?1:d< -1e-6?-1:0;};
   layers[0][0].direction=(sign(dy)+1)*3+sign(dx)+1;
  }
  int end=c.count()-1;
  auto order=[&](const Node&a,const Node&b){
   if(a.changes!=b.changes)return a.changes<b.changes;
   bool ah=a.holding>=12,bh=b.holding>=12;if(ah!=bh)return ah;
   bool ar=a.distance<=24,br=b.distance<=24;if(ar!=br)return ar;
   if(std::abs(a.gap-b.gap)>1e-9)return a.gap>b.gap;
   if(std::abs(a.distance-b.distance)>1e-9)return a.distance<b.distance;
   double ag=c.frame(end).clearance(a.p,24),bg=c.frame(end).clearance(b.p,24);
   if(std::abs(ag-bg)>1e-9)return ag>bg;
   if(std::abs(a.timeCost-b.timeCost)>1e-9)return a.timeCost<b.timeCost;
   return a.clearance<b.clearance;
  };
  for(int t=1;t<=end;++t){
   std::vector<Node> next;std::unordered_map<int64_t,size_t> where;
   for(int i=0;i<int(layers.back().size());++i){const auto&before=layers.back()[i];
    for(int dy=-1;dy<=1;++dy)for(int dx=-1;dx<=1;++dx){
     if(t<=reaction&&(dx||dy))continue;
     double scale=(dx&&dy)?std::sqrt(2.):2.;
     Point q{before.p.x+dx*scale,before.p.y+dy*scale};
     // 网格化只压缩等价搜索状态，正式判定始终使用此条路径的浮点位置。
     if(!(global?inside(q):cell.contains(q))||c.frame(t).guardedHit(q,margin)>=0)continue;
     double cost=before.distance+length(before.p,q);
     int direction=(dy+1)*3+dx+1,changes=before.changes+((dx||dy)&&direction!=before.direction);
     int holding=(dx||dy)?0:std::min(12,before.holding+1);
     double gap=(dx||dy)?c.frame(t).clearance(q,8):std::min(before.gap,c.frame(t).clearance(q,8));
     double timeCost=before.timeCost+length(before.p,q)*(end+1-t);
     double flow=before.clearance+localEntryFlow(q);
     int64_t key=((int64_t(std::llround((q.x+184)*2))<<16)+int64_t(std::llround((q.y+208)*2)))*117+direction*13+holding;
     auto found=where.find(key);if(found!=where.end()){
      const auto&old=next[found->second];
      if(old.changes<changes||(old.changes==changes&&
        (old.distance<cost-1e-9||(std::abs(old.distance-cost)<=1e-9&&
         (old.gap>gap+1e-9||(std::abs(old.gap-gap)<=1e-9&&
          (old.timeCost<timeCost-1e-9||(std::abs(old.timeCost-timeCost)<=1e-9&&old.clearance<=flow))))))))continue;
     }
     Node n{q,cost,flow,gap,timeCost,i,direction,changes,holding};
     if(found==where.end()){where[key]=next.size();next.push_back(n);}else next[found->second]=n;
    }
   }
   if(next.empty())return {};
   // 先减少新的运动/改向段，再比较位移；保持同一方向的持续跟随不重复计次。
   // 整个既有预测窗口都要通过，不能仅把下一次近身来弹推到36帧之外。
   std::stable_sort(next.begin(),next.end(),[](const Node&a,const Node&b){
    if(a.changes!=b.changes)return a.changes<b.changes;
    if(std::abs(a.distance-b.distance)>1e-9)return a.distance<b.distance;
    if(std::abs(a.gap-b.gap)>1e-9)return a.gap>b.gap;
    if(std::abs(a.timeCost-b.timeCost)>1e-9)return a.timeCost<b.timeCost;
    return a.clearance<b.clearance;
   });
   if(next.size()>512)next.resize(512);
   layers.push_back(std::move(next));
  }
  int i=0;for(int j=1;j<int(layers.back().size());++j)if(order(layers.back()[j],layers.back()[i]))i=j;
  std::vector<Point> path(end);
  for(int t=end;t>=1;--t){const auto&n=layers[t][i];path[t-1]=n.p;i=n.parent;}
  return path;
 }
 // 预测窗口内可持续停留的实际自由分量；保留弯曲、倾斜和带凹槽的形状。
 // 不用最大内接矩形的面积代替整片区域，也不把矩形外的同一通道丢掉。
 Cell stationaryRegion(const Capture&c,Point p,int arrive,int end=-1)const{
  const double step=.5;
  double x0=p.x+std::ceil((-184-p.x)/step)*step,y0=p.y+std::ceil((-208-p.y)/step)*step;
  int w=int(std::floor((184-x0)/step))+1,h=int(std::floor((192-y0)/step))+1;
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
 struct Command{int tick,kind,event;Point p,q;};std::vector<Command> commands;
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
  double x0=p.x+std::ceil((-184-p.x)/.5)*.5;
  int n=int(std::floor((184-x0)/.5))+1,start=int(std::round((p.x-x0)/.5)),H=c.count()-1;
  for(double comfort:{4.,2.,1.}){if(comfort<c.margin)continue;
   std::vector<double> distance(n,1e99),flow(n,1e99);distance[start]=flow[start]=0;
   std::vector<short> back((H+1)*n,-1);
   for(int t=1;t<=H;++t){
    const auto&f=c.frame(t);std::vector<double> next(n,1e99),nextFlow(n,1e99);
    for(int j=0;j<n;++j){Point q{x0+j*.5,p.y};
     if(t<=reaction&&j!=start)continue;
     if(f.guardedHit(q,c.margin)>=0||(comfort>c.margin&&f.guardedHit(q,comfort)>=0))continue;
     for(int prev=std::max(0,j-9);prev<=std::min(n-1,j+9);++prev){
      if(t<=reaction&&prev!=start||distance[prev]>=1e98)continue;
      double d=distance[prev]+std::abs(j-prev)*.5,u=flow[prev]+localEntryFlow(q);
      if(d<next[j]-1e-9||(std::abs(d-next[j])<1e-9&&u<nextFlow[j])){
       next[j]=d;nextFlow[j]=u;back[t*n+j]=short(prev);}
     }
    }
    distance.swap(next);flow.swap(nextFlow);
   }
   int best=-1;for(int j=0;j<n;++j)if(distance[j]<1e98&&(best<0||distance[j]<distance[best]-1e-9||
      (std::abs(distance[j]-distance[best])<1e-9&&flow[j]<flow[best])))best=j;
   if(best<0)continue;std::vector<Point> path(H);
   for(int t=H;t>=1;--t){path[t-1]={x0+best*.5,p.y};best=back[t*n+best];}
   return path;
  }return {};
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
    sameArea?cell.bottom:-208.,sameArea?cell.top:192.,double(horizon),double(horizon),sameArea?cell.angle:0.,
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
 bool continuingGoal=false;std::vector<Point> goalTail;int goalKind=0,goalEvent=-1;
 std::vector<Point> interruptedPlan;int interruptedLife=0,interruptedVisible=-1;
 std::vector<int> hitFrames;std::vector<std::pair<int,int>> hitIds;
 std::vector<std::array<double,24>> hitGeometry;
 std::vector<std::array<double,24>> hitContexts;
 struct Snapshot{int tick;Point p;std::vector<Row> rows;};std::vector<Snapshot> snapshots;
 struct Hint{double ax,ay,remaining,activation,vx,vy;};std::unordered_map<int,Hint> hints;
 struct TH10VectorHint{double vx,vy,ax,ay,remaining,spawn,spawnVx,spawnVy,accelStart;};
 std::unordered_map<int,TH10VectorHint> th10Hints;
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
  if(cell.valid&&queuedFollow){double dx=p.x-previousPose.x,dy=p.y-previousPose.y;
   double co=std::cos(cell.angle),si=std::sin(cell.angle),u=co*dx+si*dy,v=-si*dx+co*dy;
   cell.lo+=u;cell.hi+=u;cell.bottom+=v;cell.top+=v;
  }
  previousPose=p;
  if(phases.empty())for(const auto&r:observed)actual.add(r,level);
  else for(const auto&phase:phases)if(phase.vulnerable)for(size_t i=phase.begin;i<phase.end;++i)actual.add(observed[i],level);
  for(const auto&r:observed){int64_t key=int64_t(r.v[1])*65536+int64_t(r.v[2]);
   if(std::abs(r.v[4])<=224&&std::abs(r.v[5])<=256||r.v[3]==3||r.v[3]==11||r.v[3]==12)phaseStart.emplace(key,tick);
   auto old=history.find(key);
   if(old!=history.end()&&r.v[3]<=2&&r.v[12]==0&&r.v[16]==1&&old->second.row.v[16]==1&&r.v[11]==1&&old->second.row.v[11]==1){
    double before=std::hypot(old->second.row.v[14],old->second.row.v[15]),after=std::hypot(r.v[14],r.v[15]);
    if(before<1e-6&&after>1e-6)phaseStart[key]=tick; // 已见停弹的随机唤醒角到此刻才确定。
    if(before>1e-6&&after>1e-6){double dot=(r.v[14]*old->second.row.v[14]+r.v[15]*old->second.row.v[15])/(before*after);
     if(dot<std::cos(20*pi/180))phaseStart[key]=tick;}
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
  // 用实测点集识别完整扩张弹环；只用于安全区的环内外身份，不补进真实碰撞。
  struct Moving {Row row;double vx=0,vy=0,vr=0;};std::unordered_map<int64_t,Moving> motion;
  for(const auto &r:observed){
   int64_t key=int64_t(r.v[1])*65536+int64_t(r.v[2]);Moving m{r};auto old=history.find(key);
   if(old!=history.end()&&tick>old->second.tick){double dt=tick-old->second.tick;
    m.vx=(r.v[4]-old->second.row.v[4])/dt;m.vy=(r.v[5]-old->second.row.v[5])/dt;
    m.vr=std::remainder(double(r.v[8])-old->second.row.v[8],360.)/dt;
    if(std::hypot(m.vx,m.vy)>32)m.vx=m.vy=0;
   }
   if((r.v[3]==0||r.v[3]==1||r.v[3]==2)&&r.v[16]==1){m.vx=r.v[14];m.vy=r.v[15];}
   motion[key]=m;
  }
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
   auto hint=hints.find(shape.id);if(hint!=hints.end()&&(std::abs(hint->second.ax)+std::abs(hint->second.ay)>1e-6))return Stream{};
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
   if(tick>=e.depart&&tick<=e.arrive){
    double dx=e.q.x-e.p.x,dy=e.q.y-e.p.y,l=std::hypot(dx,dy);
    if(l>0)for(int sign:{-1,1}){int side=sign>0?1:0;
     for(double d=.25;d<=e.traversalEdges[side];d+=.25){Point q{x-sign*dy/l*d,y+sign*dx/l*d};
      if(!inside(q)||actual.hit(q)>=0){e.traversalEdges[side]=std::max(0.,d-.25);break;}
     }
    }
   }
   if(tick>=e.arrive&&tick<=e.arrive+120){
    bool stillHere=true;
    for(const auto&later:events)if(later.depart>e.depart&&tick>later.depart){stillHere=false;break;}
    if(stillHere){
     for(int axis=0;axis<2;++axis)for(int sign:{-1,1}){
      int slot=axis*2+(sign>0?1:0);double bound=e.edges[slot];
      // 落点进入同一安全区的跟随后，量测邻域也随真实自机移动；不能继续量早已离开的旧点。
      for(double d=.25;d<=bound;d+=.25){Point q{x,y};if(axis)q.y+=sign*d;else q.x+=sign*d;
       if(!inside(q)||actual.hit(q)>=0){e.edges[slot]=std::max(0.,d-.25);break;}
      }
     }
    }
   }
  }
  bool shifted=false;for(const auto&phase:phases)if(phase.p.x!=p.x||phase.p.y!=p.y){shifted=true;break;}
  // 同一实体若在一个宿主帧内检查多次，也须保持各次位移上下文独立。
  for(const auto&r:observed)if(r.v[3]==15){shifted=true;break;}
  int h=-1;Row hitRow{},hitContext{};Point hitPoint=p;bool hasContext=false;
  auto keepHit=[&](const Frame&f,int index,Point where){hitRow=f.shapes[index].row;hitPoint=where;
   auto context=f.volumeContexts.find(int(hitRow.v[1]));if(context!=f.volumeContexts.end()){hitContext=context->second;hasContext=true;}};
  if(!shifted){h=actual.hit(p);if(h>=0)keepHit(actual,h,p);}
  else for(const auto&phase:phases){if(!phase.vulnerable)continue;Frame test;for(size_t i=phase.begin;i<phase.end;++i)test.add(observed[i],level);
   h=test.hit(phase.p);if(h>=0){keepHit(test,h,phase.p);break;}}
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
  // 历史键包含原生UID映射后的父ID和分部；跨屏不补横穿全屏的连线。
  for(const auto &r:observed){int64_t key=int64_t(r.v[1])*65536+int64_t(r.v[2]);history[key]={r,double(tick)};}
  if(tick%300==0){for(auto i=history.begin();i!=history.end();){if(i->second.tick<tick-300)i=history.erase(i);else ++i;}}
  if(queue.empty()){
   ++decisions;
   queueKind=0;queueEvent=-1;
   Capture forecast(level);forecast.margin=margin;forecast.immune=std::max(0,int(std::ceil(protection)));constexpr int H=120;forecast.rows.reserve(motion.size()*(H+1));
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
     double dx=m.vx*k,dy=m.vy*k;
     auto th10=th10Hints.find(int(r.v[1]));
     auto hi=hints.find(int(r.v[1]));
     if(th10!=th10Hints.end()&&r.v[12]==0){
      const auto&h=th10->second;
      double full=h.spawn>0?std::max(0.,k-h.spawn+1):k;
      double spawn=std::min(double(k),h.spawn),dt=std::max(0.,k-h.accelStart+1);
      double n=std::min(dt,h.remaining),integral=n*dt-n*(n-1)/2;
      dx=h.vx*full+h.spawnVx*spawn+h.ax*integral;
      dy=h.vy*full+h.spawnVy*spawn+h.ay*integral;
      if(h.spawn>0&&k>=h.spawn)r.v[11]=1;
     }else if(hi!=hints.end()&&r.v[12]==0){
      const auto&h=hi->second;double dt=k;
      if(h.activation>0){double spawn=std::min(dt,h.activation);dt=std::max(0.,dt-h.activation+1);
       dx=m.vx*spawn+h.vx*dt;dy=m.vy*spawn+h.vy*dt;
       if(k>=h.activation)r.v[11]=1;
      }
      double accelerated=std::clamp(dt,0.,h.remaining);
      double integral=accelerated*dt-accelerated*(accelerated-1)/2;
      dx+=h.ax*integral;dy+=h.ay*integral;
     }
     r.v[4]+=dx;r.v[5]+=dy;r.v[8]+=m.vr*k;
     if(r.v[3]==1&&r.v[17]==2){double a=m.vr*k*pi/180,ca=std::cos(a),sa=std::sin(a),co=r.v[14],si=r.v[15];
      r.v[14]=co*ca-si*sa;r.v[15]=co*sa+si*ca;}
     if(r.v[3]==4){r.v[6]+=m.vx*k;r.v[7]+=m.vy*k;}
     if(r.v[3]==6||r.v[3]==9){r.v[18]+=m.vx*k;r.v[19]+=m.vy*k;}
     if(r.v[3]==13){r.v[18]+=m.vx*k/48;r.v[19]+=m.vy*k/48;}
     // 使魔已到位且带明确倒计时的射月预警，属于当前已经看见的信息。
     if(r.v[12]==3&&r.v[3]==3&&r.v[17]==1&&k>=r.v[16]){r.v[11]=1;r.v[12]=1;}
     // 旋转预警的完整已见线段用于保守规划，不能冻结为永不激活的短段。
     if(r.v[12]==3&&r.v[3]==3&&r.v[17]==2&&std::abs(m.vr)>.05){r.v[11]=1;r.v[12]=1;}
     forecast.rows.push_back(r);
    }
   }};
   // 多方向长光段围出的宽通道：跟踪同一竖向自由区，而非等待其中某个点失效。
   // 要求连续区间相交、足够宽且整条慢速路线通过容错检查；普通侵入弹截断后回退换位规划。
   int laserCount=0;double ax=0,ay=0,ceiling=192;
   for(const auto&e:motion){const auto&r=e.second.row;
    if(r.v[12]==2)ceiling=std::min(ceiling,r.v[5]-8);
    if(r.v[3]==3&&r.v[11]==1&&r.v[7]>48){++laserCount;ax+=std::cos(r.v[8]*pi/90);ay+=std::sin(r.v[8]*pi/90);}}
   bool laneCandidate=margin>0&&laserCount>=8&&std::hypot(ax,ay)/laserCount<.9&&p.y<=ceiling;
   // 离散圆环本身并不把普通弹场分成不连通区域。只在连续激光通道内
   // 维护环内外身份，不能把荷取螺旋中的稀疏圆弧补成逼迫向Boss逃跑的实心墙。
   if(laneCandidate)for(int k=0;k<=H;++k)for(const auto&r:rings)forecast.barriers[k].push_back(r.at(k));
   bool laneFollowing=false;
   bool wantSetup=!setupComplete&&!setupAbandoned&&length(p,setupGoal)>.01;
   int initialForecast=laneCandidate||wantSetup||areaFollowing||continuingGoal||(cell.valid&&tick-cellEpoch>=H)?H+1:39;
   appendForecast(0,initialForecast);forecast.starts.push_back(forecast.rows.size());
   for(int k=0;k<=H;++k)for(const auto&r:reflected[k])forecast.barriers[k].push_back(r);
   // 粗粒度初始择位从实际起点步行到达；不是瞬移，也不是按卡名指定安定点。
   // 有已激活来弹后不再强行追求预设区域，交回反应规划。
   bool setupMoving=false;
   if(wantSetup){
    bool attack=false;for(const auto&r:observed)if(r.v[11]==1&&(r.v[12]==0||r.v[12]==1)){attack=true;break;}
    if(attack)setupAbandoned=true;
    else{
     int reaction=std::max(0,12-tick),move=int(std::ceil(length(p,setupGoal)/4.5)),arrive=reaction+move;
     if(arrive<H-12&&forecast.path(p,setupGoal,reaction,move)&&forecast.life(setupGoal,arrive,12)==12){
      queue.assign(reaction,p);for(int k=1;k<=move;++k){double f=double(k)/move;
       queue.push_back({p.x+(setupGoal.x-p.x)*f,p.y+(setupGoal.y-p.y)*f});}
      setupFrames=int(queue.size());setupComplete=true;setupMoving=true;queuedFollow=false;queueKind=5;
     }else setupAbandoned=true;
    }
   }else if(!wantSetup&&length(p,setupGoal)<=.01)setupComplete=true;
   bool resumingGoal=false;
   if(!setupMoving&&continuingGoal){
    if(goalTail.empty()){
     if(goalEvent>=0)measureEarly(events[goalEvent],forecast);
     continuingGoal=false;
     if(forecast.life(p,0,H)==H){cell=stationaryRegion(forecast,p,0,H);cellEpoch=tick;}
    }else{
     bool safe=true;Point before=p;int invalidAt=-1,invalidHit=-1;
     // 已选动作与到达后的12帧停留足够安全，就继续执行；不能因落点在
     // 两秒末尾才有来弹，提前中断眼前仍安全的移动。
     int validationEnd=std::min(H,int(goalTail.size())+12);
     for(int k=1;k<=validationEnd&&safe;++k){Point q=goalTail[std::min(k-1,int(goalTail.size())-1)];
      int hit=k>=forecast.immune?forecast.frame(k).guardedHit(q,margin,INT32_MAX,nullptr,true,&before):-1;
      if(!inside(q)||length(before,q)>4.5001||(goalKind==6&&!cell.contains(q))||
        hit>=0){safe=false;invalidAt=k;invalidHit=hit;}
      before=q;
     }
     int wait=0,visible=tick;
     if(!safe&&invalidHit>=0){const auto&s=forecast.frame(invalidAt).shapes[invalidHit];
      visible=visibleSince(s);
      wait=std::clamp(visible+12-tick,0,12);
     }
     // 对新出现的威胁，反应期间沿原定路线走，不能瞬间停车来偷掉反应时间。
     if(!safe&&wait>0&&invalidAt>wait){
      int n=std::min({3,wait,int(goalTail.size())});
      queue.assign(goalTail.begin(),goalTail.begin()+n);goalTail.erase(goalTail.begin(),goalTail.begin()+n);
      queueKind=goalKind;queueEvent=goalEvent;queuedFollow=false;resumingGoal=true;
      if(goalKind==6||goalKind==7)recordAreaProof(wait,goalKind==6,invalidAt-1);
     }
     if(safe){int n=std::min(3,int(goalTail.size()));queue.assign(goalTail.begin(),goalTail.begin()+n);
      goalTail.erase(goalTail.begin(),goalTail.begin()+n);queueKind=goalKind;queueEvent=goalEvent;
      queuedFollow=false;resumingGoal=true;
      if(goalKind==6||goalKind==7)recordAreaProof(0,goalKind==6,validationEnd);
     }else if(!resumingGoal){
      if(wait>0){++late;lateDiagnostics.push_back({tick,3,invalidAt,wait,-1,-1,visible});}
      interruptedPlan=goalTail;interruptedLife=invalidAt;interruptedVisible=visible;
      if(goalEvent>=0){auto&e=events[goalEvent];e.arrive=std::max(e.depart,tick);e.q=p;e.recordedPath.clear();
       for(int at=e.depart+1;at<=tick;++at)e.recordedPath.push_back({trajectory[at][1],trajectory[at][2]});
       e.earlyTolerance=0;if(e.executed)measureEarly(e,forecast);
      }
      continuingGoal=false;goalTail.clear();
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
      for(double d=.5;d<=2&&!found;d+=.5)for(int sign:{-1,1}){Point test{q.x,q.y+sign*d};
       if(test.y>=lo&&test.y<=hi&&f.guardedHit(test,margin)<0){q=test;found=true;break;}}
      if(!found){ok=false;break;}}
     double low,high;if(!f.verticalBand(q,margin,ceiling,low,high)||high-low<1){ok=false;break;}
     double overlap=std::max(0.,std::min(hi,high)-std::max(lo,low));
     if(overlap<.5*std::min(hi-lo,high-low)){ok=false;break;}
     double target=(low+high)/2;q.y=from.y+std::clamp(target-from.y,-2.,2.);
     if(q.y<low||q.y>high||f.guardedHit(q,margin)>=0){ok=false;break;}
     path.push_back(q);lo=low;hi=high;
    }
    if(ok){int n=laneActive?12:24;queue.assign(path.begin(),path.begin()+n);followingFrames+=n-wait;laneFollowing=true;}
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
    forecast.cache.clear();
   }
   if(laneFollowing){queuedFollow=true;queueKind=2;}
   else if(forecast.unmaskedLife(p,39)==39){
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
   if(initialForecast==39){forecast.starts.pop_back();appendForecast(39,H+1);forecast.starts.push_back(forecast.rows.size());}
   int life=forecast.life(p,0,H);
   bool following=false;
   if(life>0&&life<=36){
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
       if(speed>1e-6&&speed<=2&&inside(end)&&forecast.path(p,end,0,H-1,false)){
        for(int k=1;k<=12;++k)queue.push_back({p.x+vx*k,p.y+vy*k});following=true;followingFrames+=12;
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
       continuingGoal=true;goalKind=queueKind;goalEvent=queueEvent;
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
   else if(life>0&&life<=36&&!cell.valid)planContinuation(true);
   if(!queue.empty()){}
   else if(life>36){
    if(forecast.count()>H&&forecast.life(p,0,H)==H){
     cell=stationaryRegion(forecast,p,0,H);cellEpoch=tick;areaFollowing=false;}
    queue.assign(std::min(3,life-36),p);
   }else {
    // 反应延迟从这次威胁首次可见时起算；完成一次移动不能把已付出的12帧重新归零。
    int reaction=12;
    if(life<H){int impending=forecast.frame(life).guardedHit(p,margin);
     if(impending>=0)reaction=std::clamp(visibleSince(forecast.frame(life).shapes[impending])+12-tick,0,12);
    }
    auto markLate=[&](int reason){int hit=forecast.frame(std::min(life,H-1)).guardedHit(p,margin),id=-1,part=-1,seen=-1;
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
    if(life<=reaction){markLate(1);reaction=0;}
    Point best=p;int bestMove=0,bestStay=-1;double bestLength=1e99;
    auto chooseStationary=[&](bool sameAreaOnly){
     best=p;bestMove=0;bestStay=-1;bestLength=1e99;
    std::vector<Point> candidates;
    for(double dy=-16;dy<=16;dy+=.5)for(double dx=-24;dx<=24;dx+=.5){Point q{p.x+dx,p.y+dy};if(inside(q))candidates.push_back(q);}
    for(double yy=-208;yy<=192;yy+=8)for(double xx=-184;xx<=184;xx+=8)candidates.push_back({xx,yy});
    std::stable_sort(candidates.begin(),candidates.end(),[&](Point a,Point b){
     bool aa=cell.contains(a),bb=cell.contains(b);if(aa!=bb)return aa;
     return length(p,a)<length(p,b);});
    for(Point q:candidates){if(sameAreaOnly&&!cell.contains(q))continue;double d=length(p,q);if(d<.2)continue;
     int move=std::max(1,int(std::ceil(d/2)));
     if(move>life-reaction-6)move=std::max(1,int(std::ceil(d/4.5)));
     int arrival=move+reaction;if(arrival>=H-12)continue;
     int stay=forecast.life(q,arrival,H-arrival);
     // 先找能维持到本预测窗口末端的最近站位；否则保留最长实际停留时间。
     int merit=stay==H-arrival?H:stay;
     if(merit<12||merit<bestStay||(merit==bestStay&&d>=bestLength))continue;
     if(!forecast.path(p,q,reaction,move))continue;
     best=q;bestMove=move;bestStay=merit;bestLength=d;
     if(merit==H)break;
    }
    if(preferReserve&&bestStay==H&&life>reaction+1){
     // 同档停留寿命还要比较持久通道的宽度，不能找到最近合法点就停止。
     // 在当前高度重建未来36..120帧均可停留的横向区间；只在旧点将失效时择位。
     // 这不是弹数/速度压力：沿边界流过的子弹不会额外缩短其间的自由区间。
     struct Band{double lo,hi;};std::vector<Band> bands;double lo=0;bool open=false;
     for(double xx=-184;xx<=184.5;xx+=.5){
      bool safe=xx<=184&&forecast.life({xx,p.y},36,H-36)==H-36;
      if(safe&&!open){lo=xx;open=true;}
      if(!safe&&open){bands.push_back({lo,xx-.5});open=false;}
     }
     HoldingStrip holding(forecast,p.y);
     struct Site {Point p;double flow,reserve,width,efficiency;};std::vector<Site> sites;
     double reach=4.5*(life-reaction-1);
     for(auto band:bands){
      double left=std::max(band.lo,p.x-reach),right=std::min(band.hi,p.x+reach);
      for(double xx=left;xx<=right+.001;xx+=.5)if(std::abs(xx-p.x)>.2&&(!sameAreaOnly||cell.contains({xx,p.y}))){
       double d=std::abs(xx-p.x),reserve=holding.reserve(xx);int travel=int(std::ceil(d/2));
       if(travel>life-reaction-1)travel=int(std::ceil(d/4.5));
       // 比较可持续后备空间与到达它所需的操作时间；12是既有反应时间。
       // 不因远处略宽就跑过去，也不把当前区域的可用性当成禁止择位的墙。
       sites.push_back({{xx,p.y},localEntryFlow({xx,p.y}),reserve,band.hi-band.lo,reserve/(1+travel/12.)});
      }
     }
     std::stable_sort(sites.begin(),sites.end(),[&](Site a,Site b){
      if(std::abs(a.efficiency-b.efficiency)>1e-9)return a.efficiency>b.efficiency;
      if(std::abs(a.reserve-b.reserve)>1e-9)return a.reserve>b.reserve;
      if(a.width!=b.width)return a.width>b.width;
      if(std::abs(a.flow-b.flow)>1e-9)return a.flow<b.flow;
      return length(p,a.p)<length(p,b.p);});
     for(auto site:sites){Point q=site.p;double d=length(p,q);int move=std::max(1,int(std::ceil(d/2)));
       if(move>life-reaction-1)move=int(std::ceil(d/4.5));
       int arrive=move+reaction;if(arrive>=life||arrive>=H-12)continue;
       if(forecast.life(q,arrive,H-arrive)!=H-arrive||!forecast.path(p,q,reaction,move))continue;
       best=q;bestMove=move;bestLength=d;break;
     }
    }
    // 最近的数学可站点常在极限缝边上。若附近有更宽且全程可到达的持续区域，
    // 优先把落点放进其内部；没有宽区域时仍保留合法细缝，不按卡名禁用。
    if(bestStay==H&&margin>0){
     std::vector<Point> centers{best};
     // 舒适度只能在最近可达落点附近居中，不能为了远处暂时空白的宽区域，
     // 主动穿到持续发弹的Boss身边。未出生的下一批弹本来就不在预测中。
     for(double r:{.5,1.,2.,4.})for(int dx=-1;dx<=1;++dx)for(int dy=-1;dy<=1;++dy)if(dx||dy){
      Point q{best.x+dx*r,best.y+dy*r};if(inside(q)&&length(p,q)<=bestLength+4)centers.push_back(q);}
     std::stable_sort(centers.begin(),centers.end(),[&](Point a,Point b){return length(p,a)<length(p,b);});
     bool centered=false;double requested=forecast.margin;
     for(double comfort:{8.,4.,2.}){if(comfort<=margin)continue;
      for(Point q:centers){if(sameAreaOnly&&!cell.contains(q))continue;double d=length(p,q);int move=std::max(1,int(std::ceil(d/2)));
       if(d<.2)continue;
       if(move>life-reaction-6)move=std::max(1,int(std::ceil(d/4.5)));
       int arrive=move+reaction;if(arrive>=H-12)continue;
       bool holds=forecast.life(q,arrive,H-arrive)==H-arrive;
       forecast.margin=comfort;holds=holds&&forecast.life(q,arrive,H-arrive)==H-arrive;forecast.margin=requested;
       if(!holds||!forecast.path(p,q,reaction,move))continue;
       best=q;bestMove=move;bestLength=d;centered=true;break;
      }if(centered)break;
     }
    }

    };
    bool sameArea=cell.contains(p);
    chooseStationary(false);
    if(sameArea&&bestStay<H){
     planContinuation(false);
     if(queue.empty())chooseStationary(false);
    }
    bool earlierContinuation=!queue.empty();
    // 固定站位找不到长寿命，不代表必须离开当前高度：先检验随时间移动的横向通道。
    // 只执行3帧后重新观察，不能把未来两秒的整条路线盲目提交。
    bool horizontalFallback=false;
    bool worseObservedFlow=localEntryFlow(best)>localEntryFlow(p)+1e-9;
    if(!earlierContinuation&&bestStay>0&&bestLength>24&&(std::abs(best.y-p.y)>16||worseObservedFlow)){
     auto path=horizontalContinuation(forecast,p,reaction);
     if(path.size()>=3){queue.assign(path.begin(),path.begin()+3);horizontalFallback=true;queuedFollow=false;
      horizontalFallbackFrames+=3;Point old=p;
      for(auto q:queue){if(length(old,q)>.01)++horizontalFallbackMovingFrames;old=q;}
      bool moving=false;old=p;for(auto q:queue){moving=moving||length(old,q)>.01;old=q;}
      if(moving){
       Event e=baseEvent(forecast,p,path.back(),reaction,life,std::max(1,H-reaction));
       e.kind=4;e.recordedPath.assign(path.begin(),path.begin()+3);e.warnings.insert(e.warnings.end(),reflectionWarnings.begin(),reflectionWarnings.end());
       seedArea(e,forecast,p);
       e.baseline(forecast.frame(0),margin);
       measureEarly(e,forecast);
       events.push_back(e);queueEvent=int(events.size())-1;queueKind=4;
      }

     }
    }
    if(!earlierContinuation&&!horizontalFallback&&bestStay<H)planContinuation(true);
    if(earlierContinuation||horizontalFallback||!queue.empty()){}
    else if(bestStay<0){queue.assign(1,p);markLate(2);}
    else {
     queuedFollow=false;
     // 持续落点已选好时，等到确需出发再动。保留既定的3帧迟按容错；
     // 不因为查询窗口固定为36帧，就总在碰撞前36帧抢先移动。
     int departure=reaction;
     if(bestStay==H){
      int runStart=-1;
      int last=std::min(life-1,H-bestMove-13);
      for(int start=reaction;start<=last+1;++start){
       bool safe=start<=last&&forecast.path(p,best,start,bestMove);
       if(safe&&runStart<0)runStart=start;
       if(!safe&&runStart>=0){int end=start-1;
        if(end-runStart>=3)departure=std::max(departure,end-3);
        runStart=-1;}
      }
     }
     queue.assign(departure,p);
     for(int k=1;k<=bestMove;++k){double f=double(k)/bestMove;queue.push_back({p.x+(best.x-p.x)*f,p.y+(best.y-p.y)*f});}
     // 事件仅在真的将失去原站位时产生；没有离散边界弹速度/弹数的持续加分。
     Event e{tick+departure,tick+departure+bestMove,tick+life,bestStay,p,best,false,0,0};
     e.kind=1;
     e.reactionWait=reaction;
     e.decision=tick;
     seedArea(e,forecast,p);
     // U取已见弹体在本次接触时刻的局部来向；已确定的加速不能因起步v=0而漏掉。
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
     Cell landing=stationaryRegion(forecast,best,arrive,bestStay==H?H:std::min(H,arrive+bestStay));
     e.regionAfter=landing.valid?int(std::round(landing.area()/.25)):0;
     e.gap=std::min(widths[0],widths[1]);events.push_back(e);
     queueKind=1;queueEvent=int(events.size())-1;
     if(queue.size()>3){goalTail.assign(queue.begin()+3,queue.end());queue.resize(3);
      continuingGoal=true;goalKind=1;goalEvent=queueEvent;
     }else{cell=std::move(landing);cellEpoch=tick;}
    }
   }
  }
  }
   }
  if(justClosed&&snapshots.size()<8)snapshots.push_back({tick,p,observed});
  Point next=queue.front();queue.erase(queue.begin());distance+=length(p,next);position=next;
  commands.push_back({tick,queueKind,queueEvent,p,next});
  if(queueEvent>=0&&tick>=events[queueEvent].depart&&length(p,next)>.01)events[queueEvent].executed=true;
  output[0]=next.x;output[1]=next.y;observed.clear();phases.clear();hints.clear();th10Hints.clear();laserHints.clear();phaseLasers.clear();interruptedPlan.clear();++tick;
  recent.emplace_back(tick-1,std::move(actual));while(recent.size()>120)recent.pop_front();
 }
};
Driver driver;
}
extern "C" {
void refuge_reset(int level){refuge::driver=refuge::Driver();refuge::driver.level=level;
 if(const char*value=std::getenv("BOSSRUSH_REFUGE_MARGIN"))refuge::driver.margin=std::clamp(std::atof(value),0.,4.);
 if(const char*value=std::getenv("BOSSRUSH_REFUGE_AREA_X"))refuge::driver.setupGoal.x=std::atof(value);
 if(const char*value=std::getenv("BOSSRUSH_REFUGE_AREA_Y"))refuge::driver.setupGoal.y=std::atof(value);
 if(const char*value=std::getenv("BOSSRUSH_REFUGE_TARGET_POLICY"))refuge::driver.preferReserve=std::string(value)!="nearest";
 if(const char*value=std::getenv("BOSSRUSH_REFUGE_AREA_DIAGNOSTICS"))refuge::driver.areaDiagnostics=std::string(value)=="1";
 if(!refuge::inside(refuge::driver.setupGoal))throw std::runtime_error("初始择位超出实际可动范围");}
void refuge_observe(const double* rows,int n){refuge::driver.observe(reinterpret_cast<const refuge::Row*>(rows),n);}
void refuge_observe_at(const double* rows,int n,double x,double y,int vulnerable){refuge::driver.observeAt(reinterpret_cast<const refuge::Row*>(rows),n,{x,y},vulnerable!=0);}
void refuge_hint(int id,double ax,double ay,double remaining,double activation,double vx,double vy){refuge::driver.hints[id]={ax,ay,remaining,activation,vx,vy};}
void refuge_th10_vector_hint(int id,double vx,double vy,double ax,double ay,double remaining,double spawn,double spawnVx,double spawnVy,double accelStart){
 refuge::driver.th10Hints[id]={vx,vy,ax,ay,remaining,spawn,spawnVx,spawnVy,accelStart};}
void refuge_laser_hint(int id,double x,double y,double len,double maximum,double angle,double speed,double childSpeed,double initial,double width,int kind,int pending){
 refuge::driver.laserHints[id]={x,y,len,maximum,angle,speed,childSpeed,initial,width,kind,pending};}
void refuge_phase_laser_hint(int id,double x,double y,double angle,double length,double width,double age,double start,double active,double despawn,double rotationLeft){
 refuge::driver.phaseLasers[id]={x,y,angle,length,width,age,start,active,despawn,rotationLeft};}
void refuge_step(double x,double y,double* output){refuge::driver.step(x,y,output);}
void refuge_protect(double frames){refuge::driver.protection=frames;}
void refuge_finish(const char* prefix){
 using namespace refuge;auto&d=driver;
 std::ofstream route(std::string(prefix)+".route.tsv");route<<std::setprecision(17)<<"frame\tx\ty\n";for(auto p:d.trajectory)route<<p[0]<<'\t'<<p[1]<<'\t'<<p[2]<<'\n';
 std::ofstream events(std::string(prefix)+".events.tsv");events<<"depart\tarrive\tdeadline\tpredicted_life\tx0\ty0\tx1\ty1\tgap\tU\tactual_closure\tactual_gap\tdelay_tolerance\twarning\ttraversal_gap\tpoint_closure\tenvelope_closure\tstream_selection\tstream_contacts\tintruder_contacts\tstream_span\tearly_tolerance\tregion_closure_tick\tregion_before_cells\tregion_after_cells\tregion_window_complete\treaction_wait\tkind\texecuted\tcause_id\tcause_part\tarea_before_cells\tmax_area_lost_cells\tarea_loss_tick\tcell_u0\tcell_v0\tcell_width\tcell_height\tcell_angle_radians\tarea_epoch\tarea_horizon\n";
 events<<std::setprecision(17);for(auto e:d.events)if(e.depart<d.tick)events<<e.depart<<'\t'<<e.arrive<<'\t'<<e.deadline<<'\t'<<e.life<<'\t'<<e.p.x<<'\t'<<e.p.y<<'\t'<<e.q.x<<'\t'<<e.q.y<<'\t'<<e.gap<<'\t'<<e.reading<<'\t'<<e.closed<<'\t'<<std::min(e.edges[0]+e.edges[1],e.edges[2]+e.edges[3])<<'\t'<<e.delayTolerance<<'\t'<<e.warning<<'\t'<<e.traversalEdges[0]+e.traversalEdges[1]<<'\t'<<e.pointClosed<<'\t'<<e.envelopeClosure<<'\t'<<e.streamSelection()<<'\t'<<e.streamContacts<<'\t'<<e.intruderContacts<<'\t'<<e.streamSpan<<'\t'<<e.earlyTolerance<<'\t'<<e.regionClosed<<'\t'<<e.regionBefore<<'\t'<<e.regionAfter<<'\t'<<(!e.stationaryCell.empty()&&d.tick>e.decision+120)<<'\t'<<e.reactionWait<<'\t'<<e.kind<<'\t'<<e.executed<<'\t'<<e.causeId<<'\t'<<e.causePart<<'\t'<<e.areaBefore<<'\t'<<e.maxAreaLost<<'\t'<<e.areaLossTick<<'\t'<<e.cellX0<<'\t'<<e.cellY<<'\t'<<e.cellW<<'\t'<<e.cellH<<'\t'<<e.cellAngle<<'\t'<<e.areaEpoch<<'\t'<<e.areaHorizon<<'\n';
 std::ofstream commands(std::string(prefix)+".commands.tsv");commands<<std::setprecision(17)<<"tick\tkind\tevent\tx\ty\tnext_x\tnext_y\n";
 for(const auto&c:d.commands)commands<<c.tick<<'\t'<<c.kind<<'\t'<<c.event<<'\t'<<c.p.x<<'\t'<<c.p.y<<'\t'<<c.q.x<<'\t'<<c.q.y<<'\n';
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
 std::ofstream meta(std::string(prefix)+".refuge.json");meta<<"{\"frames\":"<<d.tick<<",\"events\":"<<d.events.size()<<",\"collision_frames\":"<<d.collisions<<",\"margin_violation_frames\":"<<d.marginCollisions<<",\"late_notices\":"<<d.late<<",\"decisions\":"<<d.decisions<<",\"following_frames\":"<<d.followingFrames<<",\"distance\":"<<d.distance<<",\"position_margin\":"<<d.margin<<",\"first_reflection_prediction\":"<<d.firstReflectionPrediction<<",\"setup_goal\":["<<d.setupGoal.x<<','<<d.setupGoal.y<<"],\"setup_frames\":"<<d.setupFrames<<",\"setup_complete\":"<<d.setupComplete<<",\"setup_abandoned\":"<<d.setupAbandoned<<",\"horizontal_fallback_frames\":"<<d.horizontalFallbackFrames<<",\"horizontal_fallback_moving_frames\":"<<d.horizontalFallbackMovingFrames<<",\"target_policy\":\""<<(d.preferReserve?"reserve":"nearest")<<"\"}";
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
