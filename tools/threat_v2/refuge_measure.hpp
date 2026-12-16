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
    struct Exits {
        int t;
        Point origin;
        std::array<Point,32> stops{};
        uint32_t start=0, live=0, halfway=0;
        bool canWait=false;
        int deadline=0;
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
    static Exits startExits(int t,Point p,const Frame &f,double pad) {
        Exits e{t,p};
        e.canWait=openExit(f,p,pad);
        int dir=0;
        for(int dx=-1;dx<=1;++dx)for(int dy=-1;dy<=1;++dy)if(dx||dy){
            Point q=p;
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
    void observeExits(int t,Point p,const Frame &f,Vision &v,double pad) {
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
            if(dt==12) {
                e.halfway=e.live;
                if(e.start)v[1]=float(countExits(e.start^e.live))/countExits(e.start);
                if(e.deadline)v[3]=(15-e.deadline)/12.f;
                v[5]=countExits(e.start)/32.f;
            } else if(dt==24) {
                if(e.halfway)v[2]=float(countExits(e.halfway^e.live))/countExits(e.halfway);
                if(e.deadline>12)v[4]=(27-e.deadline)/12.f;
            }
        }
        if(!exits.empty()&&t-exits.front().t==24)exits.pop_front();
        exits.push_back(startExits(t,p,f,pad));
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
    void sight(int t, Point p, Result &out,Vision &difficulty,double pad) {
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
        Frame now;
        for(int j=0;j<2;++j){
            const auto &past=views[std::max(0,int(views.size())-1-(j?8:4))];
            Frame predicted;
            // 求解器已经拟合出的转弯或变速仍然要求玩家去读。另算保持当前
            // 速度的覆盖，只计实际落在危险格且需要修正直线判断的部分。
            std::unique_ptr<Frame> straight;
#ifdef REFUGE_ROOM
            if(std::any_of(past.visible.begin(),past.visible.end(),[](const Moving &m){
                return m.row.v[12]==0 && m.row.v[3]<=2 && m.arc.speed;
            }))straight=std::make_unique<Frame>();
#endif
            int dt=t-past.t;
            for(const auto &m:past.visible) {
                auto r=m.row.v;
                if (m.expired(dt) || m.paused(dt)) continue;
                // 只知道创建范围的软提示不能作为准确预测抵消漏判。
                if (r[12]==3 && ((r[17]!=1 && r[17]!=3 && !(r[3]==11 && r[17]==5)) || r[16]>dt)) continue;
                if (r[12]==0 && r[3]<=2 &&
                    std::hypot(std::max(0.,std::abs(r[4]-past.p.x)-r[6]),
                               std::max(0.,std::abs(r[5]-past.p.y)-r[7]))>40) outside[id(m.row)]|=1<<j;
                Row q=extrapolateObserved(m,dt);
                if (r[12]==3) {q.v[11]=1;q.v[12]=1;}
                auto nearby=[&](const Row &sample) {
                    return r[3]>2 || (std::abs(sample.v[4]-p.x)<=reach+std::abs(r[6])+std::abs(r[7]) &&
                                      std::abs(sample.v[5]-p.y)<=reach+std::abs(r[6])+std::abs(r[7]));
                };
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
            for(const auto &s:predicted.shapes)for(auto &c:cells)
                if (!c.forecast[j] && gap(predicted,s,c.p,pad)<=pad) c.forecast[j]=true;
            if(straight) {
                for(const auto &s:straight->shapes)for(auto &c:cells)
                    if(!c.linear[j] && gap(*straight,s,c.p,pad)<=pad)c.linear[j]=true;
            } else for(auto &c:cells)c.linear[j]=c.forecast[j];
        }
        for(const auto &m:views.back().visible)now.add(m.row,playerMotion.level);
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
            sight(t,p,out,vision.back(),pad);
            observeExits(t,p,frames.back().second,vision.back(),pad);
        } else {
            std::copy_n(rows[t-1].begin()+6,7,out.begin()+6);
            vision.back()=vision[t-1];
        }
        motor(t-17,frames,commands);
    }
    template<class Frames,class Commands>
    void finish(const char *prefix,const Frames &frames,const Commands &commands) {
        for(int t=std::max(1,int(rows.size())-17);t<int(rows.size());++t)motor(t,frames,commands);
        std::ofstream fp(std::string(prefix)+".difficulty.f32",std::ios::binary);
        fp.write(reinterpret_cast<const char*>(rows.data()),rows.size()*sizeof(Result));
        std::ofstream vf(std::string(prefix)+".vision.f32",std::ios::binary);
        vf.write(reinterpret_cast<const char*>(vision.data()),vision.size()*sizeof(Vision));
        std::ofstream mf(std::string(prefix)+".motor.f32",std::ios::binary);
        mf.write(reinterpret_cast<const char*>(motorRisk.data()),motorRisk.size()*sizeof(MotorRisk));
    }
};
