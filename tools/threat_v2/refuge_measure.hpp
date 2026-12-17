#include "refuge_reading.hpp"
// 只在诊断库编译。路线已经提交后才测量，任何结果都不反馈给规划器。
// 前 14 列与 score_refuge_difficulty.FIELDS 一致，另存活跃弹数及可见预警记录数。
struct Difficulty {
    using Result = std::array<float,17>;
    std::vector<Result> rows;
    // 按偏差帧数依次保存提前、延后，最后三列为沿用旧键、停下、仅漏掉本次切键。
    // 每列保留试验中进入一帧余量的最大比例，原有命中次数另存。
    static constexpr int maxShift=5, timingCount=2*maxShift;
    using MotorRisk = std::array<float,timingCount+3>;
    std::vector<MotorRisk> motorRisk;
    // 单独存放便于与原来的 17 列逐帧核对。第 0 列在当前帧测，其余列在
    // 回看窗口末帧结算，不把尚未发生的判定放进任何一次在线决策。
    using Vision = std::array<float,8>;
    std::vector<Vision> vision;
    std::vector<FieldReading::Sample> readings;
    // 前两列为同一起点的静止紧迫度和允许同向续行时的紧迫度。
    // 上、下、左、右各自保存边沿符号、左右容限上限、十次时机扰动、整次省略风险。
    static constexpr int edgeSize=4+timingCount, keyOffset=2;
    static constexpr int pairOffset=keyOffset+4*edgeSize;
    static constexpr int rateOffset=pairOffset+4*timingCount;
    using KeySample = std::array<float,rateOffset+1>;
    std::vector<KeySample> keySamples;
    struct Exits {
        int t;
        Point origin;
        std::array<Point,32> stops{};
        uint32_t start=0, live=0, halfway=0;
        bool canWait=false;
        int deadline=0;
        uint32_t sameHeading=0;
        int heading=0, redirect=0;
        Point forward{};
        PlayerMotion motion{};
    };
    std::deque<Exits> exits;
    struct Past {
        int t;
        Point p;
        std::vector<Moving> visible;
    };
    std::deque<Past> views;
    static double gap(const Frame &f, const Shape &s, Point p, double limit, const Point *before=nullptr) {
        if (p.x<s.x0-limit || p.x>s.x1+limit || p.y<s.y0-limit || p.y>s.y1+limit) return 500;
        auto r=s.row.v;
        double x=p.x-r[4], y=p.y-r[5];
        if (s.type==2 && r[6]>=0 && r[7]>=0)
            return std::max(std::abs(x*s.co+y*s.si)-r[6],std::abs(y*s.co-x*s.si)-r[7]);
        if (s.type==3 && r[6]==0 && r[14]==0) {
            double u=x*s.co+y*s.si;
            return std::max({-u,u-r[7],std::abs(y*s.co-x*s.si)-r[15]/2});
        }
        if (s.type==0 || s.type==5) return std::hypot(x,y)-r[6];
        // 不规则形状沿用引擎判定与遮罩，按一像素外扩试探余量。
        if (f.shapeHit(s,p,before)) return 0;
        // 最后一圈保留小数距离，例如妖妖梦低速 1.6、风神录高速 4.5。
        for (int a=1; a-1<limit; ++a) {
            double radius=std::min(double(a),limit);
            for (int dy=-a;dy<=a;++dy) for (int dx=-a;dx<=a;++dx)
                if ((std::abs(dx)==a || std::abs(dy)==a) &&
                    f.shapeHit(s,{p.x+radius*dx/a,p.y+radius*dy/a},before)) return radius;
        }
        return 500;
    }
    static double room(const Frame &f, Point p, Point before, double limit) {
        double best=500;
        for (int y=f.celly(p.y-limit);y<=f.celly(p.y+limit);++y)
            for (int x=f.cellx(p.x-limit);x<=f.cellx(p.x+limit);++x)
                for (int i:f.cells[y*Frame::NX+x])
                    best=std::min(best,gap(f,f.shapes[i],p,limit,&before));
        return best;
    }
    // 从同一位置试八个方向，按住低速 3/6/9/12 帧后松开。基准为冻结的
    // 当前弹场，原先就走不通的方向、撞到边界的重复落点都不算新封口。
    static double frameMargin(int input,double rate) {
        return (input&4 ? playerMotion.slow : playerMotion.fast)*rate;
    }
    static bool openExit(const Frame &f,Point p,double pad) {
        for(int y=f.celly(p.y-pad);y<=f.celly(p.y+pad);++y)
            for(int x=f.cellx(p.x-pad);x<=f.cellx(p.x+pad);++x)
                for(int i:f.cells[y*Frame::NX+x])
                    if(gap(f,f.shapes[i],p,pad)<=pad)return false;
        return true;
    }
    static Exits startExits(int t,Point p,const Frame &f,double pad,int heading=0) {
        Exits e{t,p};
        e.canWait=openExit(f,p,pad);
        e.heading=heading;e.forward=p;e.motion=playerMotion;
        int dir=0;
        for(int dx=-1;dx<=1;++dx)for(int dy=-1;dy<=1;++dy)if(dx||dy){
            Point q=p;
            if (dx==!!(heading&128)-!!(heading&64) && dy==!!(heading&16)-!!(heading&32))
                e.sameHeading=uint32_t(15)<<(4*dir);
            for(int k=0;k<4;++k) {
                const auto before=q;
                for(int i=0;i<3;++i)q=playerMotion.step(q,dx,dy);
                // 发生贴边裁剪后斜移会与贴边直行重复。
                if((dx && (q.x==before.x || std::abs(q.x)>=184)) ||
                   (dy && (q.y==before.y || q.y<=-208 || q.y>=playerMotion.top)))break;
                if(!openExit(f,q,pad))break;
                const int n=4*dir+k;
                e.stops[n]=q;
                e.start|=uint32_t(1)<<n;
            }
            ++dir;
        }
        e.live=e.start;
        return e;
    }
    static int countExits(uint32_t mask) {
        int count=0;
        for(;mask;mask&=mask-1)++count;
        return count;
    }
    // 只取实际经过的弹场。每隔 3 帧核对途中和停住后的落点，一条路线
    // 第一次被封就移除。12 帧以后只考察先前仍能走通的路线。
    static Point moveKey(const PlayerMotion &m,Point p,int k) {
        return m.step(p,!!(k&128)-!!(k&64),!!(k&16)-!!(k&32),k&4);
    }
    static float urgency(int dt) {return dt ? (27-dt)/24.f : 0.f;}
    void observeExits(int t,Point p,const Frame &f,Vision &v,double pad,int input=0,KeySample *sample=nullptr) {
        for(auto &e:exits) {
            const int dt=t-e.t, step=std::min(3,dt/3-1);
            if(e.canWait&&!e.deadline&&!openExit(f,e.origin,pad))e.deadline=dt;
            for(int d=0;d<32 && e.live;d+=4) {
                const auto ray=uint32_t(15)<<d;
                if(!(e.live&ray))continue;
                for(int k=0;k<=step;++k) {
                    const auto bits=k==step ? (ray & (~uint32_t(0)<<(d+k))) : uint32_t(1)<<(d+k);
                    if((bits&e.live)&&!openExit(f,e.stops[d+k],pad))e.live&=~bits;
                }
            }
            // 除原地等待外，复核保持采样时按键及同向低速点移后停下。
            // 不跟随录像后来的转向。触边截停和首次失去余量后不再恢复该路线。
            if (e.canWait && e.heading) {
                for (int k=0;k<3 && e.heading;++k) {
                    const Point before=e.forward;
                    e.forward=moveKey(e.motion,before,e.heading);
                    if ((e.forward.x==before.x && (e.heading&192)) ||
                        (e.forward.y==before.y && (e.heading&48))) e.heading=0;
                }
                if (!openExit(f,e.forward,pad)) e.heading=0;
            }
            if(e.deadline && !e.redirect && !e.heading && !(e.sameHeading&e.live)) e.redirect=dt;
            if(dt==12) {
                e.halfway=e.live;
                if(e.start)v[1]=float(countExits(e.start^e.live))/countExits(e.start);
                if(e.deadline)v[3]=(15-e.deadline)/12.f;
                v[5]=countExits(e.start)/32.f;
            } else if(dt==24) {
                if(e.halfway)v[2]=float(countExits(e.halfway^e.live))/countExits(e.halfway);
                if(e.deadline>12)v[4]=(27-e.deadline)/12.f;
                if(sample) {
                    (*sample)[0]=urgency(e.deadline);
                    (*sample)[1]=urgency(e.redirect);
                }
            }
        }
        if(!exits.empty()&&t-exits.front().t==24)exits.pop_front();
        exits.push_back(startExits(t,p,f,pad,input>0 && (input&240)?input:0));
    }
    // 只复核已经发生的弹场。偏移在原位置仍有足够余量时也可能改变稍后的落点。
    static constexpr int followFrames=48;
    struct Encounter {
        double reference=1,trial=1,peak=0;
        int clear=0;
        // 一次擦过中最近的时刻可以前后错开。比较两条路线各自最窄的余量，
        // 不把原路线已有的贴弹程度记到偏移上。新碰撞始终算满风险。
        float observe(double base,double changed,double pad) {
            if(changed<=0 && base>0)return 1;
            if(pad>0 && (base<pad || changed<pad)) {
                reference=std::min(reference,std::max(0.,base/pad));
                trial=std::min(trial,std::max(0.,changed/pad));
                clear=0;
            } else if(++clear==maxShift) {
                peak=std::max(peak,reference-trial);
                reference=trial=1;
            }
            return float(std::max(peak,reference-trial));
        }
    };
    struct Perturbation {
        int start,dir,column,release;
        Point p;
        Encounter encounter{};
        int adjusted=-1;
        template<class Commands>
        bool step(int i,const Frame &f,const Commands &c,float &risk,bool toggle=false) {
            const int k=std::max(0,c[i].input),bit=16<<dir;
            const bool omit=column==edgeSize-1;
            if(i>=start && release<0 && !(k&bit))release=i;
            // 下一次同轴调整可以修正落点。再保留 12 帧以覆盖连续点按和直接折返。
            if(adjusted<0 && release>=0 && i>=release && (k & (bit|(16<<(dir^1)))))adjusted=i;
            if(adjusted>=0 && i>=adjusted+12)return false;
            PlayerMotion m=playerMotion;m.rate=c[i].rate;
            Point before=p;
            // 直接折返时，延长旧方向或提前新方向都要挪动换向点。
            // 保留另一轴和速度档，避免相反方向同时按下而错误地抵消位移。
            const int opposite=16<<(dir^1);
            const int input=omit && release<0 ? k&~bit : toggle ? (k^bit)&~opposite : k;
            p=moveKey(m,before,input);
            double pad=frameMargin(k,m.rate);
            double base=room(f,c[i+1].p,c[i].p,pad);
            double changed=room(f,p,before,pad);
            risk=encounter.observe(base,changed,pad);
            const int anchor=column>=edgeSize-1?release:start;
            return risk<1 && (anchor<0 || i+1<anchor+followFrames);
        }
    };
    // 延续试验位置，既不增加求解器的弹场缓存，也不向规划器提供回看结果。
    std::vector<Perturbation> pending,paired;
    template<class Advance>
    static void advanceTrials(std::vector<Perturbation> &tests,Advance advance) {
        size_t keep=0;
        for(auto &test:tests)if(advance(test))tests[keep++]=test;
        tests.resize(keep);
    }
    template<class Commands>
    void sampleOmissions(int t,const Frame &f,const Commands &c) {
        if (!t) return;
        const int i=t-1,k=std::max(0,c[i].input),old=i?std::max(0,c[i-1].input):0;
        for(int dir=0;dir<4;++dir)
            if((k&~old)&(16<<dir))pending.push_back({i,dir,edgeSize-1,-1,c[i].p});
        advanceTrials(pending,[&](Perturbation &test){
            auto &risk=keySamples[test.start][keyOffset+test.dir*edgeSize+test.column];
            return test.step(i,f,c,risk);
        });
    }
    // 沿按下、抬起时刻的对角线测时长容限。把回看延迟五帧，提前松键时
    // 已有原按键的边沿可用。只需要保留扰动后的位置，长按不受弹场缓存限制。
    template<class Frames,class Commands>
    void sampleLengths(int i,const Frames &frames,const Commands &c) {
        if(i<0)return;
        int last=int(c.size())-1;
        auto key=[&](int t){return t<0?0:std::max(0,c[t].input);};
        for(int t=i?i+maxShift:0;t<=i+maxShift && t<last;++t){
            int down=key(t)&~key(t-1);
            for(int dir=0;dir<4;++dir)if(down&(16<<dir)){
                for(int j=0;j<timingCount;++j){
                    int begin=t-(j%2?0:j/2+1);
                    if(begin>=0)paired.push_back({t,dir,edgeSize+j,-1,c[begin].p});
                }
            }
        }
        const Frame &f=frames.at(i+1-frames.front().first).second;
        advanceTrials(paired,[&](Perturbation &test){
            int j=test.column-edgeSize,k=j/2+1,bit=16<<test.dir;
            bool longer=j%2==0;
            if(i<test.start-(longer?k:0))return true;
            if(test.release<0)for(int t=std::max(test.start,i);t<=i+maxShift && t<last;++t)
                if(!(key(t)&bit)){test.release=t;break;}
            bool flip=longer ?
                i<test.start || (test.release>=0 && i>=test.release && i<test.release+k) :
                (test.release<0 || i<test.release) &&
                (i<test.start+k || (test.release>=0 && i>=test.release-k));
            auto &risk=keySamples[test.start][pairOffset+test.dir*timingCount+j];
            return test.step(i,f,c,risk,flip);
        });
    }
    template<class Frames,class Commands>
    void sampleEdges(int t,const Frames &frames,const Commands &c) {
        const int last=int(c.size())-1;
        if(t<0 || t>=last)return;
        auto key=[&](int i){return std::max(0,c[i].input);};
        const int changed=(t?key(t-1):0)^key(t);
        for(int dir=0;dir<4;++dir) {
            const int bit=16<<dir,opposite=16<<(dir^1);
            if(!(changed&bit))continue;
            const bool down=key(t)&bit;
            auto *out=keySamples[t].data()+keyOffset+dir*edgeSize;
            out[0]=down?1.f:-1.f;
            // 无停顿折返可以挪进相邻反向按压，不能再跨过它的另一端。
            // 有停顿时仍只在这段停顿里延长。
            int pre=0,post=0;
            const int axis=bit|opposite;
            const int left=t?key(t-1)&axis:0,right=key(t)&axis;
            while(pre<maxShift && t>pre && (key(t-pre-1)&axis)==left)++pre;
            while(post<maxShift && t+post<last && (key(t+post)&axis)==right)++post;
            out[1]=float(pre);out[2]=float(post);
            for(int j=0;j<timingCount;++j) {
                const int shift=j/2+1;
                if(shift>(j%2?post:pre))continue;
                const int begin=j%2?t:t-shift,end=j%2?t+shift:t;
                Perturbation test{t,dir,3+j,down?-1:t,c[begin].p};
                bool active=true;
                for(int i=begin;i<last && active;++i) {
                    const Frame &f=frames.at(i+1-frames.front().first).second;
                    active=test.step(i,f,c,out[3+j],i<end);
                }
                if(active)pending.push_back(test);
            }
        }
    }
    template<class Frames,class Commands>
    void motor(int t,const Frames &frames,const Commands &c) {
        motorRisk.resize(rows.size());
        if (t<1) return;
        int last=int(c.size())-1;
        auto key=[&](int i){int k=c[i].input;return k>0 && (k&240)?k&244:0;};
        int a=key(t-1), b=key(t);
        if (a==b) return;
        auto &out=rows[t];
        auto &risk=motorRisk[t];
        out[0]=1;
        // 偏移只覆盖紧邻这次切换的两段输入，避免改写相邻的其他操作。
        int pre=1,post=1;
        while (pre<maxShift && t-pre>0 && key(t-pre-1)==a) ++pre;
        while (post<17 && t+post<=last && key(t+post)==b) ++post;
        out[1]=b && post<=3;
        out[2]=a && !(a&4) && (!b || (b&4));
        const int begin=t-pre;
        constexpr int baseline=timingCount+3;
        std::array<Point,baseline+1> pos;
        pos.fill(c[begin].p);
        bool failed[baseline]={};
        for (int i=begin;i<std::min(last,t+17);++i) {
            const Frame &f=frames.at(i+1-frames.front().first).second;
            PlayerMotion ctrl=playerMotion;ctrl.rate=c[i].rate;
            // 用原输入这一帧的速度档和倍率。停步、斜移和贴边不改变档位，
            // 所有扰动与基准共用这一帧的判定余量。
            const double margin=frameMargin(c[i].input,c[i].rate);
            int k=key(i);
            std::array<int,baseline+1> test;
            test.fill(k);
            for (int d=1;d<=maxShift;++d) {
                if (i<t && i>=t-d) test[2*d-2]=b;
                if (i>=t && i<t+std::min(d,post)) test[2*d-1]=a;
            }
            if (i>=t) {
                test[timingCount]=a;
                test[timingCount+1]=0;
                // 只漏掉当前操作。下次切键起恢复原输入，保留已经产生的位置差。
                if (i<t+post) test[timingCount+2]=a;
            }
            double base=500;
            for (int j=baseline;j>=0;--j) {
                if (j!=baseline && (risk[j]>=1 || (j<timingCount && i>=t+12))) continue;
                int u=test[j];
                Point old=pos[j];
                pos[j]=ctrl.step(old,!!(u&128)-!!(u&64),!!(u&16)-!!(u&32),u&4);
                double q=room(f,pos[j],old,margin);
                if (j==baseline) base=q;
                else if ((j<timingCount || i>=t) && q<=margin && q<base-.001) {
                    failed[j]=true;
                    // 第一次触及边缘时不能退出，后续帧可能更接近判定框。
                    const double depth=q<=0 ? 1. : 1.-q/margin;
                    risk[j]=std::max(risk[j],float(depth));
                }
            }
        }
        out[3]=.5f*(failed[timingCount]+failed[timingCount+1]);
        out[4]=.5f*(failed[0]+failed[1]);
        out[5]=.5f*(failed[2]+failed[3]);
    }
    // 在实际落点附近比较旧观测的运动外推与当前危险格。远来弹按实体和分部关联。
    void sight(int t, Point p, Result &out,Vision &difficulty,double pad,FieldReading::Sample *reading=nullptr) {
        // 实测和两档回看都按同一个目标帧的速度档扩张，避免换档本身造成漏判。
        const double reach=24+pad;
        struct Cell {
            Point p;
            double w,x=0,y=0,still=0;
            double ax=0,ay=0;
            int approaching=0;
            int n=0;
            bool hit=false, forecast[2]={}, linear[2]={}, near[2]={},far[2]={};
        };
        std::vector<Cell> cells;
        double sum=0;
        for(int y=-24;y<=24;y+=6)for(int x=-24;x<=24;x+=6){
            Point q={p.x+x,p.y+y};
            if(!inside(q)) continue;
            double w=256./(256+x*x+y*y);
            cells.push_back({q,w});sum+=w;
        }
        if (!sum) return;
        auto id=[](const Row &r){return int64_t(r.v[1])*65536+int64_t(r.v[2]);};
        std::unordered_map<int64_t,int> outside;
        Frame now, prior, older;
        auto earliest=reading?std::make_unique<Frame>():nullptr;
        auto maps=std::make_unique<Frame[]>(3);
        const Frame *forecasts[3]={};
        // 三档外推共用同一组投影。12/24 帧仍写入原来的诊断列。
        for(int slot=reading?0:1;slot<3;++slot){
            const int age=6<<slot, j=slot-1;
            const auto &past=views[std::max(0,int(views.size())-1-age/3)];
            Frame &predicted=maps[slot];
            if(t-past.t==age)forecasts[slot]=&predicted;
            // 求解器已经拟合出的转弯或变速仍然要求玩家去读。另算保持当前
            // 速度的覆盖，只计实际落在危险格且需要修正直线判断的部分。
            std::unique_ptr<Frame> straight;
#ifdef REFUGE_ROOM
            if(j>=0 && std::any_of(past.visible.begin(),past.visible.end(),[](const Moving &m){
                return m.row.v[12]==0 && m.row.v[3]<=2 && m.arc.speed;
            }))straight=std::make_unique<Frame>();
#endif
            int dt=t-past.t;
            auto nearby=[&](const Row &sample) {
                const auto *v=sample.v;
                const double bound=FieldReading::extent+pad+std::abs(v[6])+std::abs(v[7]);
                return v[3]>2 || (std::abs(v[4]-p.x)<=bound && std::abs(v[5]-p.y)<=bound);
            };
            for(const auto &m:past.visible) {
                auto r=m.row.v;
                // 追踪链端时还要容纳从观察圈外进入的前序成员。
                if(reading && (r[3]>2 ||
                   (std::abs(r[4]-p.x)<=160 && std::abs(r[5]-p.y)<=160)))
                    (slot==0?prior:slot==1?older:*earliest).add(m.row,playerMotion.level);
                if (m.expired(dt) || m.paused(dt)) continue;
                // 只知道创建范围的软提示不能作为准确预测抵消漏判。
                if (r[12]==3 && ((r[17]!=1 && r[17]!=3 && !(r[3]==11 && r[17]==5)) || r[16]>dt)) continue;
                if (j>=0 && r[12]==0 && r[3]<=2 &&
                    std::hypot(std::max(0.,std::abs(r[4]-past.p.x)-r[6]),
                               std::max(0.,std::abs(r[5]-past.p.y)-r[7]))>40) outside[id(m.row)]|=1<<j;
                Row q=extrapolateObserved(m,dt);
                if (r[12]==3) {q.v[11]=1;q.v[12]=1;}
                if(straight) {
                    Row flat=q;
                    if(r[12]==0 && r[3]<=2) {
                        auto d=m.linearDelta(dt);
                        flat.v[4]=r[4]+d.x;
                        flat.v[5]=r[5]+d.y;
                    }
                    if(nearby(flat))straight->add(flat,playerMotion.level);
                }
                if(nearby(q))predicted.add(q,playerMotion.level);
            }
            if(j<0)continue;
            for(const auto &s:predicted.shapes)for(auto &c:cells)
                if (!c.forecast[j] && gap(predicted,s,c.p,pad)<=pad) c.forecast[j]=true;
            if(straight) {
                for(const auto &s:straight->shapes)for(auto &c:cells)
                    if(!c.linear[j] && gap(*straight,s,c.p,pad)<=pad)c.linear[j]=true;
            } else for(auto &c:cells)c.linear[j]=c.forecast[j];
        }
        for(const auto &m:views.back().visible)now.add(m.row,playerMotion.level);
        if(reading)*reading=FieldReading(p).measure(now,prior,older,forecasts,pad,gap,earliest.get());
        for(const auto &s:now.shapes){
            if (p.x<s.x0-reach || p.x>s.x1+reach || p.y<s.y0-reach || p.y>s.y1+reach) continue;
            auto r=s.row.v;
            if (r[12]==2) continue;
            double v=std::hypot(r[14],r[15]);
            int flags=outside[id(s.row)];
            for(auto &c:cells) if(gap(now,s,c.p,pad)<=pad) {
                c.hit=true;
                if(r[12]!=0 || s.type>2) continue;
                ++c.n;
                if(v<.001) ++c.still;
                else {c.x+=r[14]/v;c.y+=r[15]/v;}
                if(v>=.001 && (r[4]-p.x)*r[14]+(r[5]-p.y)*r[15]<0) {
                    ++c.approaching;c.ax+=r[14]/v;c.ay+=r[15]/v;
                }
                for(int j=0;j<2;++j) (flags&(1<<j)?c.far[j]:c.near[j])=true;
            }
        }
        double mass=0,x=0,y=0,z=0;
        double approach=0,ax=0,ay=0;
        for(auto &c:cells) {
            double w=c.w/sum;
            if(c.approaching) {
                approach+=w;ax+=w*c.ax/c.approaching;ay+=w*c.ay/c.approaching;
            }
            if(c.n) {mass+=w;x+=w*c.x/c.n;y+=w*c.y/c.n;z+=w*c.still/c.n;}
            for(int j=0;j<2;++j) {
                int i=7+3*j;
                if(c.hit && !c.forecast[j]) out[i]+=w;
                if(c.hit && c.forecast[j] && !c.linear[j])difficulty[6+j]+=w;
                if(c.far[j]&&!c.near[j]) {
                    out[i+1]+=w;
                    if(!c.forecast[j])out[i+2]+=w;
                }
            }
        }
        if(mass)out[6]=std::sqrt(std::clamp(1-std::sqrt(x*x+y*y+z*z)/mass,0.,1-std::cos(pi/6)));
        if(approach)difficulty[0]=std::sqrt(std::clamp(1-std::hypot(ax,ay)/approach,0.,1-std::cos(pi/6)));
    }
    void inventory(const std::vector<Row> &observed) {
        rows.emplace_back();
        auto &out=rows.back();
        for(const auto &entry:observed) {
            auto r=entry.v;
            if(r[12]==3) {
                ++out[15];
                double kind=r[17]-(beamTiming(r)?8:0);
                if(kind==1 || kind==3 || kind==4 || kind==5)++out[16];
            }
            if(r[12]==0 && r[11]==1 && std::abs(r[4])<=192 && std::abs(r[5])<=224) ++out[14];
        }
    }
    template<class Motion,class Frames,class Commands>
    void record(int t,Point p,bool hit,const Motion &motion,const Frames &frames,const Commands &commands) {
        Result &out=rows.back();
        vision.emplace_back();
        readings.emplace_back();
        keySamples.emplace_back();
        // 松键等待时同样保留宿主倍率，供提前和延后扰动按输入帧折算容限。
        keySamples.back()[rateOffset]=float(commands[t].rate);
        sampleOmissions(t,frames.back().second,commands);
        sampleLengths(t-1-maxShift,frames,commands);
        out[13]=hit;
        if(t%3==0) views.push_back({t,p,{}});
        for(const auto &e:motion) {
            auto r=e.second.row.v;
            if(t%3 || r[12]==2 || r[12]>4 || (r[11]!=1 && !e.second.resumeAt && r[12]!=3 && r[3]!=10 && r[3]!=15)) continue;
            Moving m=e.second;
            if(r[12]==0 && r[3]<=2) {
                if(r[16]==1) {m.vx=r[14];m.vy=r[15];}
                else {m.row.v[14]=m.vx;m.row.v[15]=m.vy;}
            }
            views.back().visible.push_back(m);
        }
        if(t%3==0) {
            while(views.size()>9)views.pop_front();
            // 视野、等待与出口共用 1.5 帧步长，切键扰动仍用一帧。
            const double pad=1.5*frameMargin(commands[t].input,commands[t].rate);
            sight(t,p,out,vision.back(),pad,&readings.back());
            // 点移的松键间隙仍可继续同向低速移动。只回看一个短窗，不读取下一次输入。
            int heading=std::max(0,commands[t].input);
            if(!(heading&240)) {
                for(int i=t-1;i>=std::max(0,t-12);--i) {
                    const int k=std::max(0,commands[i].input);
                    if((k&240) && length(commands[i].p,commands[i+1].p)>.001) {
                        heading=(k&240)|4;
                        break;
                    }
                }
            }
            observeExits(t,p,frames.back().second,vision.back(),pad,heading,&keySamples.back());
        } else {
            std::copy_n(rows[t-1].begin()+6,7,out.begin()+6);
            vision.back()=vision[t-1];
            readings.back()=readings[t-1];
            for(int j=0;j<keyOffset;++j)keySamples.back()[j]=keySamples[t-1][j];
        }
        sampleEdges(t-17,frames,commands);
        motor(t-17,frames,commands);
    }
    template<class Frames,class Commands>
    void finish(const char *prefix,const Frames &frames,const Commands &commands) {
        int last=int(rows.size())-1;
        for(int i=std::max(0,last-maxShift);i<last;++i)sampleLengths(i,frames,commands);
        for(int t=std::max(0,int(rows.size())-17);t<int(rows.size());++t)sampleEdges(t,frames,commands);
        // 越过相邻同轴按键、首尾或负时长的组合没有对应的合法输入。
        for(int dir=0;dir<4;++dir){
            int start=-1;
            for(int t=0;t<=last;++t){
                int edge=keyOffset+dir*edgeSize;
                if(keySamples[t][edge]>0)start=t;
                if(start<0 || (keySamples[t][edge]>=0 && t!=last))continue;
                int extend=t==last?0:int(std::min(keySamples[start][edge+1],keySamples[t][edge+2]));
                int shorten=t==last?0:(t-start)/2;
                for(int j=0;j<timingCount;++j)if(j/2+1>(j%2?shorten:extend))
                    keySamples[start][pairOffset+dir*timingCount+j]=0;
                start=-1;
            }
        }
        for(int t=std::max(1,int(rows.size())-17);t<int(rows.size());++t)motor(t,frames,commands);
        std::ofstream fp(std::string(prefix)+".difficulty.f32",std::ios::binary);
        fp.write(reinterpret_cast<const char*>(rows.data()),rows.size()*sizeof(Result));
        std::ofstream vf(std::string(prefix)+".vision.f32",std::ios::binary);
        vf.write(reinterpret_cast<const char*>(vision.data()),vision.size()*sizeof(Vision));
        std::ofstream rf(std::string(prefix)+".reading.f32",std::ios::binary);
        rf.write(reinterpret_cast<const char*>(readings.data()),readings.size()*sizeof(FieldReading::Sample));
        std::ofstream mf(std::string(prefix)+".motor.f32",std::ios::binary);
        mf.write(reinterpret_cast<const char*>(motorRisk.data()),motorRisk.size()*sizeof(MotorRisk));
        std::ofstream kf(std::string(prefix)+".actions.f32",std::ios::binary);
        kf.write(reinterpret_cast<const char*>(keySamples.data()),keySamples.size()*sizeof(KeySample));
    }
};
