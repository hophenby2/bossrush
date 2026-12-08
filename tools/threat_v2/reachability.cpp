// 完整轨迹与控制器横线的相交审计。这里只做可达性筛选，不改变判定或压力权重。
#include <algorithm>
#include <cmath>
#include <vector>
extern "C" double complete_distance(const float*,double,double,double);
namespace {
struct P{double x,y;};
P operator-(P a,P b){return {a.x-b.x,a.y-b.y};}
double cross(P a,P b){return a.x*b.y-a.y*b.x;}
double point_segment(P p,P a,P b){P d=b-a,q=p-a;double l=d.x*d.x+d.y*d.y;
 double t=l>0?std::clamp((q.x*d.x+q.y*d.y)/l,0.,1.):0.;return std::hypot(q.x-t*d.x,q.y-t*d.y);}
double segments(P a,P b,P c,P d){
 double ab_c=cross(b-a,c-a),ab_d=cross(b-a,d-a),cd_a=cross(d-c,a-c),cd_b=cross(d-c,b-c);
 if(ab_c*ab_d<=0&&cd_a*cd_b<=0&&std::max(std::min(a.x,b.x),std::min(c.x,d.x))<=std::min(std::max(a.x,b.x),std::max(c.x,d.x))
  &&std::max(std::min(a.y,b.y),std::min(c.y,d.y))<=std::min(std::max(a.y,b.y),std::max(c.y,d.y)))return 0;
 return std::min({point_segment(a,c,d),point_segment(b,c,d),point_segment(c,a,b),point_segment(d,a,b)});
}
std::vector<P> vertices(const float* r){
 double a=std::abs(r[6]),b=std::abs(r[7]),angle=r[8]*3.14159265358979323846/180,co=std::cos(angle),si=std::sin(angle);
 std::vector<P> v;
 if(int(r[3])==2)v={{-a,-b},{a,-b},{a,b},{-a,b}};
 else {double c=std::abs(r[14]),w=std::abs(r[15])*.5;v={{0,0},{a,w},{a+b,w},{a+b+c,0},{a+b,-w},{a,-w}};}
 for(auto& p:v){double x=p.x;p={r[4]+x*co-p.y*si,r[5]+x*si+p.y*co};}return v;
}
std::vector<P> hull(std::vector<P> v){
 std::sort(v.begin(),v.end(),[](P a,P b){return a.x<b.x||(a.x==b.x&&a.y<b.y);});
 v.erase(std::unique(v.begin(),v.end(),[](P a,P b){return a.x==b.x&&a.y==b.y;}),v.end());
 if(v.size()<3)return v;
 std::vector<P> h(v.size()*2);int k=0;
 for(auto p:v){while(k>=2&&cross(h[k-1]-h[k-2],p-h[k-1])<=0)--k;h[k++]=p;}
 int bottom=k+1;for(int i=int(v.size())-2;i>=0;--i){auto p=v[i];while(k>=bottom&&cross(h[k-1]-h[k-2],p-h[k-1])<=0)--k;h[k++]=p;}
 h.resize(k-1);return h;
}
double polygon_segment(const std::vector<P>& v,P a,P b){
 if(v.empty())return 1e9;if(v.size()==1)return point_segment(v[0],a,b);
 double result=1e9;bool pos_a=false,neg_a=false,pos_b=false,neg_b=false;
 for(size_t i=0;i<v.size();++i){P c=v[i],d=v[(i+1)%v.size()];result=std::min(result,segments(a,b,c,d));
  double ca=cross(d-c,a-c),cb=cross(d-c,b-c);pos_a|=ca>1e-10;neg_a|=ca< -1e-10;pos_b|=cb>1e-10;neg_b|=cb< -1e-10;}
 if(v.size()>2&&(!(pos_a&&neg_a)||!(pos_b&&neg_b)))return 0;
 return result;
}
double bound(const float* r){if(int(r[3])==0)return std::abs(r[6]);if(int(r[3])==2)return std::hypot(r[6],r[7]);
 return std::hypot(std::abs(r[6])+std::abs(r[7])+std::abs(r[14]),std::abs(r[15])*.5);}
double current(const float* r,P a,P b,double radius){
 if(int(r[3])==0)return point_segment({r[4],r[5]},a,b)-std::abs(r[6])-radius;
 if(int(r[3])==3&&(r[15]<=0||r[6]+r[7]+r[14]<=0))return 1e9;
 double inside=std::min(complete_distance(r,a.x,a.y,radius),complete_distance(r,b.x,b.y,radius));
 if(inside<=0)return inside;
 return polygon_segment(vertices(r),a,b)-(int(r[3])==3?0:radius);
}
}
// 两列：当前判定到整条可动横线的最小余量；含相邻记录保守扫掠包络的余量。
extern "C" void complete_reachability(const float* rows,const float* previous,const float* elapsed,int count,
 double xmin,double xmax,double y,double radius,double* out){
 P a{xmin,y},b{xmax,y};
 for(int i=0;i<count;++i){const float* r=rows+i*20;const float* old=previous+i*20;
  double now=current(r,a,b,radius),swept=now;
  if(elapsed[i]>0&&old[11]==1&&old[12]<3&&!(int(old[3])==3&&(old[15]<=0||old[6]+old[7]+old[14]<=0))){
   int shape=int(r[3]);double extra=shape==3?0:radius;
   if(shape==0||int(old[3])!=shape||std::abs(r[8]-old[8])>1e-5){
    // 圆的线性位移是胶囊。转动/换形状用最大外接圆保守覆盖，不冒险删掉转入横线的分部。
    swept=std::min(swept,segments({old[4],old[5]},{r[4],r[5]},a,b)-std::max(bound(r),bound(old))-extra);
   }else{auto v=vertices(r),last=vertices(old);v.insert(v.end(),last.begin(),last.end());swept=std::min(swept,polygon_segment(hull(v),a,b)-extra);}
  }
  out[2*i]=now;out[2*i+1]=swept;
 }
}
