// Retrospective geometry only. Never loaded by the online controller.
#define REFUGE_LIBRARY
#ifndef AUDIT_GEOMETRY_KERNEL
#define AUDIT_GEOMETRY_KERNEL "refuge_kernel.cpp"
#endif
#include AUDIT_GEOMETRY_KERNEL
extern "C" {
void actual_window_motion(int level,int host){
 refuge::playerMotion=refuge::PlayerMotion(level);refuge::playerMotion.hostStorage=host;
}
void actual_window_simulate(const int*keys,const double*rates,int count,double x,double y,double*out){
 refuge::Point p{x,y};for(int i=0;i<count;++i){int k=keys[i];refuge::playerMotion.rate=rates[i];
  p=refuge::playerMotion.step(p,int(bool(k&128))-int(bool(k&64)),int(bool(k&16))-int(bool(k&32)),k&4);
  out[2*i]=p.x;out[2*i+1]=p.y;
 }
}
void* actual_window_frame(const double*rows,int count,int level){
 auto*f=new refuge::Frame;for(int i=0;i<count;++i)f->add(reinterpret_cast<const refuge::Row*>(rows)[i],level);return f;
}
int actual_window_hit(void*frame,double x,double y,double oldX,double oldY,double margin){
 auto&f=*static_cast<refuge::Frame*>(frame);refuge::Point q{x,y},old{oldX,oldY};
 return !refuge::inside(q)||f.guardedHit(q,margin,INT32_MAX,nullptr,true,&old)>=0;
}
void actual_window_delete(void*frame){delete static_cast<refuge::Frame*>(frame);}
}
