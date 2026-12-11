#define REFUGE_LIBRARY
#include "refuge_kernel.cpp"
#include <cassert>
using namespace refuge;

Capture emptyField(){
 Capture c(33);c.margin=1;
 for(int t=0;t<=121;++t)c.starts.push_back(0);
 return c;
}
int main(){
 playerMotion=PlayerMotion(33);Point p{0,-176};
 {
  auto c=emptyField();SafetyRegions atlas(c,p);
  std::vector<Point> path;for(int t=1;t<=6;++t)path.push_back({2.*t,p.y});
  atlas.occupied[atlas.index({6,p.y})].lo=uint64_t(1)<<3;
  RegionCorridors corridor(atlas,p,path);
  assert(!corridor.valid(0)&&corridor.valid(1));
  auto windows=corridor.windows(0,3);assert(windows.size()==1&&windows[0]==std::make_pair(1,4));
  // 旧坐标之后被经过不影响已经离开的通道。
  atlas.occupied[atlas.index({6,p.y})]={};
  atlas.occupied[atlas.index(p)].lo=uint64_t(1)<<3;
  assert(RegionCorridors(atlas,p,path).valid());
 }
 {
  auto c=emptyField();SafetyRegions atlas(c,p);
  std::vector<Point> path{{2,p.y},{4,p.y},{2,p.y},p};
  atlas.occupied[atlas.index({4,p.y})].lo=uint64_t(1)<<2;
  RegionCorridors corridor(atlas,p,path);
  assert(!corridor.valid()&&corridor.firstInvalid(0,path.size())==2);
 }
 {
  // 位图切片与原逐格面积掩码逐位相同，覆盖小数相位与四周板边钳位。
  for(Point origin:std::vector<Point>{{0,-176},{.18,-175.59},{183.5,-207.5},{-183.82,-207.82},{184,-208}}){
   auto c=emptyField();SafetyRegions atlas(c,origin);
   for(int i=0;i<atlas.w*atlas.h;++i){uint64_t hash=uint64_t(i+1)*0x9e3779b97f4a7c15ull;
    atlas.occupied[i]={hash,hash^(hash>>17)};}
   ControlRooms rooms(atlas);
   for(int t:{0,1,15,60,120})for(int y:{0,1,20,atlas.h/2,atlas.h-2,atlas.h-1})for(int x:{0,1,20,atlas.w/2,atlas.w-2,atlas.w-1}){
    Point q{atlas.x0+x,atlas.y0+y};ControlRooms::Mask expected{};
    for(int yy=0;yy<41;++yy)for(int xx=0;xx<41;++xx){Point sample{
      std::clamp(q.x+xx-20,-184.,184.),std::clamp(q.y+yy-20,-208.,playerMotion.top)};
     int i=atlas.index(sample),bit=yy*41+xx;
     if(i>=0&&atlas.blocked(i,t,t+1))expected[bit/64]|=uint64_t(1)<<(bit%64);}
    assert(rooms.mask(t,q)==expected);
   }
  }
 }
 {
  auto c=emptyField();c.barriers.resize(121);Row identity{};
  identity.v[1]=-1;identity.v[3]=14;identity.v[6]=10;identity.v[7]=12;identity.v[11]=1;
  for(auto&frame:c.barriers)frame.push_back(identity);
  SafetyRegions atlas(c,p);assert(!atlas.blocked(atlas.index({11,0}),0,121));
  // 身份环壳不封住真实开口；实际正ID的环形攻击仍必须阻挡。
  for(auto&frame:c.barriers)frame[0].v[1]=1;c.cache.clear();
  SafetyRegions actual(c,p);assert(actual.blocked(actual.index({11,0}),0,121));
 }
 {
  auto c=emptyField();SafetyRegions atlas(c,p);SafeIntervalRegions graph(atlas);
  int id=graph.at(p);assert(id>=0);const auto&r=graph.regions[id];
  assert((r.rect.right-r.rect.left+1)*(r.rect.top-r.rect.bottom+1)>1);
  assert(r.windows.size()==1&&r.windows[0]==std::make_pair(0,121));
  assert(graph.reachableHorizon(id,0,120)==120);
 }
 {
  auto c=emptyField();SafetyRegions certified(c,p);
  // 故意替换Capture的判定缓存，核对依赖边界：规划认证只读已给定的安全区，
  // 不在已安全的路线后面偷偷再跑一遍Capture::inputPath或弹体判定。
  Row obstacle{};obstacle.v[1]=1;obstacle.v[3]=2;obstacle.v[4]=p.x;obstacle.v[5]=p.y;
  obstacle.v[6]=obstacle.v[7]=1000;obstacle.v[11]=1;
  for(int t=0;t<=120;++t){c.cache[t]=Frame{};c.cache[t].add(obstacle,33);}
  assert(!c.inputPath(p,std::vector<Point>(120,p),0));
  Driver d;auto waiting=d.measureRegionPlan(c,certified,p,{p});
  assert(!waiting.path.empty()&&waiting.cost==0&&waiting.end==121);
 }
 {
  auto c=emptyField();c.starts.clear();
  for(int t=0;t<=120;++t){c.starts.push_back(c.rows.size());Row bullet{};
   bullet.v[1]=1;bullet.v[3]=0;bullet.v[4]=60-2*t;bullet.v[5]=p.y;
   bullet.v[6]=bullet.v[7]=3;bullet.v[11]=1;c.rows.push_back(bullet);}
  c.starts.push_back(c.rows.size());SafetyRegions atlas(c,p);Driver d;
  auto plan=d.chooseRegion(c,p,0,nullptr,&atlas);assert(!plan.path.empty());
  auto measured=d.measureRegionPlan(c,atlas,p,plan.path);
  assert(std::abs(plan.cost-measured.cost)<1e-6);
  // 图边增量与独立完整积分必须相同，等待前14帧也保留实际移动历史。
 }
 {
  auto c=emptyField();c.starts.clear();c.preferenceFromPrediction=true;
  for(int t=0;t<=120;++t){c.starts.push_back(c.rows.size());
   for(int side:{-1,1}){Row wall{};wall.v[1]=side+2;wall.v[3]=2;wall.v[4]=side*8;
    wall.v[6]=2;wall.v[7]=10000;wall.v[11]=1;wall.v[18]=10*t*std::tan(pi/180);c.rows.push_back(wall);}}
  c.starts.push_back(c.rows.size());SafetyRegions atlas(c,p);Driver d;
  auto plan=d.chooseRegion(c,p,0,nullptr,&atlas);
  assert(!plan.path.empty()&&plan.end>4&&plan.end<121);
  auto route=plan.path;route.resize(plan.end-1,route.back());
  assert(RegionCorridors(atlas,p,route).valid());
  // 模糊带在远期覆盖整个通道时，只声明真正可认证的窗口，不伪称120帧安全。
 }
 {
  auto c=emptyField();c.starts.clear();
  for(int t=0;t<=120;++t){c.starts.push_back(c.rows.size());Row wall{};
   wall.v[1]=1;wall.v[3]=2;wall.v[4]=p.x+4.46;wall.v[5]=p.y+2.14;
   wall.v[6]=wall.v[7]=3;wall.v[11]=1;c.rows.push_back(wall);}
  c.starts.push_back(c.rows.size());SafetyRegions atlas(c,p);Driver d;
  assert(c.frame(0).guardedHit(p,1)<0&&atlas.blocked(atlas.index(p),0,121));
  auto plan=d.chooseRegion(c,p,0,nullptr,&atlas);assert(!plan.path.empty()&&length(plan.path.front(),p)>1);
  auto route=plan.path;route.resize(plan.end-1,route.back());assert(RegionCorridors(atlas,p,route).valid());
  assert(atlas.blocked(atlas.index(p),0,121)); // 仅允许离开当前状态，不把失效入口改涂成安全区。
 }
 std::cout<<"PASS 区域通道：有效时间窗、延后开放、移动后旧点、认证复用与有限预测窗口\n";
}
