// 对已经选出的路线补测相对来弹速度；不改弹场、不把发射源位置引入U。
#include "complete_kernel.cpp"
extern "C" void complete_nearest_velocity(const float* rows,const float* previous,const float* elapsed,int count,
 const double* xs,int width,double y,double radius,double* output){
 for(int j=0;j<width;++j){
  double closest=1e9,vx=0,vy=0,nx=0,ny=0;
  for(int i=0;i<count;++i){
   const float* r=rows+i*20;const float* old=previous+i*20;
   if(r[11]!=1||r[12]>=3)continue;
   const double d=distance(r,xs[j],y,radius);
   if(d>=closest)continue;
   closest=d;nx=ny=0;const double dt=elapsed[i];vx=dt>0?(r[4]-old[4])/dt:0;vy=dt>0?(r[5]-old[5])/dt:0;
   if(int(r[3])==3){
    const double normal=dt>0&&old[15]>0&&old[6]+old[7]+old[14]>0?(distance(old,xs[j],y,radius)-d)/dt:0,eps=.001;
    const double gx=(distance(r,xs[j]+eps,y,radius)-distance(r,xs[j]-eps,y,radius))/(2*eps);
    const double gy=(distance(r,xs[j],y+eps,radius)-distance(r,xs[j],y-eps,radius))/(2*eps);
    const double length=std::hypot(gx,gy);
    if(length>1e-8){nx=gx/length;ny=gy/length;vx=normal*nx;vy=normal*ny;}
   }
  }
  output[j*5]=closest;output[j*5+1]=vx;output[j*5+2]=vy;output[j*5+3]=nx;output[j*5+4]=ny;
 }
}
