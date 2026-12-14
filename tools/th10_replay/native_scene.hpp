// 原版 TH10 1.00a 的只读弹场/敌机观测。地址由重建工程结构断言与绑定表核对。
// 此处的关卡/时间范围只用于采集选段，绝不参与避弹策略。
static FILE *sceneFile=nullptr,*sceneFrames=nullptr,*enemyFrames=nullptr,*laserFrames=nullptr;
static int sceneOn=0,rangeStartStage=1,rangeStopStage=0,rangeStopFrame=0;
static unsigned sceneGeneration[2000]{},sceneOldState[2000]{};
static int sceneOldAge[2000]{};
static void sceneConfig(){
 char text[64]{};
 if(GetEnvironmentVariableA("NATIVE_TH10_SCENE",text,sizeof(text)))sceneOn=atoi(text);
 if(GetEnvironmentVariableA("NATIVE_REPLAY_START_STAGE",text,sizeof(text)))rangeStartStage=atoi(text);
 if(rangeStartStage<1||rangeStartStage>6||rangeStartStage==4)ExitProcess(83);
 if(GetEnvironmentVariableA("NATIVE_REPLAY_STOP",text,sizeof(text)))sscanf(text,"%d:%d",&rangeStopStage,&rangeStopFrame);
}
#ifdef TH10_HEADLESS_WINDOWS
static bool inScene(int stage,int){return sceneOn&&stage>=1&&stage<=6;}
#else
static bool inScene(int stage,int frame){
 if(sceneOn==2)return stage>=1&&stage<=6;
 return sceneOn&&((controlStage==stage&&frame>=controlFirst&&frame<=controlLast)||
   (stage==3&&frame>=6800&&frame<=9900)||(stage==4&&frame>=10000&&frame<=13400)||
   (stage==6&&frame>=14100&&frame<=17000));
}
#endif
static const char* routineName(uintptr_t manager,uintptr_t enemy){
 uintptr_t db=pointer(manager+0x54),ctx=pointer(enemy+4),ip=pointer(ctx+4);
 if(!readable(db,0x90))return "";
 int count=field<int>(db+8);uintptr_t table=pointer(db+0x8c),best=0;const char*name="";
 if(count<0||count>2048||!readable(table,count*8))return "";
 for(int i=0;i<count;++i){uintptr_t code=pointer(table+i*8+4),text=pointer(table+i*8);
  if(code<=ip&&code>best&&readable(text,64)){best=code;name=(char*)text;}}
 return name;
}
static void observeScene(int stage,int frame,uintptr_t player){
 if(!inScene(stage,frame))return;
 if(!sceneFile){sceneFile=fopen("native-scene.f64","wb");sceneFrames=fopen("native-scene-frames.tsv","wb");enemyFrames=fopen("native-enemies.tsv","wb");
  laserFrames=fopen("native-lasers.tsv","wb");
  if(!sceneFile||!sceneFrames||!enemyFrames||!laserFrames)ExitProcess(86);
  fprintf(sceneFrames,"stage\tcounter\tbullets\tpx\tpy\thalfx\thalfy\n");
  fprintf(enemyFrames,"stage\tcounter\tptr\tslot\tx\ty\tlife\tlocal_timer\troutine\tdamage_width\tdamage_height\tflags\tcan_damage\n");
  fprintf(laserFrames,"stage\tcounter\tptr\tvtable\tid\tstate\tx\ty\tangle\tlength\twidth\tactive\n");}
 uintptr_t bm=pointer(0x4776f0);if(!readable(bm+0x60,2000*0x7f0))ExitProcess(84);
 std::vector<std::array<double,20>> rows;
 for(int i=0;i<2000;++i){uintptr_t b=bm+0x60+i*0x7f0;unsigned state=field<unsigned short>(b+0x446);int age=field<int>(b+0x410);
  if(state>=1&&state<=3){
   if(sceneOldState[i]==0||age<sceneOldAge[i])++sceneGeneration[i];
   unsigned flags=field<unsigned>(b);double x=field<float>(b+0x3b4),y=224.-field<float>(b+0x3b8);
   std::array<double,20>r{};r[0]=frame;r[1]=i+2000*sceneGeneration[i];r[2]=0;r[3]=2;r[4]=x;r[5]=y;
   r[6]=field<float>(b+0x3f0)*.5;r[7]=field<float>(b+0x3f4)*.5;r[8]=0;
   r[9]=state;r[10]=field<short>(b+0x7ea)*32+field<short>(b+0x7ec);
   r[11]=(state==1&&(flags&2))?1:0;r[12]=0;r[13]=age;
   r[14]=field<float>(b+0x3c0);r[15]=-field<float>(b+0x3c4);r[16]=1;r[17]=field<float>(b+0x3e4);
   rows.push_back(r);
  }
  sceneOldState[i]=state;sceneOldAge[i]=age;
 }
 uintptr_t em=pointer(0x477704);if(readable(em,0x68))for(uintptr_t n=pointer(em+0x58),j=0;n&&j<512;++j,n=pointer(n+4)){
  uintptr_t e=pointer(n),r=e+0x103c;if(!readable(r,0x1458))continue;
  int slot=field<int>(r+0x1450);
  std::array<double,20>body{};body[0]=frame;body[1]=-double(e);body[3]=2;
  body[4]=field<float>(r+0x2c);body[5]=224.-field<float>(r+0x30);
  body[6]=field<float>(r+0xb8)*.5;body[7]=field<float>(r+0xbc)*.5;
  body[11]=((field<unsigned>(r+0x1444)&0x12)==0&&field<int>(r+0x1434)<=0)?1:0;
  body[12]=2;rows.push_back(body);
  // 当前受弹框与可受伤状态，仅供输出目标使用；不是攻击自机的几何。
  std::array<double,20>target=body;target[1]=double(-int64_t(e)-4294967296LL);target[6]=field<float>(r+0xb0)*.5;target[7]=field<float>(r+0xb4)*.5;
  target[11]=((field<unsigned>(r+0x1444)&0x19)==0&&field<int>(r+0x1420)<=0&&field<int>(r+0x13c0)>0)?1:0;
  target[12]=5;target[13]=field<int>(r+0x13c0);rows.push_back(target);
  if(slot<0)continue;
  fprintf(enemyFrames,"%d\t%d\t%08lx\t%d\t%.6f\t%.6f\t%d\t%d\t%s\t%.6f\t%.6f\t%u\t%d\n",stage,frame,(unsigned long)e,slot,
   field<float>(r+0x2c),224.-field<float>(r+0x30),field<int>(r+0x13c0),field<int>(r+0x120),routineName(em,e),
   field<float>(r+0xb0),field<float>(r+0xb4),field<unsigned>(r+0x1444),int(target[11]));
 }
 // 原版正在飞行的自机弹；年龄、速度和受弹框来自已经产生的弹体与其贴图描述。
 if(!readable(player+0x49c,128*0x5c))ExitProcess(84);
 for(int i=0;i<128;++i){uintptr_t s=player+0x49c+i*0x5c;int state=field<int>(s+0x40);
  uintptr_t d=pointer(s+0x58);if(state!=1||!readable(d,0x34))continue;
  // 原版可能把x87精度设为24位；先做整数运算再转double，避免128个槽位合成同一ID。
  std::array<double,20>shot{};shot[0]=frame;shot[1]=double(-2000000000000LL-i);shot[3]=2;
  shot[4]=field<float>(s+0x14);shot[5]=224.-field<float>(s+0x18);
  shot[6]=field<float>(d+0xc)*.5;shot[7]=field<float>(d+0x10)*.5;
  shot[10]=field<short>(d+2);shot[11]=1;shot[12]=4;shot[13]=field<int>(s+4);
  shot[14]=field<float>(s+0x20);shot[15]=-field<float>(s+0x24);shot[16]=1;
  shot[17]=(field<unsigned short>(0x474e5c)&4)?1:0;
  shot[18]=double(d);shot[19]=field<signed char>(d);rows.push_back(shot);
 }
 uintptr_t lm=pointer(0x47781c);if(readable(lm,0x1c))for(uintptr_t l=pointer(lm+0x18),j=0;l&&j<2048;++j,l=pointer(l+8)){
  if(!readable(l,0x424))ExitProcess(87);
  unsigned vt=field<unsigned>(l),id=field<unsigned>(l+0x54);int state=field<int>(l+0xc);
  if(vt!=0x46da60&&vt!=0x46da10)ExitProcess(88);
  double a=field<float>(l+0x3c),length=field<float>(l+0x40),width=field<float>(l+0x44);
  bool active=vt==0x46da60?(length>16&&width>3):(length>16&&(state==4||state==2));
  double cw=width<32?width*.5:width-(width+16)*(vt==0x46da60?.5:.3333333432674408);
  std::array<double,20>r{};r[0]=frame;r[1]=double(-int64_t(l)-int64_t(id)*4294967296LL);r[3]=3;
  r[4]=field<float>(l+0x24)+cos(a)*length*.5;r[5]=224.-field<float>(l+0x28)-sin(a)*length*.5;
  r[6]=length*.4000000059604645;r[7]=cw*.5;r[8]=-a*180./3.141592653589793;
  r[9]=state;r[11]=active?1:0;r[12]=1;r[13]=field<int>(l+0x14);r[17]=a;
  rows.push_back(r);
  fprintf(laserFrames,"%d\t%d\t%08lx\t%08x\t%u\t%d\t%.6f\t%.6f\t%.9f\t%.6f\t%.6f\t%d\n",stage,frame,(unsigned long)l,vt,id,state,field<float>(l+0x24),224.-field<float>(l+0x28),a,length,width,int(active));
 }
 double px=field<int>(player+0x3cc)/100.,py=224-field<int>(player+0x3d0)/100.;
 nativeControl(stage,frame,player,rows);
 double header[]={double(frame),px,py,double(rows.size())};
 if(fwrite(header,sizeof(header),1,sceneFile)!=1||fwrite(rows.data(),sizeof(rows[0]),rows.size(),sceneFile)!=rows.size())ExitProcess(89);
 double hx=(field<float>(player+0x410)-field<float>(player+0x404))*.5,hy=(field<float>(player+0x414)-field<float>(player+0x408))*.5;
 fprintf(sceneFrames,"%d\t%d\t%u\t%.6f\t%.6f\t%.6f\t%.6f\n",stage,frame,unsigned(rows.size()),px,py,hx,hy);
 if(frame%120==0){if(fflush(sceneFile)||fflush(sceneFrames)||fflush(enemyFrames)||fflush(laserFrames))ExitProcess(90);}
}
static void rangeFinish(int stage,int frame){
 if(!rangeStopStage||stage!=rangeStopStage||frame<rangeStopFrame)return;
 if(trace){fflush(trace);fclose(trace);trace=nullptr;}
 if(sceneFile){if(fclose(sceneFile)||fclose(sceneFrames)||fclose(enemyFrames)||fclose(laserFrames))ExitProcess(91);}
 FILE*f=fopen("native-range-complete.json","wb");fprintf(f,"{\"start_stage\":%d,\"stop_stage\":%d,\"stop_frame\":%d,\"termination\":\"requested_range\"}\n",rangeStartStage,stage,frame);fclose(f);
 ExitProcess(0);
}
