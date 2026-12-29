    switch(k){
        case ObjSound_SetVolumeRate:if(auto o=w.find(i))o->gain=std::clamp(y*.01,0.,1.);return V();
        case ObjSound_SetPanRate:if(auto o=w.find(i))o->pan=std::clamp(y*.01,-1.,1.);return V();
        case ObjSound_Play:{
            auto o=w.find(i);
            if(o&&w.pack.assets.count(o->texture)){
                // Multiple bullets can request the same sound object during a single tick.
                auto it=std::find(w.sounds.begin(),w.sounds.end(),o->texture);
                if(it==w.sounds.end()){
                    w.sounds.push_back(o->texture);
                    w.soundMix.emplace_back(o->gain,o->pan);
                }else{
                    auto& mix=w.soundMix[it-w.sounds.begin()];
                    if(o->gain>mix.first)mix={float(o->gain),float(o->pan)};
                }
            }
            return V();
        }
        case ObjRender_SetColor:
            if(count==2){
                if(auto o=w.find(i)){
                    uint32_t rgb=uint32_t(a[1].as_int());
                    o->red=(rgb>>16)&255;o->green=(rgb>>8)&255;o->blue=rgb&255;
                }
                return V();
            }
            break;
        case ColorARGBToHex:{
            if(count==1&&a[0].length_as_array()!=4)return w.integer(0);
            uint32_t color=0;
            for(int p=0;p<4;++p){
                const auto& component=count==1?a[0][p]:a[p];
                color=(color<<8)|std::clamp(indexOf(component.as_real()),0,255);
            }
            return w.integer(int32_t(color));
        }
        case GetShotDataInfoA1:{
            auto& shots=w.pack.shots[j==TARGET_PLAYER?1:0];
            auto found=shots.find(i);bool has=found!=shots.end();
            auto what=indexOf(n(2));if(what==INFO_EXISTS)return flag(has);
            if(what==INFO_RECT){
                Rect r=has?found->second.src:Rect{};
                return w.array({num(r.l),num(r.t),num(r.r),num(r.b)});
            }
            if(what==INFO_IS_FIXED_ANGLE)return flag(has&&found->second.fixed);
            return num(has?found->second.hit.r:0);
        }
        case ObjRender_GetAngleY:{auto o=w.find(i);return num(o?o->ry:0);}
        case ObjRender_GetBlendType:{auto o=w.find(i);return w.integer(o?o->blend:BLEND_ALPHA);}
        case ObjShot_SetIntersectionCircleA2:if(auto o=w.find(i))o->radius=n(3);return V();
        case ObjShot_SetEraseShot:if(auto o=w.find(i))o->change=b(1);return V();
        case ObjShot_ToItem:if(auto o=w.find(i))o->removed=true;return V();
        case ObjEnemy_AddLifeEx:if(auto o=w.find(i))o->life+=y;return V();
        case dottheta:return num(angle(n(2)-x,n(3)-y));
        case Interpolate_Overshoot:case Interpolate_Modulate:{
            double pi=k==Interpolate_Overshoot?180*rad:360*rad,t=n(3);
            return num(x+(t+std::sin(pi*t)*n(2)/pi)*(y-x));
        }
        case CreateShotOA1:{
            auto parent=w.find(i);if(!parent)return w.integer(-1);
            auto& o=w.create(Obj::Bullet,id);o.x=parent->x;o.y=parent->y;o.priority=w.priorityShot;
            o.friendly=id==w.pl;o.motion.speed=y;o.motion.dir=n(2);o.graphic=indexOf(n(3));o.delay=indexOf(n(4));
            if(!o.friendly)++w.shots;
            return w.integer(o.id);
        }
        case Obj_GetType:{
            auto o=w.find(i);if(!o)return w.integer(-1);
            return w.integer(o->bullet()?OBJ_SHOT:o->kind==Obj::Boss?OBJ_ENEMY_BOSS:OBJ_PRIMITIVE_2D);
        }
        case GetEventArgument:
            if(!eventArgs.empty())return i>=0&&size_t(i)<eventArgs.size()?eventArgs[i]:V();
            return i==1?argument2:i==0?argument:V();
        case NotifyEvent:
            if(j==1000300)return w.integer(0); // BGM position is only used by stage-practice logging.
            if(j==1000040&&w.road&&!w.sequence&&w.scripts.count(i)&&
               w.scripts.at(i)->file.find("mid0_")==string::npos&&w.scripts.at(i)->file.find("plural")!=string::npos){w.done=true;return V();}
            if(w.scripts.count(i)&&!w.scripts.at(i)->closed)return w.scripts.at(i)->dispatch(j,a+2,count-2);
            return V();
        case ObjEnemyBossScene_Add:
            if(text(2).find("Dialogue")!=string::npos)return V();
            break;
        case RaiseError:throw std::runtime_error(text(0));
        case GetScriptStatus:return w.integer(w.scripts.count(i)&&!w.scripts.at(i)->closed?
            (w.scripts.at(i)->started?STATUS_RUNNING:0):-1);
        case GetMainStgScriptPath:return str(w.file);
        case NotifyEventOwn:return dispatch(i,a+1,count-1);
        case GetCommonData:return get(w.areas[""],text(0),count>1?a[1]:V());
        case SetCommonData:w.areas[""][text(0)]=a[1];return V();
        case DeleteAreaCommonData:w.areas[text(0)].erase(text(1));return V();
        case LoadAreaCommonDataValuePointer:{
            auto field=std::make_pair(text(0),text(1));
            w.areas[field.first].try_emplace(field.second,count>2?a[2]:V());
            w.refs.push_back(field);return w.integer(w.refs.size()-1);
        }
        case SetCommonDataPtr:case GetCommonDataPtr:{
            if(i<0||size_t(i)>=w.refs.size())return count>1?a[1]:V();
            auto& f=w.refs[i];auto& v=w.areas[f.first][f.second];
            if(k==SetCommonDataPtr){
                // The player's option task can run before TResourceCheck caps item pickups.
                v=f.first=="stage"&&f.second=="PL_POWER"&&y>400?w.integer(400):a[1];
            }
            return v;
        }
        case IsPixelShaderSupported:return flag(false);
        case prand:return num(x+(y-x)*w.effectRng()/double(w.effectRng.max()));
        case prand_int:case rand_int:{
            std::uniform_int_distribution<int> distribution(std::min(i,j),std::max(i,j));
            return w.integer(distribution(k==rand_int?w.rng:w.effectRng));
        }
        case sincos:return w.array({num(sn(x)),num(cs(x))});
        case rsin:return num(std::sin(x));
        case rcos:return num(std::cos(x));
        case tan:return num(std::tan(x*rad));
        case sqrt:return num(std::sqrt(x));
        case exp:return num(std::exp(x));
        case log2:return num(std::log2(x));
        case gamma:return num(std::tgamma(x));
        case clamp:return num(std::max(y,std::min(x,n(2))));
        case NormalizeAngle:return num(std::remainder(x,360.));
        case AngularDistance:return num(std::remainder(y-x,360.));
        case distance:case distancesq:{
            double dx=n(2)-x,dy=n(3)-y;return num(k==distance?hypot(dx,dy):dx*dx+dy*dy);
        }
        case Interpolate_Linear:case Interpolate_Smooth:case Interpolate_Smoother:
        case Interpolate_Accelerate:case Interpolate_Decelerate:{
            double t=n(2);
            if(k==Interpolate_Smooth)t=t*t*(3-2*t);
            if(k==Interpolate_Smoother)t=t*t*t*(t*(6*t-15)+10);
            if(k==Interpolate_Accelerate)t*=t;
            if(k==Interpolate_Decelerate)t=t*(2-t);
            return num(x+(y-x)*t);
        }
        case Interpolate_QuadraticBezier:{
            double t=n(3),q=1-t;return num(q*q*x+2*q*t*y+t*t*n(2));
        }
        case Interpolate_CubicBezier:{
            double t=n(4),q=1-t;return num(q*q*q*x+3*q*q*t*y+3*q*t*t*n(2)+t*t*t*n(3));
        }
        case GetObjectDeltaAngle:case GetObjectDistanceSq:{
            auto m=w.find(i),o=w.find(j);if(!m||!o)return num(0);
            double dx=o->x-m->x,dy=o->y-m->y;
            return num(k==GetObjectDeltaAngle?angle(dx,dy):dx*dx+dy*dy);
        }
        case GetPlayerInvincibilityFrame:return w.integer(w.invincible);
        case SetPlayerInvincibilityFrame:w.invincible=i;return V();
        case GetPlayerDownStateFrame:return w.integer(w.downFrames);
        case GetPlayerAutoItemCollectLine:return num(w.collectLine);
        case SetPlayerAutoItemCollectLine:w.collectLine=i;return V();
        case GetPlayerItemScope:return w.integer(w.scope);
        case SetPlayerItemScope:w.scope=i;return V();
        case CreatePlayerShotA1:{
            auto& o=w.create(Obj::Bullet,id);
            o.friendly=true;o.priority=w.priorityShot;o.x=x;o.y=y;
            o.motion.speed=n(2);o.motion.dir=n(3);o.damage=n(4);
            o.penetration=indexOf(n(5));o.graphic=indexOf(n(6));
            return w.integer(o.id);
        }
        case Obj_SetValueI:case Obj_GetValueI:case Obj_GetValueDI:case Obj_GetValue:{
            auto o=w.find(i);
            string key=k==Obj_GetValue?text(1):std::to_string(j);
            if(o&&k==Obj_SetValueI)o->values[key]=a[2];
            V fallback=count>2?a[2]:V();return o?get(o->values,key,fallback):fallback;
        }
        case ObjShot_SetDelay:if(auto o=w.find(i))o->delay=j;return V();
        case ObjShot_GetIntersectionEnable:{auto o=w.find(i);return flag(o&&o->enabled);}
        case ObjRender_GetColor:{
            auto o=w.find(i);return w.array({num(o?o->red:0),num(o?o->green:0),num(o?o->blue:0)});
        }
        default:break;
    }
