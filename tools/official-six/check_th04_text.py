#!/usr/bin/env python3
"""TH04 HUD请求、可见字符/属性双库与全部Shift-JIS/ANK字体行对照。"""
import argparse,hashlib,itertools,json,random,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
CPP=r'''
#include "hud.hpp"
#include <fstream>
#include <iostream>
using namespace th04::portable;
std::vector<std::uint8_t> read(const char* p){std::ifstream f(p,std::ios::binary);if(!f)throw std::runtime_error(p);return{std::istreambuf_iterator<char>(f),{}};}
void hex(unsigned n){constexpr char h[]="0123456789abcdef";std::cout<<h[n>>4&15]<<h[n&15];}
int main(int argc,char** argv){if(std::string(argv[1])=="--pixels"){dialog::Font font(read(argv[2]));const std::string dir=argv[3];auto gaiji=read((dir+"/GAMEFT.BFT").c_str());for(unsigned seed=0;seed<16;++seed){registration::TextPlane text;for(unsigned i=0;i<256;++i)text.put(i%32*2,i/32,i,(i+seed*17)%256);unsigned i=0;for(auto c:{0x82a0,0x8140,0xe8cb,0x9682,0x97c0,0x8db9,0x8146}){++i;text.put_character(4+i*3,12,c,225-seed%4*32);}text.put_sjis(3,14,"ABC \x82\xa0\x81\x40\x97\xc0 123",225);for(unsigned i=0;i<16;++i)text.put_character(i*2+1,2,32,(i*13+seed)%256);score_file::Bytes rgb(640*400*3);for(unsigned i=0;i<640*400;++i){rgb[i*3]=17;rgb[i*3+1]=29;rgb[i*3+2]=41;}text.overlay(rgb,gaiji,font,seed%2==1);std::ofstream out(dir+"/oracle-"+std::to_string(seed)+".rgb",std::ios::binary);out.write(reinterpret_cast<const char*>(rgb.data()),rgb.size());}return 0;}
if(std::string(argv[1])=="--font"){dialog::Font f(read(argv[2]));for(unsigned sjis=0;sjis<65536;++sjis){for(unsigned y=0;y<16;++y)std::cout<<f.row(sjis,y)<<' ';std::cout<<'\n';}for(unsigned c=0;c<256;++c){for(unsigned y=0;y<16;++y)std::cout<<+f.ank_row(c,y)<<' ';std::cout<<'\n';}return 0;}
std::ifstream in(argv[1]);std::string op;while(in>>op){registration::TextPlane text;if(op=="H"){unsigned rank,ch,bombs,lives,points,dream,graze,power,level;int hp;in>>rank>>ch>>bombs>>lives>>points>>dream>>graze>>power>>level>>hp;hud::Values v;v.rank=rank;v.character=ch;v.bombs=bombs;v.lives=lives;v.points=points;v.dream=dream;v.graze=graze;v.power=power;v.shot_level=level;for(unsigned i=0;i<8;++i){v.score.digits[i]=i%10;v.score.hiscore[i]=(7-i)%10;}hud::apply(text,hud::initialize(v));hud::apply(text,hud::hp(hp));}
else if(op=="G" || op=="C"){int x,y;unsigned value,attr;in>>x>>y>>value>>attr;if(op=="G")text.put(x,y,value,attr);else text.put_character(x,y,value,attr);}
else if(op=="S"){int x,y;std::string bytes;unsigned attr;in>>x>>y>>bytes>>attr;std::string raw;for(unsigned i=0;i<bytes.size();i+=2)raw+=char(std::stoul(bytes.substr(i,2),nullptr,16));text.put_sjis(x,y,raw,attr);}else throw std::runtime_error("op");for(auto b:text.bytes())hex(b);std::cout<<'\n';}}
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--build',type=Path,required=True);p.add_argument('--font',type=Path,required=True);a=p.parse_args();src=a.repo/'port64'
    assert hashlib.sha256(a.font.read_bytes()).hexdigest()==json.loads((ROOT/'tools/official-six/pc98-font-manifest.json').read_text())['source_sha256']
    rng=random.Random(404);rows=[]
    for rank,ch in itertools.product(range(5),range(2)):
        for _ in range(40):rows.append('H '+' '.join(map(str,[rank,ch,rng.choice([0,1,2,5,6,9,10,99,127,128,255]),rng.choice([0,1,2,6,7,10,99,128,255]),rng.randrange(256),rng.randrange(65536),rng.randrange(65536),rng.randrange(256),rng.randrange(10),rng.choice([0,1,31,32,64,96,127,128,159])])))
    for glyph in range(256):rows.append(f'G {glyph%39*2} {glyph%25} {glyph} {rng.randrange(256)}')
    for char in(0,32,0x2020,0x8140,0x82a0,0x97c0,0xe8cb,0xffff,0x8080):rows.append(f'C 37 12 {char} 225')
    for raw in(b'ABC 123',b'\x82\xa0\x81\x40ABC',b'\x97\xc0\x90\xed',b'\x82',b'\x80\xdf\xe0\x40',b'\x82\xa0\x82\xa0'):
        for attr in(0,1,3,5,65,129,193,225):rows.append(f'S 4 2 {raw.hex()} {attr}')
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    digest=hashlib.sha256();records=0;pixel_bytes=0
    with tempfile.TemporaryDirectory(prefix='th04-text-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(CPP);exe=tmp/'oracle';fixture=tmp/'fixtures.txt';fixture.write_text('\n'.join(rows)+'\n')
        subprocess.run(['c++','-O2','-std=c++17','-DGAME=4','-I',str(src),'-I',str(a.repo),str(cpp),str(a.build/'libth04-portable-core.a'),str(a.build/'libth04-ymfm.a'),'-o',str(exe)],check=True)
        for mode in('text','font'):
            want=subprocess.Popen([str(exe)]+(['--font',str(a.font)]if mode=='font'else[str(fixture)]),stdout=subprocess.PIPE,text=True)
            got=subprocess.Popen(['luajit','tools/official-six/check_th04_text.lua']+(['--font']if mode=='font'else[str(fixture)]),stdout=subprocess.PIPE,text=True,cwd=ROOT)
            try:
                for n,x in enumerate(want.stdout):
                    y=got.stdout.readline();assert x.split()==y.split(),(mode,n,x[:90],y[:90]);digest.update((' '.join(x.split())+'\n').encode());records+=1
                assert not got.stdout.readline();assert want.wait()==got.wait()==0
            finally:
                for proc in(want,got):
                    if proc.poll()is None:proc.terminate();proc.wait()
        subprocess.run(['luajit','tools/official-six/check_th04_text.lua','--export',str(tmp)],cwd=ROOT,check=True)
        subprocess.run([str(exe),'--pixels',str(a.font),str(tmp)],check=True)
        subprocess.run(['luajit','tools/official-six/check_th04_text.lua','--pixels',str(tmp)],cwd=ROOT,check=True)
        for seed in range(16):
            x=(tmp/f'oracle-{seed}.rgb').read_bytes();y=(tmp/f'lua-{seed}.rgb').read_bytes();assert x==y,('最终文本像素',seed);pixel_bytes+=len(x);digest.update(x)
    files=[src/'hud.cpp',src/'registration_render.cpp',src/'dialog.cpp',ROOT/'mod/GAME/original/pc98/th04_hud.lua',ROOT/'mod/GAME/original/pc98/th04_text.lua',ROOT/'mod/GAME/original/pc98/th04_font.lua',ROOT/'tools/official-six/check_th04_text.lua',Path(__file__)]
    report=dict(passed=True,upstream_commit=head,text_cases=len(rows),font_rows=(65536+256)*16,records=records,pixel_cases=16,pixel_bytes=pixel_bytes,foreground_cutout_pixels=16*640*400,trace_sha256=digest.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='HUD字形请求、完整80×25字符/属性双库、所有16位Shift-JIS值和256 ANK的字体行，以及16组整屏RGB文本合成逐字节对照，含外字/标准字/ANK、左右半部、独立属性、反显和闪烁。另逐像素核对TRAM覆盖处的前景RGBA挖空，不含游戏帧顺序或原生正式场景。')
    (ROOT/'tools/official-six/verification-th04-text.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04 HUD/文本双库/完整字模行对照通过',len(rows),'组',report['font_rows'],'行')
if __name__=='__main__':main()
