#include "runtime.hpp"
#include <functional>

namespace bsm {
string path(string s) {
    vector<string> parts;
    for(char& c:s) {
        if(c=='\\') c='/';
        if(c>='A'&&c<='Z') c+='a'-'A';
    }
    std::istringstream in(s);
    string part;
    while(std::getline(in,part,'/')) {
        if(part.empty()||part==".") continue;
        if(part=="..") {
            if(parts.empty()) throw std::runtime_error("path outside BSM archive: "+s);
            parts.pop_back();
        } else parts.push_back(part);
    }
#ifdef BR_PH3SX
    if(!parts.empty()&&parts.front()=="script")parts.erase(parts.begin());
#endif
    s.clear();
    for(auto& p:parts) {if(!s.empty())s+='/'; s+=p;}
    return s;
}
static std::istream& operator>>(std::istream& input,Rect& r) {return input>>r.l>>r.t>>r.r>>r.b;}
Pack::Pack(string blob) {
    std::istringstream input(blob);
    string name,line;
    while(std::getline(input,name,'\t')) {
        size_t size=0;
        if(!(input>>size)||input.get()!='\n'||size>blob.size()) throw std::runtime_error("invalid BSM pack");
        auto& s=files[name];
        s.resize(size);
        if(!input.read(s.data(),size)) throw std::runtime_error("short BSM pack");
    }
    hsob=files.count("hsob")&&files.at("hsob")=="1.12";
    std::istringstream list(files.at("assets"));
    while(std::getline(list,line))assets.insert(line);
    spMedia=files.count("sp")&&assets.count("img/bullet/shots.png");
    std::istringstream sizesIn(files.at("sizes"));
    int width,height;
    while(sizesIn>>width>>height){
        sizesIn.get();std::getline(sizesIn,name);sizes[name]={width,height};
    }
    std::istringstream definitions(files.at("shots"));
    while(std::getline(definitions,line)) {
        std::istringstream row(line);
        int player,id,time;
        Shot shot;
        if(!(row>>player>>id>>shot.image>>shot.src>>shot.delay>>shot.hit.r>>shot.hit.x>>shot.hit.y
             >>shot.alpha>>shot.add>>shot.fixed>>shot.spin)) throw std::runtime_error("Bad shot "+line);
        Rect rect;
        while(row>>time>>rect)shot.animation.emplace_back(time,rect);
        if(player<0||player>(spMedia?2:1))throw std::runtime_error("invalid ShotData group");
        shots[player][id]=shot;
    }
}
string Program::location(int line) const {
    auto it=locations.upper_bound(line);
    if(it==locations.begin()) return "?";
    return std::prev(it)->second;
}
#ifdef BR_PH3SX
static std::vector<function> bindings={
#define SX_CONST(k)
#define SX_FUNC(k,n) {#k,[](script_machine* m,int count,const V* args){return static_cast<Script*>(m->data)->api(k,count,args);},n},
#include "sx/functions.inc"
#undef SX_CONST
#undef SX_FUNC
};
static int sxConstant(Api k){
    switch(k){
        case ID_INVALID:return -1;
        case NO_CHANGE:return -16777216;
        case EV_USER:return 1000000;
        default:return int(k);
    }
}
static std::vector<constant> constants={
#define SX_CONST(k) {#k,sxConstant(k)},
#define SX_FUNC(k,n)
#include "sx/functions.inc"
#undef SX_CONST
#undef SX_FUNC
};
#else
static const function bindings[]={
#define PH3_CONST(k) PH3_FUNC(k,0)
#define PH3_FUNC(k,n) {#k,[](script_machine* m,int count,const V* args){return static_cast<Script*>(m->data)->api(k,count,args);},n},
#include "bindings.inc"
#include "hsob.inc"
#undef PH3_CONST
#undef PH3_FUNC
};
#endif
Program& Pack::compile(const string& file) {
    auto& p=programs[file];
    if(p.code&&!p.code->get_error())return p;
    std::set<string> included;
    string source;
    int line=1;
    std::function<void(string)> append=[&](string name){
        if(!included.insert(name).second)return;
        if(!files.count(name))throw std::runtime_error("missing DNH "+name);
        std::istringstream in(files.at(name));
        string s;
        while(std::getline(in,s)){
            if(s.find("#include")==0) {
                auto start=s.find('"')+1;
                append(path(directory(name)+s.substr(start,s.rfind('"')-start)));
            } else if(!s.empty()&&s.front()!='#'){
                if(p.locations.empty()||p.locations.rbegin()->second!=name)p.locations[line]=name;
                source+=s+'\n'; ++line;
            }
        }
    };
    append(file);
#ifdef BR_PH3SX
    p.code=std::make_unique<script_engine>(to_wide(source),&bindings,&constants);
#else
    p.code=std::make_unique<script_engine>(&types,source,int(std::size(bindings)),bindings);
#endif
    if(p.code->get_error()) {
        int at=p.code->get_error_line();
        std::istringstream in(source);
        string text;
        for(int i=1;i<=at;++i)std::getline(in,text);
        throw std::runtime_error(p.location(at)+" "+std::to_string(at)+" "+text+" "+to_mbcs(p.code->get_error_message()));
    }
    return p;
}
void Script::call(const string& entry) {
    if(closed)return;
    try{
        if(entry.empty()) vm.run(); else vm.call(entry);
    }catch(const std::exception& e){
        throw std::runtime_error(file+" "+program.location(vm.get_error_line())+" "+std::to_string(vm.get_error_line())+" "+e.what());
    }
    if(vm.get_error())throw std::runtime_error(file+" "+program.location(vm.get_error_line())+" "+
        std::to_string(vm.get_error_line())+" "+to_mbcs(vm.get_error_message()));
}
void Script::start() {
    if(started)return;
    started=true;
    call("");call("Loading");call("Initialize");
}
#ifdef BR_PH3SX
V Script::dispatch(int evt,const V* values,int count) {
    // NotifyEvent accepts an arbitrary argument list. Nested events can reuse the same VM.
    vector<V> previous(values,values+count);
    eventArgs.swap(previous);
    V answer=notify(evt,count?eventArgs[0]:V());
    eventArgs.swap(previous);
    return answer;
}
#endif
V Script::notify(int evt,const V& arg) {
    int old=event;
    V previous=argument;
    event=evt;argument=arg;
    call("Event");
    event=old;argument=previous;
    return result;
}
Script& World::load(const string& fname) {
    const string name=path(fname);
    int id=++serial;
    auto& ptr=scripts[id];
    ptr=std::make_unique<Script>(*this,id,name,pack.compile(name));
    return *ptr;
}
}
