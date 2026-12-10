// 原PMD资源的独立CPU合成检查；不进入游戏运行包。
#include "pmd_resident.hpp"
#include <fstream>
#include <iostream>
#include <iterator>
namespace s=th04::portable::sound;
namespace p=th04::portable::pmd;
p::Bytes read(const char*path){std::ifstream f(path,std::ios::binary);if(!f)throw std::runtime_error(path);return p::Bytes(std::istreambuf_iterator<char>(f),{});}
int main(int argc,char**argv){try{auto effects=read(argv[3]);for(int i=4;i<argc;++i){s::ResidentPmd pcm({});auto load=[&](p::Bytes bytes,unsigned cmd){pcm.consume({s::Kind::open,0,0,"buffer"},[&](const std::string&){return std::optional<p::Bytes>(bytes);});pcm.command(cmd);pcm.consume({s::Kind::read,0x5000},{});pcm.consume({s::Kind::close},{});};load(effects,0xb00);load(read(argv[i]),0x600);pcm.command(0);uint64_t samples=0,nonzero=0,hash=1469598103934665603ull;for(unsigned frame=0;frame<unsigned(std::stoul(argv[1]));++frame){if(frame%503==0)pcm.command(0xc00|(frame/503)%unsigned(std::stoul(argv[2])));for(auto v:pcm.advance(17723227)){++samples;if(v.left||v.right)++nonzero;hash=(hash^uint16_t(v.left))*1099511628211ull;hash=(hash^uint16_t(v.right))*1099511628211ull;}}std::cout<<argv[i]<<" "<<samples<<" "<<nonzero<<" "<<hash<<std::endl;}}catch(const std::exception&e){std::cerr<<e.what()<<std::endl;return 1;}}
