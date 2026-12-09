// 每个地址/偏移由对应原版重建工程的全局映射和结构断言核对。
#if NATIVE_GAME == 8
static bool nativeFrame(NativeFrame&f){
 uintptr_t r=ptr(0x18b8a28);if(!readable(r,0xe0)||at<int>(r+0x10)!=1)return false;
 uintptr_t path=ptr(r+0x14);if(!readable(path,24)||!strstr((char*)path,"th8_01.rpy"))return false;
 f.counter=at<int>(r);f.stage=at<int>(0x160f508+0x3ddc4);f.x=at<float>(0x17d5ef8+0x2b4)-192;f.y=224-at<float>(0x17d5ef8+0x2b8);
 f.state=at<signed char>(0x17d5ef8);f.input=at<unsigned short>(0x164d52c);f.spell=at<int>(0x4ea670+8);f.flags=at<unsigned>(0x4ea670);f.bonus=at<int>(0x4ea670+0x104);f.rng=at<unsigned short>(0x164d520);return true;
}
static const char*nativeSpellName(){return (char*)(0x4ea670+0x14);}
static bool menuState(int&screen,int&state,int&cursor){uintptr_t t=ptr(0x18bde08);if(!readable(t,0x14438))return false;screen=at<int>(t+0x14428);state=at<int>(t+0xc);cursor=at<int>(t);return screen>=0&&screen<=17&&state>=0&&state<=4;}
static bool menuReturned(int screen,int){return screen==7;}
static void menuInput(BYTE*keys,int screen,int state,int,unsigned polls){
 uintptr_t t=ptr(0x18bde08);
 if(screen==0&&state==1)at<int>(t)=4;
 if(polls%24<4&&((screen==0&&state==1)||(screen==7&&state>=1&&state<=3)))keys['Z']=0x80;
}
#elif NATIVE_GAME == 6
static uintptr_t menuPointer(){
 for(uintptr_t n=ptr(0x69d918+0x14),i=0;n&&i<1000;++i,n=ptr(n+0x14)){
  if(!readable(n,32))return 0;if(at<uintptr_t>(n+4)==0x43579f)return ptr(n+0x1c);
 }return 0;
}
static bool nativeFrame(NativeFrame&f){
 uintptr_t r=ptr(0x6d3f18);if(!readable(r,0x74)||at<int>(r+8)!=1)return false;
 uintptr_t path=ptr(r+12);if(!readable(path,24)||!strstr((char*)path,"th6_01.rpy"))return false;
 uintptr_t s=0x4b79c8+0xee5c4;
 f.counter=at<int>(r);f.stage=at<int>(0x69bca0+0x1a34);f.x=at<float>(0x6ca628+0x440)-192;f.y=224-at<float>(0x6ca628+0x444);
 f.state=at<signed char>(0x6ca628+0x9e0);f.input=at<unsigned short>(0x69d904);f.spell=at<int>(s+12);f.flags=(at<int>(s+4)?1u:0u)|(at<int>(s)?4u:0u);f.bonus=at<int>(s+8);f.rng=at<unsigned short>(0x69d8f8);return true;
}
static const char*nativeSpellName(){return "";} // replay 中 CATK 不更新；离线核对 ECL 名称。
static bool menuState(int&screen,int&state,int&cursor){uintptr_t t=menuPointer();if(!readable(t,0x81f8))return false;screen=at<int>(t+0x81f0);state=at<int>(t+0x81f4);cursor=at<int>(t+0x81a0);return screen>=0&&screen<=17;}
static bool menuReturned(int screen,int){return screen==12||screen==13||screen==15;}
static void menuInput(BYTE*keys,int screen,int,int,unsigned polls){uintptr_t t=menuPointer();if(screen==2)at<int>(t+0x81a0)=3;
 if(screen==15){char option[8]{};int stage=1;if(GetEnvironmentVariableA("NATIVE_REPLAY_START_STAGE",option,sizeof(option)))stage=atoi(option);if(stage<1||stage>6)ExitProcess(83);at<int>(t+0x81a0)=stage-1;}
 if(polls%24<4&&(screen==1||screen==2||screen==13||screen==15))keys['Z']=0x80;}
#elif NATIVE_GAME == 7
static uintptr_t menuPointer(){
 for(uintptr_t n=ptr(0x626218+0x14),i=0;n&&i<1000;++i,n=ptr(n+0x14)){
  if(!readable(n,32))return 0;if(at<uintptr_t>(n+4)==0x4554d6)return ptr(n+0x1c);
 }return 0;
}
static bool nativeFrame(NativeFrame&f){
 uintptr_t r=ptr(0x4b9e48);if(!readable(r,0xd8)||at<int>(r+0x44)!=1)return false;
 uintptr_t path=ptr(r+0x48);if(!readable(path,24)||!strstr((char*)path,"th7_01.rpy"))return false;
 uintptr_t s=0x9a9b00+0x9545c4;
 f.counter=at<int>(r);f.stage=at<int>(0x626270+0x95ec);f.x=at<float>(0x4bdad8+0x930)-192;f.y=224-at<float>(0x4bdad8+0x934);
 f.state=at<signed char>(0x4bdad8+0x2408);f.input=at<unsigned short>(0x4b9e50);f.spell=at<int>(s+20);f.flags=(at<int>(s+4)?1u:0u)|(at<int>(s)?4u:0u);f.bonus=at<int>(s+8);f.rng=at<unsigned short>(0x49fe20);return true;
}
static const char*nativeSpellName(){return "";} // replay 中 CATK 不更新；离线核对 ECL 名称。
static bool menuState(int&screen,int&state,int&cursor){uintptr_t t=menuPointer();if(!readable(t,0xd100))return false;screen=at<int>(t+0xd0f8);state=at<int>(t+8);cursor=at<int>(t);return screen>=0&&screen<=14&&state>=0&&state<=4;}
static bool menuReturned(int screen,int){return screen==7;}
static void menuInput(BYTE*keys,int screen,int state,int,unsigned polls){uintptr_t t=menuPointer();if(screen==0&&state==1)at<int>(t)=3;if(polls%24<4&&((screen==0&&state==1)||(screen==7&&state>=1&&state<=3)))keys['Z']=0x80;}
#else
#error Profile not implemented
#endif
