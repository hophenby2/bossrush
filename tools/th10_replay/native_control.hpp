// 可选原版闭环输入实验。普通录像观察模式不连接、不写输入。
// 只改任务进程内下一帧解压后的按键记录，不改exe、原录像、ECL、位置或碰撞。
static int controlStage=0,controlFirst=0,controlLast=0,controlPort=0;
static int controlAttack=-1,controlWasSpell=0,controlStopAttack=0;
static double controlDamageTarget=0;
static SOCKET controlSocket=INVALID_SOCKET;
static FILE*controlLog=nullptr;
static void controlConfig(){
 char text[128]{};
 if(!GetEnvironmentVariableA("NATIVE_CONTROL_RANGE",text,sizeof(text)))return;
 if(sscanf(text,"%d:%d:%d",&controlStage,&controlFirst,&controlLast)!=3||controlFirst<0||controlLast<controlFirst)ExitProcess(92);
 if(!GetEnvironmentVariableA("NATIVE_CONTROL_PORT",text,sizeof(text))||(controlPort=atoi(text))<=0)ExitProcess(92);
 controlStopAttack=GetEnvironmentVariableA("NATIVE_CONTROL_STOP_ATTACK_END",text,sizeof(text))&&text[0]=='1';
}
static void controlTransfer(void*data,int bytes,bool receiving){
 char*p=(char*)data;
 while(bytes){int n=receiving?recv(controlSocket,p,bytes,0):send(controlSocket,p,bytes,0);
  if(n<=0)ExitProcess(93);p+=n;bytes-=n;}
}
static void nativeControl(int stage,int frame,uintptr_t player,const std::vector<std::array<double,20>>&rows){
 if(!controlStage||stage!=controlStage||frame<controlFirst||frame>controlLast)return;
 uintptr_t spell=pointer(0x4776f4);int sid=readable(spell,0x379c)?field<int>(spell+0x3788):-1;
 unsigned flags=readable(spell,0x379c)?field<unsigned>(spell+0x378c):0;
 double targetLife=1;bool defeated=false;
 if(!controlDamageTarget){double largest=1;for(const auto&r:rows)if(r[12]==5&&r[11]==1&&r[13]>largest){largest=r[13];controlDamageTarget=r[1];}}
 for(const auto&r:rows)if(r[12]==5){
  if(controlDamageTarget==r[1]){targetLife=r[13];defeated=targetLife<=0;}
 }
 if(controlAttack<0){controlAttack=sid;controlWasSpell=flags&1;}
 else if(controlStopAttack&&(defeated||(controlWasSpell?(!(flags&1)||sid!=controlAttack):(flags&1)))){
  if(controlSocket!=INVALID_SOCKET)closesocket(controlSocket);
  if(controlLog)fclose(controlLog);if(trace)fclose(trace);
  FILE*f=fopen("native-range-complete.json","wb");if(!f)ExitProcess(95);
  fprintf(f,"{\"termination\":\"%s\",\"stage\":%d,\"last_control_counter\":%d,\"next_spell\":%d,\"observed_target_life\":%.0f}\n",defeated?"observed_target_defeated":"observed_attack_ended",stage,frame-1,sid,targetLife);fclose(f);
  // 可能提前击破；结束前也要保留上一帧尚在缓冲区中的弹场和元数据。
  if(fflush(nullptr))ExitProcess(95);ExitProcess(0);
 }
 if(controlSocket==INVALID_SOCKET){
  WSADATA info;if(WSAStartup(MAKEWORD(2,2),&info))ExitProcess(94);
  controlSocket=socket(AF_INET,SOCK_STREAM,IPPROTO_TCP);if(controlSocket==INVALID_SOCKET)ExitProcess(94);
  sockaddr_in address{};address.sin_family=AF_INET;address.sin_port=htons((u_short)controlPort);address.sin_addr.s_addr=htonl(INADDR_LOOPBACK);
  if(connect(controlSocket,(sockaddr*)&address,sizeof(address)))ExitProcess(94);
  DWORD timeout=60000;setsockopt(controlSocket,SOL_SOCKET,SO_RCVTIMEO,(char*)&timeout,sizeof(timeout));
  BOOL noDelay=TRUE;setsockopt(controlSocket,IPPROTO_TCP,TCP_NODELAY,(char*)&noDelay,sizeof(noDelay));
  controlLog=fopen("native-control.tsv","wb");if(!controlLog)ExitProcess(95);
  fprintf(controlLog,"stage\tcounter\trecord_index\toriginal_next\tselected_next\tx100\ty100\tstate\n");
  event("native_control_started",stage,frame,controlPort);
 }
 uintptr_t manager=pointer(0x477838),state=manager+0xa0+stage*0x24,cursor=pointer(state+4);
 if(!readable(state,0x24)||!readable(cursor,6))ExitProcess(96);
 int index=field<int>(state+0x14);if(index!=frame)ExitProcess(96);
 unsigned short original=field<unsigned short>(cursor),selected=0;
 // 用原版百分之一坐标的整数传输，避免宿主float往返造成假非法位移。
 double header[]={3.,double(stage),double(frame),double(field<int>(player+0x3cc)),double(field<int>(player+0x3d0)),
                  double(field<int>(player+0x458)),double(rows.size()),double(original),double(sid),double(flags),double(field<float>(0x476f78))};
 controlTransfer(header,sizeof(header),false);
 if(!rows.empty())controlTransfer((void*)rows.data(),int(rows.size()*sizeof(rows[0])),false);
 controlTransfer(&selected,sizeof(selected),true);
 if(selected&~0x01f5)ExitProcess(97); // 保留原录像Ctrl位，只允许射击、低速与四方向，不生成炸弹。
 if(selected!=original){
  unsigned short before=field<unsigned short>(0x474e5c);
  field<unsigned short>(cursor)=selected;
  field<unsigned short>(cursor+2)=(selected^before)&selected;
  field<unsigned short>(cursor+4)=(selected^before)&~selected;
 }
 fprintf(controlLog,"%d\t%d\t%d\t%u\t%u\t%d\t%d\t%d\n",stage,frame,index,original,selected,
         field<int>(player+0x3cc),field<int>(player+0x3d0),field<int>(player+0x458));
 fflush(controlLog);
}
