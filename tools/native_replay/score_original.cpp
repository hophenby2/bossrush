// 原版录像只读适配器。只向 Difficulty 提交观测、实测位置和原输入。
#define REFUGE_LIBRARY
#define REFUGE_SCORED
#define REFUGE_ROOM
#define REFUGE_METRICS
#define REFUGE_REFRESH 15
#include "../threat_v2/refuge_kernel.cpp"
using namespace refuge;
#define API extern "C" __attribute__((visibility("default")))
struct Seen { Row row{}; Point priorSpeed{}; bool hasPriorSpeed=false; };
struct Command {Point p; int input; double rate;};
struct ReplayScore {
 Difficulty data;
 RestartHistory restarts;
 std::deque<std::pair<int,Frame>> recent;
 std::vector<Command> commands;
 std::unordered_map<int64_t,Seen> last,now;
 int frame=0;
};
static ReplayScore rep;
API void beginStage(int level){
 rep=ReplayScore{};
 playerMotion=PlayerMotion(level);
}
static inline int64_t keyOf(const Row&r){return int64_t(r.v[1])*65536+int64_t(r.v[2]);}
API void scoreFrame(double x,double y,int input,double rate,int vulnerable,const Row*rr,int n){
 int t=rep.frame++;Point p{x,y};
 playerMotion.rate=rate;
 rep.commands.push_back({p,input,playerMotion.rate});
 auto& f=rep.recent.emplace_back(t,Frame{}).second;
 std::unordered_map<int64_t,Moving> motion;
 std::vector<Row> observed(rr,rr+n);
 rep.now.clear();
 for(const Row&r:observed){
  // 保护中保留弹场观测与速度历史。实际接触和所有按键扰动共用可受伤窗口。
  if(vulnerable)f.add(r,playerMotion.level);
  auto key=keyOf(r);
  auto it=rep.last.find(key);
  auto*old=it==rep.last.end()?nullptr:&it->second;
  if(t%3==0){
    auto m=observedMotion(r,old?&old->row:nullptr,old?1:0);
    if(r.v[3]<=2&&r.v[12]==0){
     auto spread=directionPerceptionSpread({m.vx,m.vy});
     m.uncertaintyX=spread.x;m.uncertaintyY=spread.y;
     if(old&&old->hasPriorSpeed&&r.v[11]==1&&r.v[16]==1&&old->row.v[3]==r.v[3]){
      const auto*v=old->row.v;
      m.arc=ObservedArc::fit(old->priorSpeed,{v[14],v[15]},{m.vx,m.vy});
      if(!m.resumeAt)rep.restarts.apply(r,m.arc,p);
     }
    }
    motion[key]=m;
  }
  auto &s=rep.now[key];s.row=r;
  if(old){
   auto v=old->row.v;
   s.priorSpeed={v[14],v[15]};
   s.hasPriorSpeed=r.v[3]<=2 && r.v[12]==0 && r.v[11]==1 && r.v[16]==1 &&
                       v[3]==r.v[3] && v[12]==0 && v[11]==1 && v[16]==1;
  }
 }
 for(const auto &e:rep.now){
  auto &s=e.second;
  if(!s.hasPriorSpeed||bulletTiming(s.row.v))continue;
  auto &prev=rep.last.at(e.first);
  if(prev.hasPriorSpeed)rep.restarts.observe(s.row,prev.priorSpeed,s.priorSpeed,e.first,p);
 }
 rep.now.swap(rep.last);
 rep.data.inventory(observed);
 rep.data.record(t,p,vulnerable && f.observedHit(p)>=0,motion,rep.recent,rep.commands);
 // 与 Driver 一样只保留按键复核所需的最近帧。
 while(rep.recent.size()>17+Difficulty::maxShift)rep.recent.pop_front();
}
API void finishStage(const char*prefix){
 rep.data.finish(prefix,rep.recent,rep.commands);
}
