#define REFUGE_LIBRARY
#include "refuge_kernel.cpp"
#include <cassert>
using namespace refuge;
Row circle(int id,double x,double y,double r){
 Row row{};row.v[1]=id;row.v[3]=0;row.v[4]=x;row.v[5]=y;row.v[6]=row.v[7]=r;row.v[11]=1;return row;
}
int main(){
 Point p{0,-176};
 {RefugeRegion r(p);r.seed(p);Frame f;f.add(circle(1,0,-176,3),33);
  assert(f.guardedHit(p,1)>=0);assert(r.advance(f,1,true,10));} // 旧点被占，区域仍可留。
 {RefugeRegion r(p);for(int y=0;y<r.N;++y)for(int x=0;x<r.N;++x){
   Point q=r.point(x,y);r.domain[y*r.N+x]=std::abs(q.x)<=2&&std::abs(q.y+176)<=2;}
  r.seed(p);Frame f;f.add(circle(1,0,-176,5),33);assert(!r.advance(f,1,true,10));} // 整块区域确实关闭。
 {RefugeRegion r(p);r.seed(p);Frame empty;assert(r.advance(empty,1,true,10));
  int diagonal=(48+9)*r.N+48+9,straight=48*r.N+48+9;
  assert(!r.reachable[diagonal]&&r.reachable[straight]);} // 欧氏移速，非对角超速。
 for(double speed:{.5,1.,10.}){
  RefugeRegion r(p);r.seed(p);
  for(int t=0;t<120;++t){Frame f;
   for(int i=0;i<40;++i){f.add(circle(i+1,-8,-300+i*12+speed*t,2),33);f.add(circle(i+101,8,-300+i*12+speed*t,2),33);}
   assert(r.advance(f,1,true,1000));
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
 std::cout<<"PASS 区域可达性：旧点接触不等于关闭、整区覆盖、欧氏移速与三档平行弹速\n";
}
