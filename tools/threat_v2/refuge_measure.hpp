// 只在诊断库编译。路线已经提交后才测量，任何结果都不反馈给规划器。
// 前 14 列与 score_refuge_difficulty.FIELDS 一致，另存活跃弹数及可见预警记录数。
struct Difficulty {
    using Result = std::array<float,17>;
    std::vector<Result> rows;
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
        for (int a=1;a<=limit;++a) for (int dy=-a;dy<=a;++dy) for (int dx=-a;dx<=a;++dx)
            if ((std::abs(dx)==a || std::abs(dy)==a) && f.shapeHit(s,{p.x+dx,p.y+dy},before)) return a;
        return 500;
    }
    static double room(const Frame &f, Point p, Point before) {
        double best=500;
        for (int y=f.celly(p.y-2);y<=f.celly(p.y+2);++y)
            for (int x=f.cellx(p.x-2);x<=f.cellx(p.x+2);++x)
                for (int i:f.cells[y*Frame::NX+x])
                    best=std::min(best,gap(f,f.shapes[i],p,2,&before));
        return best;
    }
    template<class Frames,class Commands>
    void motor(int t,const Frames &frames,const Commands &c) {
        if (t<1) return;
        int last=int(c.size())-1;
        auto key=[&](int i){int k=c[i].input;return k>0 && (k&240)?k&244:0;};
        int a=key(t-1), b=key(t);
        if (a==b) return;
        auto &out=rows[t];
        out[0]=1;
        int post=1;
        while (post<=3 && t+post<=last && key(t+post)==b) ++post;
        out[1]=b && post<=3;
        out[2]=a && !(a&4) && (!b || (b&4));
        int begin=std::max(0,t-2);
        std::array<Point,7> pos;
        pos.fill(c[begin].p);
        bool failed[6]={};
        for (int i=begin;i<std::min(last,t+17);++i) {
            const Frame &f=frames.at(i+1-frames.front().first).second;
            PlayerMotion ctrl=playerMotion;ctrl.rate=c[i].rate;
            int k=key(i);
            int test[]={i==t-1?b:k,i==t?a:k,i<t && k==a?b:k,i>=t && i<t+std::min(2,post)?a:k,
                        i>=t?a:k,i>=t?0:k,k};
            double base=500;
            for (int j=6;j>=0;--j) {
                if (j!=6 && (failed[j] || (j<4 && i>=t+12))) continue;
                int u=test[j];
                Point old=pos[j];
                pos[j]=ctrl.step(old,!!(u&128)-!!(u&64),!!(u&16)-!!(u&32),u&4);
                double q=room(f,pos[j],old);
                if (j==6) base=q;
                else if ((j<4 || i>=t) && q<=2 && q<base-.001) failed[j]=true;
            }
        }
        out[3]=.5f*(failed[4]+failed[5]);
        out[4]=.5f*(failed[0]+failed[1]);
        out[5]=.5f*(failed[2]+failed[3]);
    }
    // 在实际落点附近比较旧观测的运动外推与当前危险格。远来弹按实体和分部关联。
    void sight(int t, Point p, Result &out) {
        struct Cell {
            Point p;
            double w,x=0,y=0,still=0;
            int n=0;
            bool hit=false, forecast[2]={}, near[2]={},far[2]={};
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
            int dt=t-past.t;
            for(const auto &m:past.visible) {
                auto r=m.row.v;
                if (m.expired(dt)) continue;
                // 只知道创建范围的软提示不能作为准确预测抵消漏判。
                if (r[12]==3 && ((r[17]!=1 && r[17]!=3) || r[16]>dt)) continue;
                if (r[12]==0 && r[3]<=2 &&
                    std::hypot(std::max(0.,std::abs(r[4]-past.p.x)-r[6]),
                               std::max(0.,std::abs(r[5]-past.p.y)-r[7]))>40) outside[id(m.row)]|=1<<j;
                Row q=extrapolateObserved(m,dt);
                if (r[12]==3) {q.v[11]=1;q.v[12]=1;}
                if (r[3]<=2 && (std::abs(q.v[4]-p.x)>28+std::abs(r[6])+std::abs(r[7]) ||
                                std::abs(q.v[5]-p.y)>28+std::abs(r[6])+std::abs(r[7]))) continue;
                predicted.add(q,playerMotion.level);
            }
            for(const auto &s:predicted.shapes)for(auto &c:cells)
                if (!c.forecast[j] && gap(predicted,s,c.p,3)<=3) c.forecast[j]=true;
        }
        for(const auto &m:views.back().visible)now.add(m.row,playerMotion.level);
        for(const auto &s:now.shapes){
            if (p.x<s.x0-28 || p.x>s.x1+28 || p.y<s.y0-28 || p.y>s.y1+28) continue;
            auto r=s.row.v;
            if (r[12]==2) continue;
            double v=std::hypot(r[14],r[15]);
            int flags=outside[id(s.row)];
            for(auto &c:cells) if(gap(now,s,c.p,3)<=3) {
                c.hit=true;
                if(r[12]!=0 || s.type>2) continue;
                ++c.n;
                if(v<.001) ++c.still;
                else {c.x+=r[14]/v;c.y+=r[15]/v;}
                for(int j=0;j<2;++j) (flags&(1<<j)?c.far[j]:c.near[j])=true;
            }
        }
        double mass=0,x=0,y=0,z=0;
        for(auto &c:cells) {
            double w=c.w/sum;
            if(c.n) {mass+=w;x+=w*c.x/c.n;y+=w*c.y/c.n;z+=w*c.still/c.n;}
            for(int j=0;j<2;++j) {
                int i=7+3*j;
                if(c.hit && !c.forecast[j]) out[i]+=w;
                if(c.far[j]&&!c.near[j]) {
                    out[i+1]+=w;
                    if(!c.forecast[j])out[i+2]+=w;
                }
            }
        }
        if(mass)out[6]=std::sqrt(std::clamp(1-std::sqrt(x*x+y*y+z*z)/mass,0.,1-std::cos(pi/6)));
    }
    void inventory(const std::vector<Row> &observed) {
        rows.emplace_back();
        auto &out=rows.back();
        for(const auto &entry:observed) {
            auto r=entry.v;
            if(r[12]==3) {
                ++out[15];
                double kind=r[17]-(beamTiming(r)?8:0);
                if(kind==1 || kind==3 || kind==4)++out[16];
            }
            if(r[12]==0 && r[11]==1 && std::abs(r[4])<=192 && std::abs(r[5])<=224) ++out[14];
        }
    }
    template<class Motion,class Frames,class Commands>
    void record(int t,Point p,bool hit,const Motion &motion,const Frames &frames,const Commands &commands) {
        Result &out=rows.back();
        out[13]=hit;
        if(t%3==0) views.push_back({t,p,{}});
        for(const auto &e:motion) {
            auto r=e.second.row.v;
            if(t%3 || r[12]==2 || r[12]>4 || (r[11]!=1 && r[12]!=3 && r[3]!=10 && r[3]!=15)) continue;
            Moving m=e.second;
            if(r[12]==0 && r[3]<=2) {
                if(r[16]==1) {m.vx=r[14];m.vy=r[15];}
                else {m.row.v[14]=m.vx;m.row.v[15]=m.vy;}
            }
            views.back().visible.push_back(m);
        }
        if(t%3==0) {
            while(views.size()>9)views.pop_front();
            sight(t,p,out);
        } else std::copy_n(rows[t-1].begin()+6,7,out.begin()+6);
        motor(t-17,frames,commands);
    }
    template<class Frames,class Commands>
    void finish(const char *prefix,const Frames &frames,const Commands &commands) {
        for(int t=std::max(1,int(rows.size())-17);t<int(rows.size());++t)motor(t,frames,commands);
        std::ofstream fp(std::string(prefix)+".difficulty.f32",std::ios::binary);
        fp.write(reinterpret_cast<const char*>(rows.data()),rows.size()*sizeof(Result));
    }
};
