// 离线视野复核。只接收当前及历史观测，不读卡号、按键、未来弹场或规划结果。
struct FieldReading {
    // 顺序与 score_refuge_difficulty.py 的 READING_FIELDS 对应。
    // 4..6 是各层自身的运动。16..18 是交集漏判、多报和多层覆盖的诊断值。
    // 19..23 是交集内部占比、单层外推偏差和三个提前量的交集偏差。
    using Sample=std::array<float,27>;
    static constexpr int pitch=4, radius=24, side=2*radius+1, extent=pitch*radius;
    static constexpr int cells=side*side;
    using Plane=std::array<unsigned char,cells>;
    // 单层独立描边，避免两条不同运动的链在相交处互相补线或凑齐多数。
    struct Layer {
        Plane blocked{}, bulk{}, rowsMask{};
        std::array<float,cells> known{};
        void contours(const Plane &valid) {
            int rows[side][side+1]{};
            for(int y=0;y<side;++y)for(int x=0;x<side;++x){
                int i=y*side+x;
                rows[y][x+1]=rows[y][x]+(valid[i]?(blocked[i]?1:-1):0);
            }
            for(int y=2;y<side-2;++y)for(int x=2;x<side-2;++x){
                int balance=0;
                for(int k=y-2;k<=y+2;++k)balance+=rows[k][x+3]-rows[k][x-2];
                bulk[y*side+x]=valid[y*side+x] && (balance>0 || rowsMask[y*side+x]);
            }
        }
    };
    struct Map {
        Plane blocked{},bulk{},open{};
        std::array<float,cells> known{};
        std::array<int,cells> depth{};
        // 每层保存补集的稀疏表示。层号来自预测起点，同一组可跨两幅图对照。
        std::map<int,std::vector<int>> walls;
        explicit Map(const Plane &valid):open(valid){}
        void intersect(int id,const Layer &layer){
            auto &wall=walls[id];
            for(int i=0;i<cells;++i){
                blocked[i]|=layer.blocked[i];
                if(!layer.bulk[i])continue;
                open[i]=0;
                bulk[i]=1;
                ++depth[i];
                float support=layer.known[i];
                if(i>=side)support=std::max(support,layer.known[i-side]);
                if(i+side<cells)support=std::max(support,layer.known[i+side]);
                if(i%side)support=std::max(support,layer.known[i-1]);
                if(i%side+1<side)support=std::max(support,layer.known[i+1]);
                known[i]=std::max(known[i],support);
                wall.push_back(i);
            }
        }
        bool interior(int i)const {
            // 版外没有弹墙。贴版时，空场的有效面积仍应为 100%。
            return open[i] && (i%side==0 || !bulk[i-1]) && (i%side+1==side || !bulk[i+1])
                && (i<side || !bulk[i-side]) && (i+side>=cells || !bulk[i+side]);
        }
    };
    Point center;
    Plane valid{};
    std::array<double,cells> weight{},field{};
    double total=0;
    Point point(int i)const {
        return {center.x+pitch*(i%side-radius),center.y+pitch*(i/side-radius)};
    }
    explicit FieldReading(Point p):center(p) {
        for(int i=0;i<cells;++i) {
            Point a=point(i);
            if(!inside(a))continue;
            valid[i]=1;
            int x=i%side-radius,y=i/side-radius;
            if(x*x+y*y<=400)field[i]=100./(100+x*x+y*y);
            if(x*x+y*y>64)continue;
            weight[i]=16./(16+x*x+y*y);
            total+=weight[i];
        }
    }
    using Complex=std::complex<double>;
    using Ownership=std::unordered_map<int64_t,double>;
    static int64_t identity(const Shape &s){return int64_t(s.id)*65536+s.part;}
    using Groups=std::unordered_map<int64_t,int>;
    // 分层只看外推起点。相同尺寸、速度相近的邻弹允许沿弧线连续改变方向。
    // 单弹和激光也各有独立的补集，不能仅因投影后相遇就连成一堵墙。
    static Groups groups(const Frame &source){
        std::vector<int> parent;
        auto root=[&](int i){
            while(parent[i]!=i){parent[i]=parent[parent[i]];i=parent[i];}
            return i;
        };
        struct Member {Complex p,v;double speed,size;int index;};
        std::vector<Member> dots;
        for(const auto &s:source.shapes){
            int i=int(parent.size());
            parent.push_back(i);
            if(s.type>2 || s.row.v[12])continue;
            const auto *r=s.row.v;
            Complex p(r[4],r[5]),v(r[14],r[15]);
            double speed=std::abs(v),size=std::max(std::abs(r[6]),std::abs(r[7]));
            for(const auto &b:dots){
                if(std::abs(size-b.size)>1 || std::abs(speed-b.speed)>.025 ||
                   std::norm(p-b.p)>60*60 || std::abs(v-b.v)>.12+.28*speed)continue;
                parent[root(b.index)]=i;
            }
            dots.push_back({p,v,speed,size,i});
        }
        Groups result;
        for(int i=0;i<int(parent.size());++i)result[identity(source.shapes[i])]=root(i);
        return result;
    }
    // 用过去两帧快照拟合每层的平移、转动和缩放，实测只用于复核。
    static Ownership formations(const Frame &old,const Frame &past,const Frame &now,const Groups &layers) {
        struct Member {
            Complex start,end;
            double speed;
            int layer;
        };
        std::unordered_map<int64_t,Complex> first;
        for(const auto &s:old.shapes)if(s.type<=2&&!s.row.v[12])
            first[identity(s)]={s.row.v[4],s.row.v[5]};
        std::vector<Member> dots;
        std::unordered_map<int64_t,int> index;
        for(const auto &s:past.shapes)if(s.type<=2&&!s.row.v[12]){
            const auto key=identity(s);
            auto found=first.find(key);
            if(found==first.end())continue;
            const auto *r=s.row.v;
            index[key]=int(dots.size());
            dots.push_back({found->second,{r[4],r[5]},std::hypot(r[14],r[15]),layers.at(key)});
        }
        struct Fit {
            int count=0;
            Complex src{},dst{},cross{},transform{};
            double srcPower=0,dstPower=0,loss=0;
            void add(const Member &m){
                ++count;src+=m.start;dst+=m.end;
                cross+=std::conj(m.start)*m.end;
                srcPower+=std::norm(m.start);dstPower+=std::norm(m.end);
            }
            void solve(){
                if(count<3)return;
                src/=count;dst/=count;
                double variance=srcPower-count*std::norm(src);
                if(variance<16*count){count=0;return;}
                transform=(cross-double(count)*std::conj(src)*dst)/variance;
                loss=std::max(0.,(dstPower-count*std::norm(dst)-std::norm(transform)*variance)/count);
            }
            double quality(Complex pos,Complex actual)const {
                if(count<3)return 0;
                double miss=std::norm(dst+transform*(pos-src)-actual);
                double support=std::min(1.,(count-2)/4.);
                return support*std::exp(-loss/9.-miss/16.);
            }
        };
        std::vector<Fit> fit(past.shapes.size());
        for(const auto &d:dots)fit[d.layer].add(d);
        for(auto &a:fit)a.solve();
        Ownership ownership;
        for(const auto &s:now.shapes)if(s.type<=2&&!s.row.v[12]){
            const auto key=identity(s);
            auto it=index.find(key);
            if(it==index.end())continue;
            int i=it->second;
            auto &a=fit[dots[i].layer];
            if(a.count<3)continue;
            const auto &m=dots[i];
            Complex actual(s.row.v[4],s.row.v[5]);
            double quality=a.quality(m.end,actual);
            // 大片弹区可发生非刚性展开。仅用周围其他弹拟合局部变换，
            // 检查它能否解释本弹，不能用单颗自身轨迹给自己打折。
            if(a.count>=8 && quality<.98){
                Fit patch;
                for(int j=0;j<int(dots.size());++j)if(j!=i&&dots[j].layer==m.layer&&
                    std::norm(m.end-dots[j].end)<60*60)patch.add(dots[j]);
                patch.solve();
                quality=std::max(quality,patch.quality(m.end,actual));
            }
            // 穿过 80 px 观察半径的时间，扣除识别整组运动所需的 12 帧。
            // 余下时间能覆盖多少个 24 帧预判窗，就有多少变化可以交给整组跟踪。
            double available=m.speed>0?std::clamp((80/m.speed-12)/24,0.,1.):1.;
            ownership[key]=quality*available;
        }
        return ownership;
    }
    // 只统计空区与弹区共用的那条边。密集区深处的弹不重复计入边界，
    // 边界外混入的散弹保留独立归属。
    double boundaryShare(const Map &m)const {
        double credited=0,boundary=0;
        for(int i=0;i<cells;++i)if(m.bulk[i]){
            int x=i%side-radius,y=i/side-radius;
            if(x*x+y*y>20*20)continue;
            for(int d:{-1,1,-side,side})if(valid[i+d]&&!m.bulk[i+d]){
                double w=100./(100+x*x+y*y);
                boundary+=w;
                credited+=w*m.known[i];
            }
        }
        return boundary?credited/boundary:0;
    }
    template<class Gap>
    Map raster(const Frame &f,const Groups &layers,double pad,Gap gap,const Ownership *links=nullptr)const {
        auto known=[&](const Shape &s){
            if(!links)return 0.f;
            auto it=links->find(identity(s));
            return it==links->end()?0.f:float(it->second);
        };
        Map map(valid);
        std::map<int,std::vector<const Shape*>> batches;
        int fresh=-1;
        for(const auto &s:f.shapes){
            if(s.row.v[12]==2 || s.x0-pad>center.x+extent || s.x1+pad<center.x-extent ||
               s.y0-pad>center.y+extent || s.y1+pad<center.y-extent)continue;
            auto found=layers.find(identity(s));
            // 窗口中新出现且无历史依据的对象各自成层。
            batches[found==layers.end()?fresh--:found->second].push_back(&s);
        }
        for(const auto &batch:batches){
            Layer layer;
            std::vector<const Shape*> dots;
            for(const Shape *item:batch.second){
                const auto &s=*item;
                int a=std::max(0,radius+int(std::ceil((s.x0-pad-center.x)/pitch)));
                int b=std::min(side-1,radius+int(std::floor((s.x1+pad-center.x)/pitch)));
                int c=std::max(0,radius+int(std::ceil((s.y0-pad-center.y)/pitch)));
                int d=std::min(side-1,radius+int(std::floor((s.y1+pad-center.y)/pitch)));
                // 同层也只连接符合弹排几何关系的邻弹。
                if(s.type<=2 && !s.row.v[12]){
                    auto r=s.row.v;
                    for(const Shape *other:dots){
                        auto t=other->row.v;
                        double dx=t[4]-r[4],dy=t[5]-r[5],sep=dx*dx+dy*dy;
                        if(sep>40*40 || sep<1)continue;
                        double vx=t[14]-r[14],vy=t[15]-r[15];
                        double speed=(std::hypot(r[14],r[15])+std::hypot(t[14],t[15]))*.5;
                        double transverse=speed>.01?std::abs(dx*(r[15]+t[15])-dy*(r[14]+t[14]))/(2*speed):0.;
                        // 不跨接相邻平行弹列。较远的横向邻弹需符合同源放射的几何关系。
                        if(sep>24*24 && (transverse<.9*std::sqrt(sep) ||
                             std::abs(vx*dy-vy*dx)>.14*std::sqrt(sep) || dx*vx+dy*vy<=0))continue;
                        if(vx*vx+vy*vy>1 || std::abs(std::hypot(r[14],r[15])-std::hypot(t[14],t[15]))>.65)continue;
                        int steps=int(std::ceil(std::sqrt(sep)/pitch));
                        for(int k=0;k<=steps;++k){
                            int x=radius+int(std::round((r[4]-center.x+dx*k/steps)/pitch));
                            int y=radius+int(std::round((r[5]-center.y+dy*k/steps)/pitch));
                            if(x>0&&x<side-1&&y>0&&y<side-1){
                                int cell=y*side+x;
                                layer.rowsMask[cell]=1;
                                if(links)layer.known[cell]=std::max(layer.known[cell],std::min(known(s),known(*other)));
                            }
                        }
                    }
                    dots.push_back(&s);
                }
                for(int y=c;y<=d;++y)for(int x=a;x<=b;++x){
                    int i=y*side+x;
                    if(valid[i]&&(links||!layer.blocked[i])&&gap(f,s,point(i),pad,nullptr)<=pad){
                        layer.blocked[i]=1;
                        if(links)layer.known[i]=std::max(layer.known[i],known(s));
                    }
                }
            }
            layer.contours(valid);
            map.intersect(batch.first,layer);
        }
        return map;
    }
    // 运动只在每一层自己的坐标集上测量。层间相交引起的连通性变化不产生费用。
    // 同格贡献按覆盖次数均摊，避免密集重叠反复计入。
    void changes(const Map &past,const Map &now,const Map *projected,Sample &out)const {
        double sum=0,occupied=0,overlap=0,open=0,miss=0,extra=0,unionArea=0;
        for(int i=0;i<cells;++i)if(double w=field[i]){
            sum+=w;
            if(now.bulk[i])occupied+=w;
            if(now.depth[i]>1)overlap+=w;
            bool a=now.interior(i);
            if(a)open+=w;
            if(!projected)continue;
            bool b=projected->interior(i);
            if(b&&!a)miss+=w;
            if(a&&!b)extra+=w;
            if(a||b)unionArea+=w;
        }
        if(unionArea>0){out[16]=miss/unionArea;out[17]=extra/unionArea;}
        if(occupied>0)out[18]=overlap/occupied;
        if(sum>0)out[19]=open/sum;
        double weightSum=0,forecastLoss=0,forecastArea=0;
        for(const auto &entry:now.walls){
            auto it=past.walls.find(entry.first);
            double w=0;
            for(int i:entry.second)w+=field[i]/now.depth[i];
            if(w==0)continue;
            weightSum+=w;
            if(it==past.walls.end()||it->second.empty()){out[5]+=w;continue;}
            auto mean=[](const std::vector<int> &v){
                Point p{};
                for(int i:v){p.x+=i%side;p.y+=i/side;}
                return Point{p.x/v.size(),p.y/v.size()};
            };
            const auto &a=it->second,&b=entry.second;
            auto p=mean(a),q=mean(b);
            int dx=int(std::round(q.x-p.x)),dy=int(std::round(q.y-p.y));
            int moved=0,still=0;
            for(int i:a){
                if(std::binary_search(b.begin(),b.end(),i))++still;
                int x=i%side+dx;
                if(x>=0&&x<side&&std::binary_search(b.begin(),b.end(),i+dx+dy*side))++moved;
            }
            out[4]+=w*std::min(1.,std::hypot(q.x-p.x,q.y-p.y)/5.);
            out[5]+=w*(1.-double(std::min(a.size(),b.size()))/std::max(a.size(),b.size()));
            out[6]+=w*(1.-double(std::max(moved,still))/std::min(a.size(),b.size()));
        }
        if(weightSum>0)for(int k=4;k<=6;++k)out[k]/=weightSum;
        if(!projected)return;
        // 只在至少一边暴露的位置比较各层，已被其他层完全遮住的边界不计。
        auto compare=[&](const Map &a,const Map &b){
            for(const auto &entry:a.walls){
                auto it=b.walls.find(entry.first);
                for(int i:entry.second)if(field[i] && a.depth[i]==1){
                    bool match=it!=b.walls.end()&&entry.first>=0&&
                        std::binary_search(it->second.begin(),it->second.end(),i);
                    if(!match&&b.bulk[i])continue;
                    forecastArea+=field[i];
                    if(!match)forecastLoss+=field[i];
                }
            }
        };
        compare(now,*projected);compare(*projected,now);
        if(forecastArea>0)out[20]=forecastLoss/forecastArea;
    }
    double roomError(const Map &a,const Map &b)const {
        // 加权对称差。交集本身可以有任意多块，不给这些块编号或做跨帧配对。
        double loss=0,area=0;
        for(int i=0;i<cells;++i)if(field[i]){
            bool left=a.interior(i),right=b.interior(i);
            if(left||right)area+=field[i];
            if(left!=right)loss+=field[i];
        }
        return area?loss/area:0;
    }
    // 同时检查空区丢失、假空区以及局部穿孔。大空区优先，中心附近权重更高。
    double mismatch(const Map &estimate,const Map &now)const {
        double error=0,area=0;
        for(int i=0;i<cells;++i)if(valid[i]){
            int x=i%side-radius,y=i/side-radius;
            if(x*x+y*y>20*20)continue;
            double w=100./(100+x*x+y*y);
            error+=w*(.25*(estimate.blocked[i]!=now.blocked[i])+
                      .75*(estimate.bulk[i]!=now.bulk[i]));
            area+=w*(.25*(estimate.blocked[i]||now.blocked[i])+
                     .75*(estimate.bulk[i]||now.bulk[i]));
        }
        return error/std::max(1.,area);
    }
    struct Threat {
        int id,part;
        double x,y,vx,vy,speed,size,load,known;
    };
    // 近处能改变走位的弹需要逐颗辨认。速度和方向相近、成列移动的邻弹可以一起读。
    // 每颗弹只用自己的邻域确定折减，规则大波不会给混在其中的异速散弹打折。
    template<class Gap>
    void threats(const Frame &f,const Frame &past,const Frame *const forecasts[3],const Ownership &links,
                 double pad,Gap gap,Sample &out)const {
        std::vector<Threat> nearby;
        double beams=0;
        for(const auto &s:f.shapes){
            auto r=s.row.v;
            if(r[12]==2 || s.x0>center.x+92 || s.x1<center.x-92 ||
               s.y0>center.y+92 || s.y1<center.y-92)continue;
            if(r[12]!=0 || s.type>2){
                // 长光束的中心可能远在屏幕外，按当地被覆盖的面积计入。
                double area=0;
                for(int i=0;i<cells;++i)if(weight[i] && gap(f,s,point(i),pad,nullptr)<=pad)area+=weight[i];
                beams+=area/total;
                continue;
            }
            double x=r[4]-center.x,y=r[5]-center.y,vx=r[14],vy=r[15];
            double speed=std::hypot(vx,vy),size=std::max(std::abs(r[6]),std::abs(r[7]));
            double distance=std::hypot(std::max(0.,std::abs(x)-(s.x1-s.x0)*.5),
                                       std::max(0.,std::abs(y)-(s.y1-s.y0)*.5));
            double near=std::clamp((40.-distance)/34.,0.,1.);
            double facing=(speed>0 && x*vx+y*vy>0)?.32:1.;
            // 24 帧内将进入视野中心的来弹需提前辨认，横穿后离开的弹只计近处负担。
            double lead=speed>0?std::clamp(-(x*vx+y*vy)/(speed*speed),0.,24.):0.;
            double closest=std::hypot(x+lead*vx,y+lead*vy)-size;
            double entry=std::clamp(1-closest/30,0.,1.)*(1-lead/30.);
            double impact=std::max(near*near,entry);
            // 距离按判定边缘度量。距离和提前量已含弹速，不能再按弹速超线性放大。
            double rate=.18+1.6*speed*speed/(speed*speed+10);
            double load=impact*facing*rate*std::min(1.3,(size+4)/7);
            auto it=links.find(identity(s));
            nearby.push_back({s.id,s.part,x,y,vx,vy,speed,size,load,it==links.end()?0.:it->second});
        }
        double mass=0,effective=0,x=0,y=0,v2=0,ux=0,uy=0,moving=0,repeat=0,central=0,knownMass=0;
        double error[3]={};
        double logSize=0,logSize2=0,visible=0;
        for(const auto &a:nearby){
            // 以判定边缘到当前视野的距离加权，只在多种尺寸同时在场时产生离散度。
            double w=std::clamp(1-(std::hypot(a.x,a.y)-a.size)/80.,0.,1.);
            double z=std::log2(std::max(1.,a.size));
            logSize+=w*z;logSize2+=w*z*z;visible+=w;
        }
        if(visible>0)out[24]=std::min(1.,std::sqrt(std::max(0.,logSize2/visible-std::pow(logSize/visible,2))));
        for(const auto &a:nearby)if(a.load>0){
            double support=0, overlap=0;
            for(const auto &b:nearby){
                if(&a==&b)continue;
                double dx=b.x-a.x,dy=b.y-a.y,r2=dx*dx+dy*dy;
                if(r2>=48*48)continue;
                double du=b.vx-a.vx,dv=b.vy-a.vy,ds=b.speed-a.speed;
                double q=(du*du+dv*dv)/.16+ds*ds/.026;
                // 同一束内相邻判定框遮住相同的局部空间时，分摊辨认量。
                double radius=a.size+b.size+6;
                double same=std::max(0.,1-r2/(radius*radius));
                overlap+=same*std::exp(-(du*du+dv*dv)/4);
                if(q>=8)continue;
                // 同路跟进的一串可按节奏整体读，横向弹排仍要找两端和间隙。
                double cross=a.speed>.01?(dx*a.vy-dy*a.vx)/a.speed:0.;
                double sameLane=std::exp(-cross*cross/40.);
                support+=(1-r2/(48*48))*std::exp(-q)*(.10+2.8*sameLane);
            }
            // 在六帧前的同一小片区域见过另一颗同速同向弹，视为重复经过。
            // 不用本弹与自身匹配，否则慢弹、停驻弹会天然获得折减。
            double recurrence=0;
            for(const auto &b:past.shapes){
                if(b.row.v[12]!=0 || b.type>2 || (a.id==b.id && a.part==b.part))continue;
                auto r=b.row.v;
                double dx=r[4]-center.x-a.x,dy=r[5]-center.y-a.y;
                double du=r[14]-a.vx,dv=r[15]-a.vy;
                double e=(dx*dx+dy*dy)/144.+(du*du+dv*dv)/.12;
                if(e<8)recurrence=std::max(recurrence,std::exp(-e));
            }
            double group=1+1.25*support;
            double w=a.load*(.003+.997/(group*group))*(1-.75*recurrence)/(1+overlap);
            repeat+=a.load*recurrence;
            knownMass+=w*a.known;
            // 同一位置即使有其他弹重叠，仍要看此前能否辨认出本弹。
            // 分部编号只做跨帧关联，不作为任何权重的输入。
            if(std::max(std::abs(a.x),std::abs(a.y))<=32+a.size){
                central+=w;
                for(int j=0;j<3;++j)if(forecasts[j]){
                    double miss=1;
                    for(const auto &b:forecasts[j]->shapes)if(b.id==a.id && b.part==a.part){
                        double dev=std::hypot(b.row.v[4]-center.x-a.x,b.row.v[5]-center.y-a.y);
                        miss=std::min(miss,std::clamp((dev-1)/(a.size+pad+1),0.,1.));
                    }
                    error[j]+=w*miss;
                }
            }
            mass+=a.load;effective+=w;
            x+=w*a.vx;y+=w*a.vy;v2+=w*a.speed*a.speed;
            // 12 帧内连一格都移不到的缓慢漂移，方向不确定，保留其占用。
            if(a.speed*12>=pitch){ux+=w*a.vx/a.speed;uy+=w*a.vy/a.speed;moving+=w;}
        }
        out[0]=mass+beams;
        out[1]=effective+std::min(1.,beams);
        if(effective>0)out[2]=std::sqrt(std::max(0.,v2/effective-(x*x+y*y)/(effective*effective)));
        if(moving>0)out[3]=std::sqrt(std::max(0.,1-std::hypot(ux,uy)/moving));
        if(central>0)for(int j=0;j<3;++j)out[12+j]=error[j]/central;
        if(mass>0)out[15]=repeat/mass;
        if(out[1]>0)out[26]=knownMass/(effective+std::min(1.,beams));
    }
    template<class Gap>
    Sample measure(const Frame &now,const Frame &past,const Frame &old,const Frame *const forecasts[3],
                   double pad,Gap gap,const Frame *earliest=nullptr)const {
        Sample result{};
        if(!total)return result;
        auto layers=groups(past);
        auto links=forecasts[1]?formations(old,past,now,layers):Ownership{};
        threats(now,past,forecasts,links,pad,gap,result);
        auto a=raster(now,layers,pad,gap,&links),b=raster(past,layers,pad,gap);
        result[25]=boundaryShare(a);
        for(int i=0;i<cells;++i)if(weight[i] && a.bulk[i]!=a.blocked[i])
            result[a.blocked[i]?7:8]+=weight[i]/total;
        if(!forecasts[0])changes(b,a,nullptr,result);
        for(int j=0;j<3;++j)if(forecasts[j]){
            auto predicted=j==0?raster(*forecasts[j],layers,pad,gap):
                raster(*forecasts[j],groups(j==1?old:earliest?*earliest:*forecasts[j]),pad,gap);
            if(j==0)changes(b,a,&predicted,result);
            result[9+j]=mismatch(predicted,a);
            result[21+j]=roomError(predicted,a);
        }
        return result;
    }
};
