// 将原始SMF事件离线送入macOS DLS合成器；不采样扬声器，不依赖原游戏进程。
#include <AudioToolbox/AudioToolbox.h>
#include <AudioUnit/AudioUnit.h>
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <stdexcept>
#include <string>
#include <vector>

static void check(OSStatus s,const char* what) {if(s)throw std::runtime_error(std::string(what)+": "+std::to_string(s));}
struct Event {long long frame;int status,d1,d2;std::vector<UInt8> sysex;};
int main(int argc,char** argv) {
 try {
  if(argc!=4)return 2;
  constexpr double rate=44100;
  MusicSequence sequence;check(NewMusicSequence(&sequence),"NewMusicSequence");
  CFURLRef url=CFURLCreateFromFileSystemRepresentation(nullptr,reinterpret_cast<const UInt8*>(argv[1]),strlen(argv[1]),false);
  check(MusicSequenceFileLoad(sequence,url,kMusicSequenceFile_MIDIType,kMusicSequenceLoadSMF_PreserveTracks),"读取原MIDI");CFRelease(url);
  std::vector<Event> events;UInt32 tracks;check(MusicSequenceGetTrackCount(sequence,&tracks),"MIDI轨道数");
  auto frame=[&](MusicTimeStamp beats) {Float64 sec;check(MusicSequenceGetSecondsForBeats(sequence,beats,&sec),"MIDI时间换算");return llround(sec*rate);};
  for(UInt32 i=0;i<tracks;++i) {
   MusicTrack track;check(MusicSequenceGetIndTrack(sequence,i,&track),"MIDI轨道");MusicEventIterator it;check(NewMusicEventIterator(track,&it),"MIDI遍历");
   Boolean has;check(MusicEventIteratorHasCurrentEvent(it,&has),"MIDI事件");
   while(has) {
    MusicTimeStamp at;MusicEventType type;const void* data;UInt32 size;check(MusicEventIteratorGetEventInfo(it,&at,&type,&data,&size),"MIDI事件数据");
    if(type==kMusicEventType_MIDINoteMessage) {
     const auto& n=*static_cast<const MIDINoteMessage*>(data);
     events.push_back({frame(at),0x90|n.channel,n.note,n.velocity,{}});
     events.push_back({frame(at+n.duration),0x80|n.channel,n.note,n.releaseVelocity,{}});
    }else if(type==kMusicEventType_MIDIChannelMessage) {
     const auto& n=*static_cast<const MIDIChannelMessage*>(data);events.push_back({frame(at),n.status,n.data1,n.data2,{}});
    }else if(type==kMusicEventType_MIDIRawData) {
     const auto& n=*static_cast<const MIDIRawData*>(data);events.push_back({frame(at),0,0,0,{n.data,n.data+n.length}});
    }
    check(MusicEventIteratorNextEvent(it),"MIDI下一个事件");check(MusicEventIteratorHasCurrentEvent(it,&has),"MIDI事件结束");
   }
   DisposeMusicEventIterator(it);
  }
  std::stable_sort(events.begin(),events.end(),[](auto& a,auto& b){return a.frame<b.frame;});
  AudioComponentDescription desc={kAudioUnitType_MusicDevice,kAudioUnitSubType_DLSSynth,kAudioUnitManufacturer_Apple,0,0};
  auto component=AudioComponentFindNext(nullptr,&desc);if(!component)throw std::runtime_error("缺少DLS合成器");
  AudioUnit unit;check(AudioComponentInstanceNew(component,&unit),"创建合成器");
  AudioStreamBasicDescription format={rate,kAudioFormatLinearPCM,kAudioFormatFlagIsFloat|kAudioFormatFlagIsPacked|kAudioFormatFlagIsNonInterleaved,4,1,4,2,32,0};
  check(AudioUnitSetProperty(unit,kAudioUnitProperty_StreamFormat,kAudioUnitScope_Output,0,&format,sizeof(format)),"合成格式");
  UInt32 maximum=512;check(AudioUnitSetProperty(unit,kAudioUnitProperty_MaximumFramesPerSlice,kAudioUnitScope_Global,0,&maximum,sizeof(maximum)),"合成块大小");
  check(AudioUnitInitialize(unit),"初始化合成器");
  FILE* out=fopen(argv[2],"wb");if(!out)throw std::runtime_error("无法写入PCM");
  long long end=llround(std::stod(argv[3])*rate),pos=0;size_t next=0;double energy=0;std::vector<float> pcm(1024),left(512),right(512);
  while(pos<end) {
   while(next<events.size()&&events[next].frame<=pos) {
    auto& e=events[next++];if(e.sysex.empty())check(MusicDeviceMIDIEvent(unit,e.status,e.d1,e.d2,0),"MIDI通道事件");
    else check(MusicDeviceSysEx(unit,e.sysex.data(),e.sysex.size()),"MIDI系统事件");
   }
   UInt32 frames=std::min<long long>(512,end-pos);
   if(next<events.size())frames=std::min<long long>(frames,events[next].frame-pos);
   if(!frames)continue;
   struct {UInt32 count;AudioBuffer buffers[2];} buffers={2,{{1,UInt32(frames*4),left.data()},{1,UInt32(frames*4),right.data()}}};AudioTimeStamp stamp={};stamp.mFlags=kAudioTimeStampSampleTimeValid;stamp.mSampleTime=pos;AudioUnitRenderActionFlags flags=0;
   check(AudioUnitRender(unit,&flags,&stamp,0,frames,reinterpret_cast<AudioBufferList*>(&buffers)),"离线合成");
   for(unsigned i=0;i<frames;++i){pcm[i*2]=left[i];pcm[i*2+1]=right[i];}
   if(fwrite(pcm.data(),8,frames,out)!=frames)throw std::runtime_error("PCM写入失败");
   for(unsigned i=0;i<frames*2;++i)energy+=pcm[i]*pcm[i];pos+=frames;
  }
  fclose(out);AudioUnitUninitialize(unit);AudioComponentInstanceDispose(unit);DisposeMusicSequence(sequence);
  if(energy<1)throw std::runtime_error("合成得到静音");
  printf("frames=%lld energy=%.6f events=%zu\n",pos,energy,events.size());
 }catch(const std::exception& e) {fprintf(stderr,"%s\n",e.what());return 1;}
}
