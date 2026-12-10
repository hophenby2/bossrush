// 仅离线核对原PMD的音高入口；不进入产品，不改变正式类可见性。
#include "pmd_musical_lfo.hpp"
#include "pmd_rhythm.hpp"
#define private public
#include "pmd_musical_fm.hpp"
#undef private
#include <iostream>
namespace p=th04::portable::pmd;
int main(){p::MusicalFm music;for(unsigned type=0;type<2;++type)for(unsigned flags:{0u,1u,16u,17u})for(unsigned note=0;note<256;++note){if(type){auto& s=music.ssg_.parts_[0];s.frequency=0x6391;s.note=42;s.flags=flags;music.ssg_.frequency(0,note);std::cout<<s.frequency<<' '<<unsigned(s.note)<<'\n';}else{auto& s=music.parts_[0];s.frequency=0x6391;s.note=42;s.flags=flags;music.frequency(0,note);std::cout<<s.frequency<<' '<<unsigned(s.note)<<'\n';}}}
