// 独立重放游戏提交给原生PMD边界的装载/INT60/纳秒轨迹，核对实际队列前PCM。
#include "pmd_resident.hpp"
#include <fstream>
#include <iostream>
#include <iterator>
#include <sstream>
namespace p=th04::portable::pmd;namespace s=th04::portable::sound;
int main(int argc,char**argv){try{s::ResidentPmd resident({});std::ifstream trace(argv[1]);std::ofstream output(argv[2],std::ios::binary);if(!trace||!output)throw std::runtime_error("trace/output open");std::string line;while(std::getline(trace,line)){std::istringstream row(line);char op;unsigned long long value;row>>op>>value;if(op=='L'){std::string path;row>>path;std::ifstream file(path,std::ios::binary);if(!file)throw std::runtime_error(path);p::Bytes data(std::istreambuf_iterator<char>(file),{});if(!value)resident.command(0x100);resident.consume({s::Kind::open,0,0,"trace"},[&](const std::string&){return std::optional<p::Bytes>(data);});resident.command(value?0xb00:0x600);resident.consume({s::Kind::read,0x5000},{});resident.consume({s::Kind::close},{});}else if(op=='C')resident.command(value);else if(op=='A'){auto pcm=resident.advance(value);output.write(reinterpret_cast<const char*>(pcm.data()),pcm.size()*sizeof(p::StereoSample));}else throw std::runtime_error("unknown trace operation");}return 0;}catch(const std::exception& e){std::cerr<<e.what()<<std::endl;return 1;}}
