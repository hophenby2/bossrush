#include "runtime.hpp"
#include <cstdio>
#include <climits>

namespace bsm {
// Coercion to an API index is separate from the real-valued DNH arguments.
// Some scripts use a non-finite temporary scale while an effect is hidden.
static int indexOf(double v) {return v>=INT_MIN&&v<=INT_MAX?int(v):INT_MIN;}
const char* playerNames[]={"ReimuA","ReimuB","MarisaA","MarisaB","SanaeA","SanaeB"};

V Script::api(Api k,int count,const V* a) {
    auto num=[&](double x){return w.number(x);};
    auto flag=[&](bool x){return w.boolean(x);};
    auto str=[&](const string& s){return w.str(s);};
    auto n=[&](int i)->double{return i<count?a[i].as_real():0;};
    auto b=[&](int i){return a[i].as_boolean();};
    auto text=[&](int i){return to_mbcs(a[i].as_string());};
    auto get=[&](const Values& v,const string& key,const V& def){auto it=v.find(key);return it==v.end()?def:it->second;};
    if(k<AddGraze||(k>=ALIGNMENT_CENTER&&k<=VK_USER2)) {
        switch(k) {
            case ID_INVALID:return num(-1);
            case NO_CHANGE:return num(-16777216);
            case EV_USER_SYSTEM:return num(2000000);
            case EV_USER_STAGE:return num(3000000);
            case EV_USER_PLAYER:return num(4000000);
            case EV_USER_PACKAGE:return num(5000000);
            default:return num(k);
        }
    }
    double x=n(0),y=n(1);
    int i=indexOf(x),j=indexOf(y);
#ifdef BR_PH3SX
#include "sx/api.inc"
#endif
    switch(k) {
        case sin:return num(sn(x));
        case cos:return num(cs(x));
        case atan:return num(std::atan(x)/rad);
        case atan2:return num(std::atan2(x,y)/rad);
        case log:return num(std::log(x));
        case log10:return num(std::log10(x));
        case min:return num(std::min(x,y));
        case max:return num(std::max(x,y));
        case rand:return num(x+(y-x)*w.rng()/double(w.rng.max()));
        case atoi:case ator:return num(std::atof(text(0).c_str()));
        case IntToString:return str(std::to_string(i));
        case ToString:case vtos:return str(text(count-1));
        case rtos:{
            char out[128];
            std::snprintf(out,sizeof out,"%.*f",std::clamp(i,0,12),y);
            return str(out);
        }
        case SplitString:{
            string s=text(0),sep=text(1);
            vector<V> v;
            size_t start=0;
            while(!sep.empty()){
                auto at=s.find(sep,start);
                if(at==string::npos)break;
                v.push_back(str(s.substr(start,at-start)));
                start=at+sep.size();
            }
            v.push_back(str(s.substr(start)));
            return w.array(v);
        }
        case GetCurrentScriptDirectory:return str(directory(program.location(vm.get_current_line())));
        case GetTextureWidth:case GetTextureHeight:{
            auto found=w.pack.sizes.find(path(text(0)));
            if(found==w.pack.sizes.end())return num(0);
            return num(k==GetTextureWidth?found->second.first:found->second.second);
        }
        case GetModuleDirectory:return str("");
        case GetKeyState:return num(KEY_FREE);
        case itoa:return str(std::to_string(i));
        case acos:return num(std::acos(x)/rad);
        case CreateRenderTarget:return flag(true);
        case ObjFile_Open:case ObjFile_OpenNW:return flag(false);
        case GetStgFrameLeft:return num(w.frameLeft);
        case GetStgFrameTop:return num(w.frameTop);
        case GetStgFrameWidth:return num(w.frameWidth);
        case GetStgFrameHeight:return num(w.frameHeight);
        case GetScreenWidth:return num(640);
        case GetScreenHeight:return num(480);
        case Get2DCameraX:return num(192);
        case Get2DCameraY:return num(224);
        case GetStgFrameRenderPriorityMaxI:return num(79);
        case GetShotRenderPriorityI:return num(w.priorityShot);
        case GetItemRenderPriorityI:return num(w.priorityItem);
        case SetShotRenderPriorityI:w.priorityShot=i;break;
        case SetItemRenderPriorityI:w.priorityItem=i;break;
        case GetReservedRenderTargetName:return str("render_target_"+std::to_string(i));
        case GetTransitionRenderTargetName:return str("transition");
        case GetCurrentFps:return num(60);
        case GetPackageTime:case GetStageTime:return num(w.tick*1000/60);
        case GetOwnScriptID:return num(id);
        case GetEventType:return num(event);
        case GetEventArgument:return i==1?argument2:argument;
        case GetScriptArgumentCount:return num(args.size());
        case GetScriptArgument:return args[i];
        case SetScriptArgument:if(w.scripts.count(i))w.scripts.at(i)->args[j]=a[2];break;
        case GetScriptResult:return w.scripts.count(i)?w.scripts.at(i)->result:V();
        case SetScriptResult:result=a[0];break;
        case IsReplay:return flag(false);
        case IsCommonDataAreaExists:return flag(w.areas.count(text(0)));
        case CreateCommonDataArea:w.areas.try_emplace(text(0));break;
        case ClearAreaCommonData:w.areas[text(0)].clear();break;
        case SetAreaCommonData:{
            auto area=text(0),name=text(1);
            w.areas[area][name]=a[2];
#ifdef BR_PH3SX
            if(area=="title"&&name=="MUSIC_ID")w.music=indexOf(n(2));
#endif
            if(area=="Title"&&(name=="Music_ID"||(w.pack.hsob&&name=="Music_ID2")))w.music=int(n(2));
            break;
        }
        case GetAreaCommonData:return get(w.areas[text(0)],text(1),a[2]);
        case GetPlayerReplayName:return str(w.pack.hsob?string("HSOB_PL0")+char('1'+w.player):string(playerNames[w.player]));
        case SetPlayerClip:if(w.pack.scriptedPlayer()&&x<=n(2)&&y<=n(3))w.playerClip={x,y,n(2),n(3)};break;
        case CallSpell:w.requestSpell=true;break;
        case GetPlayerScriptID:return num(w.pl);
        case GetPlayerObjectID:return num(1);
        case GetPlayerX:return num(w.px);
        case GetPlayerY:return num(w.py);
        case GetPlayerLife:return num(w.life);
        case SetPlayerLife:w.life=i;break;
        case GetPlayerSpell:return num(w.stock);
        case SetPlayerSpell:w.stock=i;break;
        case SetPlayerSpeed:w.fast=x;w.slow=y;break;
        case GetPlayerState:return num(w.down?STATE_DOWN:w.hitFrames?STATE_HIT:STATE_NORMAL);
        case SetPlayerDownStateFrame:w.downFrames=i;break;
        case SetPlayerRebirthFrame:w.rebirth=i;break;
        case GetPlayerRebirthFrame:return num(w.rebirth);
        case ObjPlayer_AddIntersectionCircleA1:w.hitRadius=n(3);w.grazeRadius=n(4);break;
        case ObjPlayer_AddIntersectionCircleA2:w.grazeRadius=n(3);break;
        case ObjPlayer_ClearIntersection:w.hitRadius=w.grazeRadius=0;break;
        case GetVirtualKeyState:{
            if(i==VK_OK&&w.sequence&&w.original<0)return num(w.tick%6==0?KEY_PUSH:KEY_FREE);
            int mask=i==VK_USER1?128:i==VK_USER2?256:i==VK_SHOT?16:i==VK_SLOWMOVE?32:i==VK_UP?1:i==VK_DOWN?2:i==VK_LEFT?4:i==VK_RIGHT?8:0;
            return num(w.keys&mask?(w.previous&mask?KEY_HOLD:KEY_PUSH):w.pack.scriptedPlayer()&&(w.previous&mask)?KEY_PULL:KEY_FREE);
        }
        case CollectAllItems:
            for(auto& [id,o]:w.objects)if(o.kind==Obj::Item)o.values["AUTO"]=flag(true);
            break;
        case GetScore:return num(w.score);
        case AddScore:w.score+=x;break;
        case GetGraze:return num(w.graze);
        case AddGraze:w.graze+=i;break;
        case SetForbidPlayerShot:w.forbidShot=b(0);break;
        case SetForbidPlayerSpell:w.forbidSpell=b(0);break;
        case IsPermitPlayerShot:return flag(!w.down&&!w.forbidShot);
        case IsPermitPlayerSpell:return flag(!w.down&&!w.forbidSpell);
        case GetSpellManageObject:return num(w.spellManager);
        case IsPlayerSpellActive:return flag(w.find(w.spellManager)!=nullptr);
        case GetEnemyBossObjectID:{
            vector<V> ids;
            for(int id:w.enemyIds)if(auto o=w.find(id);o&&o->kind==Obj::Boss&&o->active)ids.push_back(num(id));
            return w.array(ids);
        }
        case GetEnemyBossSceneObjectID:return num(w.scene);
        case GetAngleToPlayer:if(auto o=w.find(i))return num(angle(w.px-o->x,w.py-o->y));return num(0);
        case GetObjectDistance:{
            auto o=w.find(i),p=w.find(j);
            return num(o&&p?hypot(o->x-p->x,o->y-p->y):0);
        }
        case GetAllEnemyID:case GetIntersectionRegistedEnemyID:case GetEnemyIntersectionPosition:{
            vector<V> ids;
            vector<std::pair<double,Circle>> points;
            for(int key:w.enemyIds){
                auto& o=w.objects.at(key);
                if(o.removed||!o.active)continue;
                if(k!=GetEnemyIntersectionPosition){if(k==GetAllEnemyID||o.toShot.r>0)ids.push_back(num(key));}
                else if(o.toShot.r>0){
                    auto c=o.toShot;
                    points.emplace_back(hypot(c.x-x,c.y-y),c);
                }
            }
            std::stable_sort(points.begin(),points.end(),[](auto& a,auto& b){return a.first<b.first;});
#ifdef BR_PH3SX
            if(points.empty())return V(w.pack.types.get_array_type(w.pack.types.get_float_array_type()),std::wstring());
#endif
            for(auto& point:points){
                if(int(ids.size())>=n(2))break;
                ids.push_back(w.array({num(int(point.second.x)),num(int(point.second.y))}));
            }
            return w.array(ids);
        }
        case LoadScript:case LoadScriptInThread:return num(w.load(text(0)).id);
        case CloseScript:if(w.scripts.count(i))w.scripts[i]->closed=true;break;
        case StartScript:if(w.scripts.count(i))w.scripts[i]->start();break;
        case IsCloseScript:return flag(!w.scripts.count(i)||w.scripts[i]->closed);
        case NotifyEvent:if(w.scripts.count(i))return w.scripts.at(i)->notify(j,a[2]);break;
        case NotifyEventAll:w.broadcast(i,a[1]);break;
        case ObjEnemyBossScene_Create:return num(w.create(Obj::Scene,id).id);
        case ObjEnemyBossScene_Add:w.groups[i].push_back(path(text(2)));break;
        case ObjEnemyBossScene_Regist:if(w.sequence)w.pendingGroups.push_back(i);else w.scene=i;break;
        case ObjEnemyBossScene_StartSpell:w.spell=true;break;
        case ObjEnemyBossScene_SetSpellTimer:w.timer=j;break;
        case ObjEnemyBossScene_GetInfo:{
            auto o=w.find(w.boss);
            switch(j){
                case INFO_LIFE:case INFO_CURRENT_LIFE:case INFO_ACTIVE_STEP_TOTAL_LIFE:return num(o?o->life:0);
                case INFO_CURRENT_LIFE_MAX:case INFO_ACTIVE_STEP_TOTAL_MAX_LIFE:return num(w.hp);
                case INFO_ACTIVE_STEP_LIFE_RATE_LIST:return w.array({num(1)});
                case INFO_ORGTIMERF:return num(w.original);
                case INFO_TIMERF:return num(w.timer);
                case INFO_TIMER:return num(w.timer/60);
                case INFO_IS_LAST_STEP:return flag(!w.sequence||w.groupIndex>=w.groups[w.scene].size());
                case INFO_IS_LAST_SPELL:return flag(w.last);
                case INFO_IS_DURABLE_SPELL:return flag(w.durable);
                case INFO_IS_SPELL:return flag(w.spell);
                case INFO_PLAYER_SHOOTDOWN_COUNT:return num(w.hits);
                case INFO_PLAYER_SPELL_COUNT:return num(w.bombs);
                default:return num(0);
            }
        }
        case ObjEnemy_Create:{
            auto& o=w.create(i==OBJ_ENEMY_BOSS?Obj::Boss:Obj::Enemy,id);
            if(o.kind==Obj::Boss&&w.boss<0)w.boss=o.id;
#ifdef BR_PH3SX
            if(o.kind==Obj::Boss&&w.hp>0)o.life=w.hp;
#endif
            o.active=false;
            return num(o.id);
        }
        case ObjPrim_Create:case ObjText_Create:case ObjShader_Create:case ObjMesh_Create:
        case ObjSound_Create:case ObjSpell_Create:case CreateItemU1:{
            int type=k==ObjSound_Create?Obj::Sound:k==ObjText_Create?Obj::Text:k==ObjMesh_Create?Obj::Mesh:
                     k==ObjSpell_Create?Obj::Spell:k==CreateItemU1?Obj::Item:Obj::Sprite;
            auto& o=w.create(type,id);
            if(type==Obj::Item){o.x=y;o.y=n(2);o.graphic=i;}
            return num(o.id);
        }
        case GetShotDataInfoA1:{
            auto& shots=w.pack.shots[0];
            return num(shots.count(i)?shots[i].hit.r:0);
        }
        case GetShotIdInCircleA1:case GetShotIdInCircleA2:case DeleteShotInCircle:case DeleteShotAll:{
            vector<V> ids;
            for(auto& [key,o]:w.objects){
                if(!o.bullet()||o.friendly||o.removed)continue;
                if(k==GetShotIdInCircleA1||k==GetShotIdInCircleA2){if(hypot(o.x-x,o.y-y)<=n(2))ids.push_back(num(key));continue;}
                if(i==TYPE_SHOT&&o.resist)continue;
                if(k==DeleteShotInCircle&&hypot(o.x-n(2),o.y-n(3))>n(4))continue;
                if(j==TYPE_FADE)o.fade=30;else o.removed=true;
            }
            return w.array(ids);
        }
        case ObjShot_Create:case CreateShotA1:case CreateShotA2:case CreateShotB1:case CreateShotB2:
        case CreateStraightLaserA1:case CreateLooseLaserA1:case CreateCurveLaserA1:{
            int type=k==CreateStraightLaserA1||k==ObjShot_Create?Obj::Straight:
                     k==CreateCurveLaserA1?Obj::Curve:k==CreateLooseLaserA1?Obj::Loose:Obj::Bullet;
            auto& o=w.create(type,id);
            o.friendly=(id==w.pl);
            o.priority=w.priorityShot;
            if(!o.friendly)++w.shots;
            if(k==ObjShot_Create){o.active=false;return num(o.id);}
            o.x=x;o.y=y;
            o.graphic=int(n(count-2));o.delay=int(n(count-1));
            auto& m=o.motion;
            if(type==Obj::Straight){o.laserAngle=n(2);o.length=n(3);o.width=n(4);o.erase=int(n(5));}
            else{
                m.speed=n(2);m.dir=n(3);
                if(type!=Obj::Bullet){o.length=n(4);o.width=n(5);}
                if(k==CreateShotA2){m.acc=n(4);m.limit=n(5);}
                if(k==CreateShotB1||k==CreateShotB2)m.kind=Motion::XY;
                if(k==CreateShotB2){m.acc=n(4);m.omega=n(5);m.limit=n(6);m.limitY=n(7);}
            }
            return num(o.id);
        }
        case Obj_IsDeleted:return flag(!w.find(i));
        case Obj_GetValueD:{auto o=w.find(i);return o?get(o->values,text(1),a[2]):a[2];}
        default:return objectApi(k,count,a);
    }
    return V();
}

V Script::objectApi(Api k,int count,const V* a) {
    auto num=[&](double x){return w.number(x);};
    auto flag=[&](bool x){return w.boolean(x);};
    auto n=[&](int i)->double{return i<count?a[i].as_real():0;};
    auto text=[&](int i){return to_mbcs(a[i].as_string());};
    auto p=w.find(int(n(0)));
    if(k==SetShotAutoDeleteClip){w.clip={n(0),n(1),n(2),n(3)};return V();}
    if(!p){
        if(k==ObjCol_GetListOfIntersectedEnemyID)return w.array({});
        return num(0);
    }
    auto& o=*p;
    double x=n(1),y=n(2),z=n(3);
    auto polar=[&]()->Motion& {
        if(o.motion.kind!=Motion::Polar)o.motion=Motion();
        return o.motion;
    };
    switch(k) {
        case Obj_Delete:o.removed=true;break;
        case Obj_SetValue:o.values[text(1)]=a[2];break;
        case Obj_IsVisible:return flag(o.visible);
        case Obj_SetVisible:o.visible=a[1].as_boolean();break;
        case Obj_GetRenderPriorityI:return num(o.priority);
        case Obj_SetRenderPriority:o.priority=indexOf(x*100);break;
        case ObjCol_GetIntersectedCount:return num(o.contacts.size());
        case ObjShot_SetSpellFactor:o.spellFactor=a[1].as_boolean();break;
        case ObjShot_SetIntersectionLine:
            o.lineActive=true;o.lineX=x;o.lineY=y;o.lineX2=z;o.lineY2=n(4);o.lineWidth=n(5);break;
        case ObjText_GetTextLengthCU:return num(to_wide(o.text).size());
        case ObjPrim_GetVertexCount:return num(o.vertices.size());
        case ObjPrim_GetVertexPosition:{
            if(x<0||x>=o.vertices.size())return w.array({});
            auto& v=o.vertices[size_t(x)];
            return w.array({num(v.x),num(v.y),num(v.z)});
        }
        case Obj_SetRenderPriorityI:o.priority=int(x);break;
        case ObjEnemy_Regist:case ObjShot_Regist:case ObjSpell_Regist:o.active=true;break;
        case ObjEnemy_SetLife:o.life=x;break;
        case ObjEnemy_AddLife:o.life+=x;break;
        case ObjEnemy_SetDamageRate:o.rate=x;o.bombRate=y;break;
        case ObjEnemy_SetIntersectionCircleToPlayer:o.toPlayer={x,y,z};break;
        case ObjEnemy_SetIntersectionCircleToShot:o.toShot={x,y,z};break;
        case ObjEnemy_GetInfo:return num(x==INFO_SHOT_HIT_COUNT?o.shotHits:x==INFO_DAMAGE_RATE_SHOT?o.rate:x==INFO_DAMAGE_RATE_SPELL?o.bombRate:o.life);
        case ObjMove_GetX:case ObjRender_GetX:return num(o.x);
        case ObjMove_GetY:case ObjRender_GetY:return num(o.y);
        case ObjRender_GetZ:return num(o.z);
        case ObjMove_SetX:case ObjRender_SetX:
            o.x=x;if(o.kind==Obj::Player&&w.pack.scriptedPlayer())w.px=x;break;
        case ObjMove_SetY:case ObjRender_SetY:
            o.y=x;if(o.kind==Obj::Player&&w.pack.scriptedPlayer())w.py=x;break;
        case ObjRender_SetZ:o.z=x;break;
        case ObjMove_SetPosition:case ObjRender_SetPosition:
            o.x=x;o.y=y;o.z=z;
            if(o.kind==Obj::Player&&w.pack.scriptedPlayer()){w.px=x;w.py=y;}
            break;
        case ObjMove_GetSpeed:return num(o.speed());
        case ObjMove_GetAngle:return num(o.direction());
        case ObjMove_SetSpeed:polar().speed=x;break;
        case ObjMove_SetAngle:polar().dir=x;break;
        case ObjMove_SetAngularVelocity:polar().omega=x;break;
        case ObjMove_SetAcceleration:polar().acc=x;break;
        case ObjMove_SetMaxSpeed:polar().limit=x;break;
        case ObjMove_SetDestAtSpeed:case ObjMove_SetDestAtFrame:case ObjMove_SetDestAtWeight:{
            Motion m;
            double d=hypot(x-o.x,y-o.y);
            m.x=x;m.y=y;m.dir=angle(x-o.x,y-o.y);
            m.kind=k==ObjMove_SetDestAtWeight?Motion::Weight:Motion::Line;
            m.weight=z;m.limit=n(4);
            if(k==ObjMove_SetDestAtSpeed){m.speed=z;m.stop=z==0?0:int(d/z);}
            if(k==ObjMove_SetDestAtFrame){m.speed=z==0?0:d/z;m.stop=int(z);}
            o.motion=m;
            break;
        }
        case ObjMove_AddPatternA1:case ObjMove_AddPatternA2:case ObjMove_AddPatternA3:
        case ObjMove_AddPatternA4:case ObjMove_AddPatternB1:case ObjMove_AddPatternB2:case ObjMove_AddPatternB3:{
            Motion m;
            m.speed=y;m.dir=z;m.acc=n(4);m.omega=n(5);m.limit=n(6);
            if(k==ObjMove_AddPatternB1||k==ObjMove_AddPatternB2||k==ObjMove_AddPatternB3){m.kind=Motion::XY;m.limitY=n(7);if(count==9)m.graphic=int(n(8));}
            if(k==ObjMove_AddPatternA3)m.graphic=int(n(7));
            if(k==ObjMove_AddPatternA4){m.relative=int(n(7));m.graphic=int(n(8));}
            if(x<=0)w.activate(o,m);
            else o.patterns.emplace(o.moves+int(x),m);
            break;
        }
        case ObjShot_SetDamage:case ObjSpell_SetDamage:o.damage=x;break;
        case ObjShot_SetGraphic:o.graphic=int(x);break;
        case ObjShot_SetDeleteFrame:o.erase=int(x);break;
        case ObjShot_SetAutoDelete:o.clip=x!=0;break;
        case ObjShot_SetIntersectionEnable:o.enabled=x!=0;break;
        case ObjShot_SetSpellResist:
            o.resist=x!=0;
            o.penetration=o.resist?16777216:std::min(5,o.penetration);
            break;
        case ObjShot_SetItemChange:o.change=x!=0;break;
        case ObjShot_SetPenetration:o.penetration=int(x);o.resist=x==16777216;break;
        case ObjShot_GetPenetration:return num(o.penetration);
        case ObjShot_IsSpellResist:return flag(o.resist);
        case ObjShot_GetImageID:return num(o.graphic);
        case ObjShot_SetIntersectionCircleA1:o.radius=x;break;
        case ObjShot_FadeDelete:if(o.fade<0)o.fade=30;break;
        case ObjCol_IsIntersected:return flag(o.hit);
        case ObjCol_GetListOfIntersectedEnemyID:{
            vector<V> result;
            for(int id:o.contacts)result.push_back(num(id));
            return w.array(result);
        }
        case ObjStLaser_SetAngle:o.laserAngle=x;break;
        case ObjStLaser_GetAngle:return num(o.laserAngle);
        case ObjLaser_GetLength:return num(o.length);
        case ObjLaser_SetLength:o.length=x;break;
        case ObjLaser_SetRenderWidth:o.width=x;break;
        case ObjLaser_SetInvalidLength:o.start=x;o.end=y;break;
        case ObjLaser_SetIntersectionWidth:o.hitWidth=x;break;
        case ObjSpell_SetIntersectionCircle:o.toShot={x,y,z};break;
        case ObjSpell_SetIntersectionLine:o.x=x;o.y=y;o.length=hypot(z-x,n(4)-y);o.laserAngle=angle(z-x,n(4)-y);o.width=n(5);break;
        case ObjPrim_SetTexture:case ObjSound_Load:case ObjMesh_Load:o.texture=path(text(1));break;
        case ObjSound_Play:w.sounds.push_back(o.texture);break;
        case ObjRender_SetScaleX:o.sx=x;break;
        case ObjRender_SetScaleY:o.sy=x;break;
        case ObjRender_SetScaleXYZ:o.sx=x;o.sy=y;o.sz=z;break;
        case ObjRender_GetScaleX:return num(o.sx);
        case ObjRender_GetScaleY:return num(o.sy);
        case ObjRender_GetScaleZ:return num(o.sz);
        case ObjRender_SetAngleX:o.rx=x;break;
        case ObjRender_SetAngleY:o.ry=x;break;
        case ObjRender_SetAngleZ:o.rz=x;break;
        case ObjRender_SetAngleXYZ:o.rx=x;o.ry=y;o.rz=z;break;
        case ObjRender_GetAngleX:return num(o.rx);
        case ObjRender_GetAngleZ:return num(o.rz);
        case ObjRender_SetBlendType:o.blend=int(x);break;
        case ObjRender_SetAlpha:o.alpha=x;break;
        case ObjRender_SetColor:o.red=x;o.green=y;o.blue=z;break;
        case ObjRender_SetColorHSV:{
            auto channel=[&](double a){
                double t=std::fmod(a+x/60+600,6.);
                return z*(1-y/255*std::clamp(std::min(t,4-t),0.,1.));
            };
            o.red=channel(5);o.green=channel(3);o.blue=channel(1);break;
        }
        case ObjSprite2D_SetSourceRect:case ObjSpriteList2D_SetSourceRect:
        case ObjSprite3D_SetSourceRect:case ObjSprite3D_SetSourceDestRect:o.src={x,y,z,n(4)};break;
        case ObjSprite2D_SetDestRect:case ObjSpriteList2D_SetDestRect:case ObjSprite3D_SetDestRect:o.dst={x,y,z,n(4)};break;
        case ObjSprite2D_SetDestCenter:{
            double dx=abs(o.src.r-o.src.l)/2,dy=abs(o.src.b-o.src.t)/2;
            o.dst={-dx,-dy,dx,dy};break;
        }
        case ObjPrim_SetPrimitiveType:o.primitive=int(x);break;
        case ObjPrim_SetVertexCount:if(x>=0&&x<=1000000)o.vertices.resize(size_t(x));break;
        case ObjPrim_SetVertexPosition:case ObjPrim_SetVertexUV:case ObjPrim_SetVertexUVT:
        case ObjPrim_SetVertexColor:case ObjPrim_SetVertexAlpha:{
            if(x<0||x>=o.vertices.size())break;
            auto& v=o.vertices[int(x)];
            if(k==ObjPrim_SetVertexPosition){v.x=y;v.y=z;v.z=n(4);}
            else if(k==ObjPrim_SetVertexColor){v.r=y;v.g=z;v.b=n(4);}
            else if(k==ObjPrim_SetVertexAlpha)v.a=y;
            else{v.u=y;v.v=z;v.normalized=k==ObjPrim_SetVertexUV;}
            break;
        }
        case ObjText_SetFontSize:o.fontSize=int(x);break;
        case ObjText_SetSidePitch:o.pitch=int(x);break;
        case ObjText_SetLinePitch:o.linePitch=int(x);break;
        case ObjText_GetTotalWidth:return num(to_wide(o.text).size()*(o.fontSize+o.pitch));
        case ObjText_GetTotalHeight:return num(o.fontSize+o.linePitch);
        case ObjText_SetText:o.text=text(1);break;
        default:break;
    }
    return V();
}
}
