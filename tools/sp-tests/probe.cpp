#include "bridge.h"
#include <iostream>
#include <fstream>
#include <iterator>
#include <string>
#include <stdexcept>
#include <cstdlib>

void check(const char* error){ if(error)throw std::runtime_error(error); }
int main(int argc,char** argv){
 if(argc<5)return 2;
 std::ifstream input(argv[1],std::ios::binary);
 std::string pack((std::istreambuf_iterator<char>(input)),{});
 bool seq=argc>5;
 try{
  check(BRSP_Open(pack.data(),int(pack.size())));
  check(BRSP_Start(argv[2],std::atoi(argv[3]),std::atoi(argv[4]),1,1,8,3,seq));
  const auto& s=*BRSP_Read();
  unsigned long long draws=0;
  while(!s.done&&s.tick<(seq?160000:50000)){
   check(BRSP_Step(seq?48:0,1,0,0,0));
   if(s.tick%140==1){
    int n=0;BRSP_Render(&n);draws+=n;
   }
  }
  std::cout<<s.tick<<" "<<s.shots<<" "<<s.phases<<" "<<draws<<" "<<s.done<<std::endl;
  BRSP_Stop();
  return s.done&&s.shots>0&&(!seq||s.phases>0)?0:1;
 }catch(const std::exception& e){std::cerr<<BRSP_Read()->tick<<" "<<e.what()<<std::endl;return 2;}
}
