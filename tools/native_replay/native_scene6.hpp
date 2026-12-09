// TH06 1.02h：只读普通弹观测。偏移来自原版结构/全局映射，不能用于其他exe。
// 当前选段无激光；如实际出现激光立即拒绝，不补默认形状。
static FILE* scene6=nullptr,*scene6Frames=nullptr;
static unsigned scene6Generation[640]{},scene6State[640]{};
static int scene6Age[640]{};
static void observeScene6(const NativeFrame&f){
 char option[8]{};
 if(!GetEnvironmentVariableA("NATIVE_REPLAY_SCENE",option,sizeof(option))||option[0]!='1')return;
 if(f.stage!=6||f.counter<11900||f.counter>15100)return;
 const uintptr_t manager=0x5a5ff8,player=0x6ca628;
 if(!readable(manager,0xf5c18)||!readable(player,0x98f0))ExitProcess(84);
 for(int i=0;i<64;++i)if(at<int>(manager+0xec000+i*0x270+0x258))ExitProcess(88);
 std::vector<std::array<double,20>> rows;
 for(int i=0;i<640;++i){uintptr_t b=manager+0x5600+i*0x5c4;
  unsigned state=at<unsigned short>(b+0x5be);int age=at<int>(b+0x5a4);
  if(state>=1&&state<=5){
   if(scene6State[i]==0||age<scene6Age[i])++scene6Generation[i];
   std::array<double,20> r{};r[0]=f.counter;r[1]=i+640*scene6Generation[i];r[3]=2;
   r[4]=at<float>(b+0x560)-192.;r[5]=224.-at<float>(b+0x564);
   r[6]=at<float>(b+0x550)*.5;r[7]=at<float>(b+0x554)*.5;
   r[9]=state;r[10]=at<short>(b+0xb0);r[11]=state==1;r[12]=0;r[13]=age;
   r[14]=at<float>(b+0x56c);r[15]=-at<float>(b+0x570);r[16]=1;
   r[17]=at<float>(b+0x590);r[18]=at<unsigned short>(b+0x5b8);r[19]=at<short>(b+0xb2);
   rows.push_back(r);
  }scene6State[i]=state;scene6Age[i]=age;
 }
 if(!scene6){scene6=fopen("native-scene.f64","wb");scene6Frames=fopen("native-scene-frames.tsv","wb");
  if(!scene6||!scene6Frames)ExitProcess(86);
  fprintf(scene6Frames,"stage\tcounter\tbullets\tpx\tpy\thalfx\thalfy\n");}
 double header[]={double(f.counter),f.x,f.y,double(rows.size())};
 if(fwrite(header,sizeof(header),1,scene6)!=1||fwrite(rows.data(),sizeof(rows[0]),rows.size(),scene6)!=rows.size())ExitProcess(89);
 fprintf(scene6Frames,"%d\t%d\t%u\t%.6f\t%.6f\t%.6f\t%.6f\n",f.stage,f.counter,unsigned(rows.size()),f.x,f.y,at<float>(player+0x488),at<float>(player+0x48c));
 if(f.counter%120==0&&(fflush(scene6)||fflush(scene6Frames)))ExitProcess(90);
}
static void finishScene6(){if(scene6&&(fclose(scene6)||fclose(scene6Frames)))ExitProcess(91);scene6=nullptr;}
