#include "bridge.h"
#include "runtime.hpp"

namespace bsm {
namespace {
unique_ptr<Pack> data;
unique_ptr<World> world;
string error;
BRBSM_State state;
vector<BRBSM_Draw> draws;
vector<BRBSM_Enemy> enemies;
int previousGraze=0;

template<typename F> const char* checked(F action){
    try {action();return nullptr;}
    catch(const std::exception& e){error=e.what();return error.c_str();}
    catch(...){return "ph3 internal exception";}
}
void update(){
    auto& w=*world;
    auto boss=w.find(w.boss);
    state={w.phaseCount,w.music,w.tick,w.done,w.hit,w.shots,w.timer,w.graze,w.life,w.stock,w.hits,w.boss,0,0,int(w.sounds.size()),w.down,
           w.px,w.py,boss?boss->life:0,w.hp,w.score,w.fast,w.slow};
    if(w.pack.hsob){state.x-=32;state.y-=16;}
    enemies.clear();
    for(auto& [id,o]:w.objects)if(o.active&&!o.removed){
        if(o.bullet()&&!o.friendly)++state.bullets;
        if(o.enemy()&&o.life>0){
            ++state.enemies;
            auto& c=o.toShot;
            enemies.push_back({id,o.kind==Obj::Boss,(c.r>0?c.x:o.x)-(w.pack.hsob?32:0),(c.r>0?c.y:o.y)-(w.pack.hsob?16:0),c.r,o.life});
        }
    }
}

unsigned channel(double c){return c>0?unsigned(std::min(c,255.)):0;}
unsigned color(Obj& o,double alpha){
    return (channel(o.alpha*alpha)<<24)|(channel(o.red)<<16)|(channel(o.green)<<8)|channel(o.blue);
}
void quad(const char* texture,int layer,bool add,Rect src,Rect dest,double x,double y,
          double sx,double sy,double rotation,unsigned argb,bool bullet=false){
    if(!std::isfinite(x+y+sx+sy+rotation)||!(argb>>24)||sx==0||sy==0||dest.l==dest.r||dest.t==dest.b)return;
    double c=cs(rotation),s=sn(rotation);
    BRBSM_Draw q{texture,layer,int(add),int(bullet),{}};
    for(int i=0;i<4;++i){
        bool right=i==1||i==2,bottom=i>=2;
        double dx=(right?dest.r:dest.l)*sx,dy=(bottom?dest.b:dest.t)*sy;
        q.vertices[i]={float(x+dx*c-dy*s),float(y+dx*s+dy*c),
                       float(right?src.r:src.l),float(bottom?src.b:src.t),argb};
    }
    draws.push_back(q);
}
void drawShot(Obj& o){
    auto* data=world->sprite(o);
    if(!data||!data->alpha)return;
    auto& d=*data;
    bool delay=o.delay>0&&d.delay.r!=d.delay.l;
    Rect src=delay?d.delay:d.src;
    if(!delay&&!d.animation.empty()){
        int length=0;
        for(auto& f:d.animation)length+=f.first;
        int frame=length?o.age%length:0;
        for(auto& f:d.animation)if((frame-=f.first)<0){src=f.second;break;}
    }
    int layer=o.friendly?1:2;
    double width=std::abs(src.r-src.l),height=std::abs(src.b-src.t);
    auto image=d.image.c_str();
    unsigned argb=color(o,(o.fade<0?1.:o.fade/30.)*d.alpha/255);
    if(o.kind==Obj::Bullet||delay){
        double rot=o.rz+(d.fixed?0:o.direction()+90)+o.age*d.spin;
        double scale=delay?std::min(2.,0.5+o.delay/15.):1.;
        quad(image,layer,d.add,src,{-width/2,-height/2,width/2,height/2},o.x,o.y,
             o.sx*scale,o.sy*scale,rot,argb,!o.friendly&&o.kind==Obj::Bullet&&!delay);
    }
    if(o.kind==Obj::Straight){
        double half=o.width*(delay?.05:std::min(1.,o.moves*.1))*.5;
        quad(image,layer,d.add,src,{-half,-o.length,half,0},o.x,o.y,1,1,o.laserAngle+90,argb);
    }else if(!delay&&!o.trail.empty()){
        double lx=o.x,ly=o.y,prev=0;
        double total=o.trail.back().r;
        if(total<=0)return;
        for(auto& p:o.trail){
            double len=p.r-prev;
            if(len>0)quad(image,layer,d.add,{src.l,src.t+height*prev/total,src.r,src.t+height*p.r/total},
                {-o.width/2,0,o.width/2,len},lx,ly,1,1,angle(p.x-lx,p.y-ly)-90,argb);
            prev=p.r;lx=p.x;ly=p.y;
        }
    }
}
void render(){
    draws.clear();
    vector<Obj*> list;
    for(auto& [id,o]:world->objects){
        if(o.removed||!o.active||o.alpha<=0)continue;
#ifdef BR_PH3SX
        // Rain items hide the hit object and draw a separate sprite in the original script.
        if(!o.visible&&!(o.kind==Obj::Item&&o.graphic>=256&&o.graphic<=258))continue;
        if(!world->pack.spMedia&&(o.enemy()||(o.kind==Obj::Player&&world->pl))){
            list.push_back(&o);
            continue;
        }
#else
        if(!o.visible)continue;
#endif
        if(o.bullet()||o.kind==Obj::Item||(!o.texture.empty()&&o.kind==Obj::Sprite&&world->pack.assets.count(o.texture)))
            list.push_back(&o);
    }
    std::stable_sort(list.begin(),list.end(),[](auto a,auto b){return a->priority<b->priority;});
    for(auto object:list){
        Obj& o=*object;
        if(o.bullet()){drawShot(o);continue;}
#ifdef BR_PH3SX
        if(o.kind==Obj::Item&&world->pack.spMedia){
            auto& data=world->pack.shots[2];
            auto it=data.find(o.graphic);
            if(it!=data.end()){
                const auto& d=it->second;
                double r=(d.src.r-d.src.l)/2,h=(d.src.b-d.src.t)/2;
                quad(d.image.c_str(),1,d.add,d.src,{-r,-h,r,h},o.x,o.y,o.sx,o.sy,o.rz,color(o,d.alpha/255.));
            }
            continue;
        }
        if(o.enemy()||o.kind==Obj::Player||o.kind==Obj::Item){
            const bool boss=o.kind==Obj::Boss,player=o.kind==Obj::Player;
            const char* name=player?"@player":boss?"@boss":o.kind==Obj::Item?"@star_small15":"@enemy";
            if(o.kind==Obj::Item&&o.graphic>=256&&o.graphic<=258)
                name=o.graphic==256?"@star_small1":o.graphic==257?"@star_small11":"@star_small7";
            double r=boss?32:player?16:o.kind==Obj::Item?5:15,h=player?24:r;
            quad(name,1,false,{},{-r,-h,r,h},o.x,o.y,1,1,0,color(o,1));
            continue;
        }
#endif
        if(o.kind==Obj::Item){
            // system/lib/Dat_ItemData.dnh
            Rect src;
            double alpha=1;
            bool add=o.graphic==3;
            if(world->pack.hsob){
                // 真珠岛的碎片、残机和时间道具使用不同于魔宝城的图集位置。
                add=o.graphic==2||o.graphic==10;
                if(o.graphic==1){src={0,0,16,16};alpha=160./255;}
                else if(o.graphic==2){src={80,0,96,16};alpha=68./255;}
                else if(o.graphic==3||o.graphic==4){
                    double x=(o.graphic-3)*32;
                    src={x,32,x+32,64};
                }else if(o.graphic==5||o.graphic==6||o.graphic==11){
                    double x=((o.age/4)%5)*64,y=128;
                    if(o.graphic==11)alpha=160./255;
                    else{x+=192;y=(o.graphic-5)*64;}
                    src={x,y,x+64,y+64};
                }else if(o.graphic==10){src={0,384,64,448};alpha=96./255;}
                else continue; // 12、13 在脚本中另绘，原图集透明。
            }else if(o.graphic==2||o.graphic==12){
                int frame=(o.age/4)%16;
                double x=(frame%8)*32,y=128+32*(frame/8);
                src={x,y,x+32,y+32};
            }else if(o.graphic>=4&&o.graphic<=7){
                double x=(o.graphic-4)*32;
                src={x,32,x+32,64};
            }else if(o.graphic==1){src={0,0,16,16};alpha=160./255;}
            else if(o.graphic==3){src={80,0,96,16};alpha=68./255;}
            else continue;
            double r=(src.r-src.l)/2;
            quad("img/system/item.png",1,add,src,{-r,-r,r,r},o.x,o.y,o.sx,o.sy,o.rz,color(o,alpha));
            continue;
        }
        int layer=o.priority<30?0:o.priority<world->priorityShot?1:2;
        bool add=o.blend==BLEND_ADD_ARGB||o.blend==BLEND_ADD_RGB;
        if(o.vertices.empty()){
            quad(o.texture.c_str(),layer,add,o.src,o.dst,o.x,o.y,o.sx*cs(o.ry),o.sy*cs(o.rx),o.rz,color(o,1));
            continue;
        }
        auto& pts=o.vertices;
        auto size=world->pack.sizes.at(o.texture);
        for(size_t i=2;i<pts.size();i+=o.primitive==PRIMITIVE_TRIANGLELIST?3:1){
            BRBSM_Draw q{o.texture.c_str(),layer,int(add),0,{}};
            size_t idx[]={o.primitive==PRIMITIVE_TRIANGLEFAN?0:i-2,i-1,i,i};
            for(int k=0;k<4;++k){
                auto& p=pts[idx[k]];
                double x=p.x*o.sx,y=p.y*o.sy;
                unsigned c=channel(p.a*o.alpha/255)<<24|channel(p.r*o.red/255)<<16|
                    channel(p.g*o.green/255)<<8|channel(p.b*o.blue/255);
                q.vertices[k]={float(o.x+x*cs(o.rz)-y*sn(o.rz)),float(o.y+x*sn(o.rz)+y*cs(o.rz)),float(p.normalized?p.u*size.first:p.u),float(p.normalized?p.v*size.second:p.v),c};
            }
            draws.push_back(q);
        }
    }
}
}
}
using namespace bsm;
#ifdef BR_PH3SX
BSM_PUBLIC void BRSP_SoundMix(int index,float* gain,float* pan){
    if(!world||index<0||size_t(index)>=world->soundMix.size())return;
    auto mix=world->soundMix[index];
    if(gain)*gain=mix.first;
    if(pan)*pan=mix.second;
}
BSM_PUBLIC int BRSP_Power(int initial){
    auto& w=*world;
    auto& power=w.areas.at("stage").at("PL_POWER");
    if(!w.tick&&initial>=100&&initial<=400)power=w.integer(initial);
    return int(power.as_real());
}
#endif
BSM_PUBLIC const char* BRBSM_Open(const char* bytes,int length){
    return checked([&]{
        if(!bytes||length<=0||world)throw std::runtime_error("invalid BSM pack state");
        data=std::make_unique<Pack>(string(bytes,length));
    });
}
BSM_PUBLIC const char* BRBSM_Start(const char* path,int rank,int craft,int nativePlayer,unsigned int seed,int lives,int bombs,int sequence){
    return checked([&]{
        if(!data||!path)throw std::runtime_error("BSM pack not loaded");
        world.reset();
        if(data->programs.size()>12)data->programs.clear();
        world=std::make_unique<World>(*data,seed);
        world->life=lives;world->stock=bombs;previousGraze=0;
        world->begin(path,rank,craft,nativePlayer!=0,sequence!=0);
        update();
    });
}
BSM_PUBLIC const char* BRBSM_Step(int keys,int safe,int position,double x,double y){
    return checked([&]{
        if(!world)throw std::runtime_error("BSM stopped");
        auto& w=*world;
        if(position){w.px=x+(w.pack.hsob?32:0);w.py=y+(w.pack.hsob?16:0);keys&=~15;}
        if(!w.pl){w.hitRadius=0;w.grazeRadius=0;}
        auto requestSpell=[&]{
            if(w.pack.scriptedPlayer()){
                if(w.find(w.spellManager))return false;
                w.spellManager=w.create(Obj::Sprite,w.pl).id;
            }
            if(w.scripts.at(w.pl)->notify(EV_REQUEST_SPELL).as_boolean()){
                w.hitFrames=0;
                ++w.bombs;
                return true;
            }
            if(auto* manager=w.find(w.spellManager))manager->removed=true;
            return false;
        };
        if(w.pl&&!w.forbidSpell&&(keys&64)&&!(w.keys&64)&&(w.stock>0||w.pack.hsob)&&!w.down)
            requestSpell();
        w.step(keys);
#ifdef BR_PH3SX
        safe=safe||w.invincible>0;
#endif
        if(w.pl){
            auto& player=*w.scripts.at(w.pl);
#ifdef BR_PH3SX
            if(!w.grazedIds.empty()){
                const V args[]={w.integer(w.grazedIds.size()),w.array(w.grazedIds)};
                player.dispatch(EV_GRAZE,args,2);
                if(w.item)w.scripts.at(w.item)->dispatch(EV_GRAZE,args,2);
            }
#else
            if(w.graze!=previousGraze)player.notify(EV_GRAZE);
#endif
            previousGraze=w.graze;
            if(w.down){
                if(--w.down==0){
                    w.px=w.pack.hsob?224:192;w.py=w.pack.hsob?432:384;
                    player.notify(EV_PLAYER_REBIRTH);
                }
            }else if(w.hitFrames||(w.hit&&!safe&&w.hitRadius>0)){
                if(!w.hitFrames){
                    w.hitFrames=w.pack.scriptedPlayer()?std::max(0,w.rebirth):0;
                    player.notify(EV_HIT);
                    if(w.requestSpell){
                        w.requestSpell=false;
                        if(requestSpell()){update();return;}
                    }
                    if(w.hitFrames){update();return;}
                }else if(--w.hitFrames>0){update();return;}
                player.notify(EV_PLAYER_SHOOTDOWN);
                ++w.hits;--w.life;w.down=w.downFrames;
                if(w.last)w.timer=1;
            }
        }
        update();
    });
}
BSM_PUBLIC const BRBSM_State* BRBSM_Read(){return &state;}
BSM_PUBLIC const BRBSM_Enemy* BRBSM_Targets(int* n){*n=int(enemies.size());return enemies.data();}
BSM_PUBLIC const BRBSM_Draw* BRBSM_Render(int* n){
    if(world)render();else draws.clear();
    if(world&&world->pack.hsob){
        for(auto& cmd:draws)for(auto& v:cmd.vertices){v.x-=32;v.y-=16;}
    }
    *n=int(draws.size());return draws.data();
}
BSM_PUBLIC const char* BRBSM_Sound(int i){
    if(!world||i<0||i>=int(world->sounds.size()))return nullptr;
    auto& file=world->sounds[i];
    return world->pack.assets.count(file)?file.c_str():nullptr;
}
BSM_PUBLIC void BRBSM_Hit(int id,double damage){
    if(!world||damage<=0)return;
    auto o=world->find(id);
    if(o&&o->enemy()&&o->toShot.r>0)o->life=std::max(0.,o->life-damage*o->rate/100);
}
BSM_PUBLIC void BRBSM_Cancel(double x,double y,double r){
    if(!world)return;
    if(world->pack.hsob){x+=32;y+=16;}
    for(auto& [id,o]:world->objects)if(o.bullet()&&!o.friendly&&!o.resist&&hypot(x-o.x,y-o.y)<=r)o.removed=true;
}
BSM_PUBLIC void BRBSM_Modifier(BRBSM_Move callback){if(world)world->modifier=callback;}
BSM_PUBLIC void BRBSM_Stop(){world.reset();draws.clear();enemies.clear();}
