// 完整采样的局部场：按真正父对象聚合，支持本次校准涉及的圆、旋转框和锥端激光。
#include <algorithm>
#include <cmath>
#include <limits>
#include <vector>
namespace {
constexpr double pi=3.14159265358979323846;
double segment(double x,double y,double ax,double ay,double bx,double by){
 const double dx=bx-ax,dy=by-ay,l=dx*dx+dy*dy;
 const double t=l>0?std::clamp(((x-ax)*dx+(y-ay)*dy)/l,0.,1.):0.;
 return std::hypot(x-ax-t*dx,y-ay-t*dy);
}
double distance(const float* r,double x,double y,double radius){
 const double dx=x-r[4],dy=y-r[5],a=std::abs(r[6]),b=std::abs(r[7]);
 const int shape=int(r[3]);
 if(shape==0)return std::hypot(dx,dy)-a-radius;
 const double angle=r[8]*pi/180,co=std::cos(angle),si=std::sin(angle);
 const double u=dx*co+dy*si,v=-dx*si+dy*co;
 if(shape==2){
  const double qx=std::abs(u)-a,qy=std::abs(v)-b;
  return std::hypot(std::max(qx,0.),std::max(qy,0.))+std::min(std::max(qx,qy),0.)-radius;
 }
 // 原THlib激光检查自机中心，w/2是最大半宽，不额外膨胀自机圆。
 const double c=std::abs(r[14]),w=std::abs(r[15])*.5,length=a+b+c;
 if(w<=0||length<=0)return 1e9;
 const double px[]={0,a,a+b,length,a+b,a};
 const double py[]={0,w,w,0,-w,-w};
 bool inside=false;double result=1e9;
 for(int i=0,j=5;i<6;j=i++){
  result=std::min(result,segment(u,v,px[j],py[j],px[i],py[i]));
  if((py[i]>v)!=(py[j]>v) && u<(px[j]-px[i])*(v-py[i])/(py[j]-py[i])+px[i])inside=!inside;
 }
 return inside?-result:result;
}
}
extern "C" double complete_distance(const float* r,double x,double y,double radius){return distance(r,x,y,radius);}
// out列：F、m、O、K、U、移动弹数。U缺测为NaN；不读出生位置或发弹源。
extern "C" void complete_field(const float* rows,const float* previous,const float* elapsed,int count,
 const double* xs,int width,double y,double radius,double comfort,double jitter,double kinetic_range,double* out){
 for(int j=0;j<width;++j){
  double flow=0,maximum=0,nearest=1e9,nearest_speed=0,sx=0,sy=0;int moving=0;
  for(int begin=0;begin<count;){
   int end=begin+1;while(end<count&&rows[end*20+1]==rows[begin*20+1])++end;
   double parent_q=0,parent_m=1e9,parent_speed=0,reading_m=1e9,reading_vx=0,reading_vy=0;
   for(int i=begin;i<end;++i){
    const float* r=rows+i*20;const float* old=previous+i*20;
    if(r[11]!=1||r[12]>=3)continue;
    const double dt=elapsed[i],vx=dt>0?(r[4]-old[4])/dt:0,vy=dt>0?(r[5]-old[5])/dt:0;
    double speed=std::hypot(vx,vy);
    const int shape=int(r[3]);
    // 只有非旋转长光可用中心和包围半径作快速排除；宽度与长度变化留给真几何。
    if(shape!=3){
     const double bound=shape==0?std::abs(r[6]):std::hypot(r[6],r[7]);
     const double reach=bound+radius+3*(comfort+speed*jitter);
     if(std::abs(y-r[5])>std::max(reach,32.+bound+radius) && std::abs(y-r[5])-bound-radius>=nearest)continue;
    }
    const double m=distance(r,xs[j],y,radius);
    // 旋转或伸长的激光用判定表面的实际法向速度，不能把静止原点误认作静止激光。
    if(shape==3){
     // 锚点沿轴滑动不等于侧边扫过；速度必须完全由此处判定边界的位移决定。
     speed=dt>0&&old[15]>0&&old[6]+old[7]+old[14]>0 ? std::abs(distance(old,xs[j],y,radius)-m)/dt : 0.;
    }
    if(m<parent_m){parent_m=m;parent_speed=speed;}
    const double tolerance=comfort+speed*jitter;
    if(m<=3*tolerance){
     const double q=std::exp(-std::max(m,0.)/tolerance)*std::max(speed/2.,.15);
     parent_q=std::max(parent_q,q);
    }
    if(shape!=3&&r[12]==0&&m<reading_m){reading_m=m;reading_vx=vx;reading_vy=vy;}
   }
   flow+=parent_q;maximum=std::max(maximum,parent_q);
   if(parent_m<nearest){nearest=parent_m;nearest_speed=parent_speed;}
   const double speed=std::hypot(reading_vx,reading_vy);
   if(reading_m<=32&&speed>1e-6){sx+=reading_vx/speed;sy+=reading_vy/speed;++moving;}
   begin=end;
  }
  double* target=out+j*6;target[0]=flow;target[1]=nearest;target[2]=std::max(0.,flow-maximum);
  target[3]=nearest<kinetic_range?std::pow(nearest_speed/4.,2):0.;
  target[4]=moving?180/pi*std::sqrt(-2*std::log(std::clamp(std::hypot(sx,sy)/moving,1e-12,1.))):std::numeric_limits<double>::quiet_NaN();
  target[5]=moving;
 }
}
