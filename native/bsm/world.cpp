#include "runtime.hpp"

namespace bsm {
Obj& World::create(int kind,int owner) {
    int key=++serial;
    auto& o=objects[key];
    o.id=key;o.kind=kind;o.owner=owner;
    if(o.enemy())enemyIds.insert(key);
    return o;
}
Obj* World::find(int id) {
    auto it=objects.find(id);
    return it==objects.end()||it->second.removed?nullptr:&it->second;
}
Shot* World::sprite(const Obj& o) {
    auto& shots=pack.shots[o.friendly];
    auto it=shots.find(o.graphic);
    return it==shots.end()?nullptr:&it->second;
}
void World::broadcast(int evt,const V& argument) {
    // 项目机体不加载原作玩家脚本，同步处理其 ev_ResetClip 事件。
    if(pack.hsob&&!pl&&evt==4000102&&argument.length_as_array()==4){
        auto edge=[&](unsigned i){return double(argument.index_as_array(i).as_real());};
        Rect clip{edge(0)+6,edge(1)+16,edge(2)-6,edge(3)-16};
        if(clip.l<=clip.r&&clip.t<=clip.b)playerClip=clip;
    }
    if(road&&!sequence&&(evt==3000002||evt==3000006)){done=true;return;}
    for(auto& [id,s]:scripts)if(s->started&&!s->closed)s->notify(evt,argument);
}
void World::begin(string entry,int difficulty,int craft,bool withPlayer,bool continuous) {
    sequence=continuous;
    file=path(entry);
#ifdef BR_PH3SX
    stage=file.at(7)-'0';
    if(stage<1||stage>8||difficulty<0||difficulty>6||craft<0||craft>3)
        throw std::runtime_error("invalid ph3sx entry");
    rank=difficulty;player=craft;
    road=file.find("/stage")!=string::npos;
    auto& p=create(Obj::Player,0);p.x=px;p.y=py;
    scene=create(Obj::Scene,0).id;
    areas.try_emplace("spell"); // Disable the per-file standalone debug defaults.
    auto& st=areas["stage"];
    st["GM_MODE"]=integer(sequence?(stage>6?1:0):road?2:3);
    st["GM_DIFF"]=integer(rank);st["GM_PLYR"]=integer(craft);
    st["CURRENT_STAGE"]=integer(stage);st["PL_POWER"]=number(400);
    st["STAGEPRAC_PHASE"]=integer(file.find("_part")==string::npos?0:file.at(file.find("_part")+5)-'0');
    areas["config"]["EFF_CMN"]=integer(0);
    areas["title"]["ST_INDEX"]=integer(stage);
    areas["title"]["FIRST_STAGE"]=integer(stage);
    if(withPlayer){
        auto& ps=load("player/pl"+std::to_string(craft)+".dnh");pl=ps.id;ps.start();
    }
    if(pack.spMedia){
        areas["config"]["EFF_BKG"]=integer(1); // Original 2D backgrounds, without Direct3D shaders.
        load("title/controlse.dnh").start();
    }
    auto& resources=load("system/resources.dnh");resources.start();
    st["PL_POWER"]=integer(road&&stage<=2?(stage==1?100:300):400);
    auto& items=load("system/script_controlitem.dnh");item=items.id;items.start();
    auto& s=load(file);main=s.id;
    if(road)s.start();else enter(s);
#else
    stage=file.at(9)-'0';
    // 大于等于 40 的机体号编码 Extra 虹色的两个副装备，低两位仍表示角色。
    int pair=craft>=40?(craft-40)/4:1;
    bool pairValid=stage==7&&pair/7<pair%7;
    bool craftValid=craft>=0&&(pack.hsob?(craft<40||pairValid):craft<6);
    if(stage<1||stage>(pack.hsob?7:6)||difficulty<0||difficulty>(pack.hsob?5:3)||
       !craftValid||(pack.hsob&&((stage==7)!=(difficulty>=4))))
        throw std::runtime_error("invalid ph3 entry");
    rank=difficulty;player=craft;
    road=file.find("/road")!=string::npos;
    inspect=file.find("_plural.")!=string::npos;
    auto& p=create(Obj::Player,0);p.x=px;p.y=py;
    scene=create(Obj::Scene,0).id;
    areas["Stg"]={{"StageIndex",number(stage)},{"Difficult",number(rank)},{"PlayMode",number(road||inspect?2:3)}};
    areas["Config"]["Background"]=number(1); // BSM ships its own BackGroundLite tasks.
    if(pack.hsob){
        // System/lib/lib_Common 设定全屏坐标。SetYukeMode 在这个坐标系里移动可玩边界。
        frameWidth=640;frameHeight=480;frameLeft=frameTop=0;
        playerClip={38,32,410,448};
        px=p.x=224;py=p.y=432;priorityShot=60;
        player=craft%4;
        int equip=craft>=40?7:craft/4;
        if(stage==7&&equip<7)equip=7;
        auto& stg=areas["Stg"];
        // Extra 的最终符卡只在正式流程中判定，正篇以关卡结束为界跳过结局。
        if(sequence&&stage==7)stg["PlayMode"]=number(1);
        stg["Difficult"]=number(stage==7?10:rank);
        stg["DifficultEx"]=number(rank==5?1:0);
        if(road&&stage==7&&file.find("_part")!=string::npos)
            stg["ChapterIndex"]=number(file.at(file.find("_part")+5)-'0');
        auto& system=areas["System"];
        system["PlayerType"]=system["PlayerType_Base"]=number(equip);
        if(equip==7)system["PlayerSubWeapon"]=array({number(pair/7),number(pair%7)});
    }
    if(inspect) {
        areas["Stg"]["LWWishItem"]=number(1);
        areas["Stg"]["StageWishItem"]=number(1);
    }
    if(withPlayer){
        string name=string("player/player_pl0")+char('1'+craft/2)+char('a'+craft%2)+".dnh";
        if(pack.hsob)name=string("player/hsob/hsob_pl0")+char('1'+player)+".dnh";
        auto& ps=load(name);pl=ps.id;ps.start();
    }
    load("system/controlsound.dnh").start();
    if(sequence||pack.hsob){
        auto& items=load("system/controlitem.dnh");item=items.id;items.start();
    }
    if(pack.hsob&&sequence)load("system/chaptersystem.dnh").start();
    auto& s=load(file);main=s.id;
    if(!road&&!inspect)enter(s);
    else s.start();
    if(inspect)s.notify(file.find("06b_")!=string::npos?3000006:3000002,number(1));
#endif
}
void World::enter(Script& s){
        phase=s.id;++phaseCount;
        history.push_back(s.file);
        age=0;boss=-1;spell=false;hits=0;bombs=0;
        s.call("");
        auto request=[&](int e){s.result=V();return s.notify(e);};
        hp=request(EV_REQUEST_LIFE).as_real();
        timer=original=int(request(EV_REQUEST_TIMER).as_real()*60);
        last=request(EV_REQUEST_IS_LAST_SPELL).as_boolean();
        durable=request(EV_REQUEST_IS_DURABLE_SPELL).as_boolean();
        s.result=V();
        if(hp<=0&&!sequence)throw std::runtime_error("Missing EV_REQUEST_LIFE: "+s.file);
        s.start();
}
void World::nextPhase(){
    if(phase)return;
    while(true){
        if(activeGroup&&find(activeGroup)&&groupIndex<groups[activeGroup].size()){
            auto& s=load(groups[activeGroup][groupIndex++]);
            enter(s);
            return;
        }
        if(auto group=find(activeGroup))group->removed=true;
        activeGroup=0;
        if(pendingGroups.empty())return;
        activeGroup=scene=pendingGroups.front();pendingGroups.pop_front();
        groupIndex=0;
    }
}

// StgCommon.cpp: deferred patterns resolve NO_CHANGE against the preceding velocity.
void World::activate(Obj& o,Motion m) {
    constexpr int keep=-16777216;
    if(m.kind==Motion::XY){
        if(m.speed==keep)m.speed=o.speed()*cs(o.direction());
        if(m.dir==keep)m.dir=o.speed()*sn(o.direction());
    }else{
        if(m.speed==keep)m.speed=o.speed();
        if(m.dir==keep)m.dir=o.direction();
        if(auto ref=find(m.relative))m.dir+=angle(ref->x-o.x,ref->y-o.y);
    }
    if(m.graphic>=0)o.graphic=m.graphic;
    o.motion=m;
}
static double accelerate(double v,double a,double limit) {
    if(a>0)return std::min(v+a,limit);
    if(a<0)return std::max(v+a,limit);
    return v;
}
void World::move(Obj& o) {
    bool modified=modifier&&o.bullet()&&!o.friendly;
    if(modified)modifier(0,o.id,&o.x,&o.y,o.x,o.y,0,o.kind!=Obj::Bullet);
    double oldX=o.x,oldY=o.y;
    ++o.age;
    if(o.fade>0&&--o.fade==0)o.removed=true;
    if(o.delay>0){--o.delay;return;}
    while(!o.patterns.empty()&&o.patterns.begin()->first<=o.moves){
        activate(o,o.patterns.begin()->second);
        o.patterns.erase(o.patterns.begin());
    }
    auto& m=o.motion;
    ++o.moves;
    if(o.kind==Obj::Curve||o.kind==Obj::Loose)o.trail.push_front({o.x,o.y,0});
    if(m.kind==Motion::XY){
        m.speed=accelerate(m.speed,m.acc,m.limit);
        m.dir=accelerate(m.dir,m.omega,m.limitY);
        o.x+=m.speed;o.y+=m.dir;
    }else{
        if(m.kind==Motion::Weight){
            double d=hypot(m.x-o.x,m.y-o.y);
            m.speed=d<1?0:std::min(m.limit,d/m.weight);
        }else if(m.kind==Motion::Polar){
            m.speed=accelerate(m.speed,m.acc,m.limit);m.dir+=m.omega;
        }
        o.x+=m.speed*cs(m.dir);o.y+=m.speed*sn(m.dir);
        if(m.kind==Motion::Line&&--m.stop<=0)m.speed=0;
    }
    if(!o.bullet())return;
    if(m.graphic>=0)o.graphic=m.graphic;
    if(modified){
        auto data=sprite(o);
        modifier(1,o.id,&o.x,&o.y,oldX,oldY,data?data->hit.r:0,o.kind!=Obj::Bullet);
    }
    if(o.kind==Obj::Curve||o.kind==Obj::Loose){
        double distance=0,lx=o.x,ly=o.y;
        for(size_t t=0;t<o.trail.size();++t){
            auto& point=o.trail[t];
            distance+=hypot(point.x-lx,point.y-ly);
            lx=point.x;ly=point.y;
            point.r=distance;
            if(distance>=o.length||t>=1024){o.trail.resize(t+1);break;}
        }
    }
    if(o.erase>=0&&--o.erase<=0)o.removed=true;
    if(o.clip){
        auto inside=[&](double x,double y){return x>=-clip.l&&x<=frameWidth+clip.r&&y>=-clip.t&&y<=frameHeight+clip.b;};
        if(inside(o.x,o.y))return;
        if(o.kind==Obj::Straight&&inside(o.x+o.length*cs(o.laserAngle),o.y+o.length*sn(o.laserAngle)))return;
        for(auto& pt:o.trail)if(inside(pt.x,pt.y))return;
        o.removed=true;
    }
}
static double distanceTo(double x,double y,double x1,double y1,double x2,double y2){
    double dx=x2-x1,dy=y2-y1;
    double den=dx*dx+dy*dy;
    double t=den?std::clamp(((x-x1)*dx+(y-y1)*dy)/den,0.,1.):0.;
    return hypot(x1+t*dx-x,y1+t*dy-y);
}
void World::collide() {
    vector<Obj*> targets;
    for(auto& [id,o]:objects){
        o.hit=false;o.shotHits=0;o.contacts.clear();
        if(!o.enemy()||!o.active||o.removed||o.life<=0)continue;
        if(o.toShot.r>0)targets.push_back(&o);
        auto& c=o.toPlayer;
        if(c.r>0&&hypot(px-c.x,py-c.y)<hitRadius+c.r)hit=true;
    }
    for(auto& [id,o]:objects){
        if(!o.active||o.removed||o.delay>0||o.fade>=0||!o.enabled||(!o.bullet()&&o.kind!=Obj::Spell))continue;
        auto data=sprite(o);
        Circle c=data?data->hit:Circle{};
        if(o.radius>=0)c.r=o.radius;
        double rot=o.rz+(data&&data->fixed?0:o.direction()+90);
        double x=o.x+c.x*cs(rot)-c.y*sn(rot),y=o.y+c.x*sn(rot)+c.y*cs(rot);
        if(o.friendly||o.kind==Obj::Spell){
            for(auto* enemy:targets){
                auto& target=enemy->toShot;
                bool bomb=o.kind==Obj::Spell;
                bool overlap=bomb?(o.toShot.r>0?hypot(o.toShot.x-target.x,o.toShot.y-target.y)<o.toShot.r+target.r:
                    distanceTo(target.x,target.y,o.x,o.y,o.x+o.length*cs(o.laserAngle),o.y+o.length*sn(o.laserAngle))<target.r+o.width/2):
                    hypot(x-target.x,y-target.y)<c.r+target.r;
                if(overlap){
                    o.hit=true;o.contacts.push_back(enemy->id);
                    if(!bomb)++enemy->shotHits;
                    enemy->life=std::max(0.,enemy->life-o.damage*((bomb||o.spellFactor)?enemy->bombRate:enemy->rate)/100);
                    if(!bomb&&!o.resist&&--o.penetration<=0){o.removed=true;break;}
                }
            }
            continue;
        }
        double d=hypot(x-px,y-py)-c.r;
        if(o.lineActive){
            d=distanceTo(px,py,o.lineX,o.lineY,o.lineX2,o.lineY2)-o.lineWidth/2;
        }else if(o.kind!=Obj::Bullet){
            double width=o.hitWidth>=0?o.hitWidth:o.width/4;
            double from=o.start<0?o.length*0.1:o.start,to=o.length-(o.end<0?o.length*0.1:o.end);
            if(o.kind==Obj::Straight){
                if(o.moves<10)continue;
                double ux=cs(o.laserAngle),uy=sn(o.laserAngle);
                d=distanceTo(px,py,o.x+ux*from,o.y+uy*from,o.x+ux*to,o.y+uy*to)-width/2;
            }else{
                d=1e9;
                double lx=x,ly=y;
                for(auto& pt:o.trail){
                    if(pt.r>=from&&pt.r<=to)d=std::min(d,distanceTo(px,py,lx,ly,pt.x,pt.y)-width/2);
                    lx=pt.x;ly=pt.y;
                }
            }
        }
        if(d<hitRadius){hit=true;o.grazed=true;}
        else if(d<grazeRadius&&!o.grazed){
            o.grazed=true;++graze;
#ifdef BR_PH3SX
            grazedIds.push_back(integer(o.id));
#endif
        }
    }
}
void World::step(int input) {
    if(done)return;
#ifdef BR_PH3SX
    if(invincible>0)--invincible;
    grazedIds.clear();
    soundMix.clear();
#endif
    ++tick;previous=keys;keys=input;hit=false;sounds.clear();
    double dx=!!(keys&8)-!!(keys&4),dy=!!(keys&2)-!!(keys&1);
    double speed=(keys&32?slow:fast)/(dx&&dy?std::sqrt(2.):1.);
    px=std::clamp(px+dx*speed,playerClip.l,playerClip.r);py=std::clamp(py+dy*speed,playerClip.t,playerClip.b);
    auto& p=objects.at(1);p.x=px;p.y=py;
    for(auto& [id,s]:scripts)if(s->started&&!s->closed)s->call("MainLoop");
    for(auto& [id,o]:objects)if(o.active&&!o.removed&&(o.enemy()||o.bullet()||o.kind==Obj::Item))move(o);
    collide();
    if(item){
        for(auto& [key,o]:objects)if(o.kind==Obj::Item&&!o.removed){
            if(hypot(px-o.x,py-o.y)<16){
                auto& control=*scripts.at(item);
                control.argument2=number(o.id);
                control.notify(EV_GET_ITEM,number(o.graphic));
                o.removed=true;
            }else if(o.y>512)o.removed=true;
        }
        if(sequence)nextPhase();
    }
    if(phase){
        if(timer>0&&--timer==0)
            for(auto& [id,o]:objects)if(o.kind==Obj::Boss&&o.owner==phase)o.life=0;
        bool alive=false;
        for(auto& [id,o]:objects)if(o.kind==Obj::Boss&&o.owner==phase&&(o.life>0||hp==0)&&!o.removed)alive=true;
        if((!alive&&boss!=-1)||scripts.at(phase)->closed||(sequence&&!find(activeGroup))){
            if(++age==1)broadcast(EV_END_BOSS_STEP,V());
            if(age>=2){
                if(!sequence)done=true;
                else{
                    phase=0;boss=-1;timer=-1;
                    nextPhase();
                }
            }
        }
    }
    for(auto it=objects.begin();it!=objects.end();){
        auto& o=it->second;
        if(o.removed||(o.owner&&scripts.at(o.owner)->closed)){
            if(o.enemy()){++kills;enemyIds.erase(o.id);}
            it=objects.erase(it);
        }else ++it;
    }
    if(scripts.at(main)->closed)done=true;
    for(auto it=scripts.begin();it!=scripts.end();){
        if(it->second->closed&&it->first!=main&&it->first!=phase)it=scripts.erase(it);
        else ++it;
    }
}
}
