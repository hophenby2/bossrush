// 录像对照的纯观测接口；与正式求解器共用速度估计、a=0投影及几何。
// 审计目标与路线只在事后被评估，不传入在线求解器的目标选择。
#ifndef REFUGE_LIBRARY
#define REFUGE_LIBRARY
#endif
#include "../threat_v2/refuge_kernel.cpp"
namespace {
using namespace refuge;
std::unordered_map<int64_t,Row> previous;
std::unique_ptr<Capture> forecast;
std::vector<Moving> motions;
int level=33;
double guard=1;
constexpr int H=120;
Capture& currentForecast(){
 if(!forecast){forecast=std::make_unique<Capture>(level);forecast->margin=guard;
  forecast->rows.reserve(motions.size()*(H+1));
  for(int t=0;t<=H;++t){forecast->starts.push_back(forecast->rows.size());
   for(const auto&m:motions)forecast->rows.push_back(extrapolateObserved(m,t));
  }
  forecast->starts.push_back(forecast->rows.size());
 }
 return *forecast;
}
}
extern "C" {
void replay_projection_reset(int l,double margin){level=l;guard=margin;previous.clear();forecast.reset();motions.clear();playerMotion=PlayerMotion(l);}
void replay_projection_observe(const double*data,int n){
 motions.clear();std::unordered_map<int64_t,Row> next;
 for(int i=0;i<n;++i){Row r;std::copy(data+i*20,data+(i+1)*20,r.v);
  int64_t key=int64_t(r.v[1])*65536+int64_t(r.v[2]);auto old=previous.find(key);
  motions.push_back(observedMotion(r,old==previous.end()?nullptr:&old->second,1));next[key]=r;
 }
 previous.swap(next);forecast.reset();
}
// 返回当前观测下的固定点寿命、可观察到的窗口长度及是否被截断。
void replay_projection_point(double x,double y,int arrive,double*out){
 auto&c=currentForecast();Point p{x,y};int available=std::max(0,H-arrive);
 int life=c.life(p,arrive,available);out[0]=life;out[1]=available;out[2]=life==available;
}
// 返回路径安全与到达后寿命。拒绝实际按键不可能执行的路径。
void replay_projection_path(double x,double y,const double*data,int n,int depart,double*out){
 auto&c=currentForecast();Point p{x,y};std::vector<Point> path;
 for(int i=0;i<n;++i)path.push_back({data[2*i],data[2*i+1]});
 int arrive=depart+n,available=std::max(0,H-arrive);
 out[0]=c.inputPath(p,path,depart);out[1]=available&&n?c.life(path.back(),arrive,available):0;
 out[2]=available;out[3]=out[1]==available;
}
// 候选目标只作事后审计，不写入在线控制器。
// 返回旧点寿命、移动帧、出发帧、停留帧、择位代价、近期入口通量。
void replay_projection_target(double x,double y,double qx,double qy,double*out){
 auto&c=currentForecast();Point p{x,y};int life=c.life(p,0,H);
 auto path=playerMotion.route(p,{qx,qy});
 if(int(path.size())>life-6)path=playerMotion.route(p,{qx,qy},true);
 // 路线作为待核验的外部输入。源点等待、移动及目标等待均需通过同一张预测图。
 Point goal=path.empty()?p:path.back();
 out[0]=life;out[1]=path.size();out[2]=-1;out[3]=0;out[4]=1e99;
 out[5]=driver.localEntryFlow(goal);
 if(!inside(p)||!inside(goal)||path.size()>H)return;
 SafetyRegions atlas(c,p);
 auto terminal=atlas.map(H,H+1);
 Driver audit;audit.margin=guard;
 for(int wait=0;wait<=H-int(path.size()) && (!wait||wait<life);++wait){
  const int arrival=wait+int(path.size());
  if(!c.inputPath(p,path,wait)||c.life(goal,arrival,H+1-arrival)<H+1-arrival)continue;
  std::vector<Point> plan(wait,p);
  plan.insert(plan.end(),path.begin(),path.end());
  plan.resize(H,goal);
  auto choice=audit.measureRegionPlan(c,atlas,p,std::move(plan),&terminal,out[4]);
  if(choice.cost<out[4]){out[2]=wait;out[3]=H-arrival;out[4]=choice.cost;}
  if(path.empty())break;
 }
}
// 局部48×48的真实连通可停留点集，排除墙外或不连通空间。
// 超出观测120帧时明确返回截断，不把未观察部分当作安全。
void replay_projection_region(double x,double y,int arrive,int horizon,double*out){
 auto&c=currentForecast();int available=std::max(0,H-arrive);
 std::fill(out,out+6,0.);out[4]=available;out[5]=horizon>available;
 if(horizon>available)return;
 constexpr double step=.5;constexpr int W=97,C=48;
 std::vector<unsigned char> free(W*W,1);Point p{x,y};
 for(int yy=0;yy<W;++yy)for(int xx=0;xx<W;++xx)if(!inside({x+(xx-C)*step,y+(yy-C)*step}))free[yy*W+xx]=0;
 double room=32;
 for(int t=arrive;t<arrive+horizon;++t){const auto&f=c.frame(t);room=std::min(room,f.operatingRoom(p));
  for(const auto&s:f.shapes){
   int xl=std::max(0,int(std::ceil((s.x0-guard-x)/step))+C),xr=std::min(W-1,int(std::floor((s.x1+guard-x)/step))+C);
   int yl=std::max(0,int(std::ceil((s.y0-guard-y)/step))+C),yr=std::min(W-1,int(std::floor((s.y1+guard-y)/step))+C);
   for(int yy=yl;yy<=yr;++yy)for(int xx=xl;xx<=xr;++xx)if(free[yy*W+xx]&&f.guardedShapeHit(s,{x+(xx-C)*step,y+(yy-C)*step},guard))free[yy*W+xx]=0;
  }
 }
 out[3]=room;
 if(!free[C*W+C])return;
 std::vector<int> stack{C*W+C};free[stack[0]]=2;
 for(size_t i=0;i<stack.size();++i){int xx=stack[i]%W,yy=stack[i]/W;
  for(auto d:{std::pair<int,int>{1,0},{-1,0},{0,1},{0,-1}}){int nx=xx+d.first,ny=yy+d.second;
   if(nx>=0&&nx<W&&ny>=0&&ny<W&&free[ny*W+nx]==1){free[ny*W+nx]=2;stack.push_back(ny*W+nx);}
  }
 }
 int l=C,r=C,b=C,t=C;
 while(l>0&&free[C*W+l-1]==2)--l;while(r+1<W&&free[C*W+r+1]==2)++r;
 while(b>0&&free[(b-1)*W+C]==2)--b;while(t+1<W&&free[(t+1)*W+C]==2)++t;
 out[0]=stack.size()*step*step;out[1]=(r-l)*step;out[2]=(t-b)*step;
}
}
