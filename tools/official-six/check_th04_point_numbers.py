#!/usr/bin/env python3
"""全部上游分数数字池与实际点阵合成逐字节对照。"""
import argparse,hashlib,importlib,json,subprocess,sys,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
MAIN=r'''
int main(int argc,char** argv){std::ifstream input(argv[1]);std::ifstream main(argv[2],std::ios::binary);pn::Font font(Bytes(std::istreambuf_iterator<char>(main),{}));char op;std::string snapshot;int x,y,points,yellow,times,scroll,line,seed;
while(input>>op>>snapshot>>x>>y>>points>>yellow>>times>>scroll>>line>>seed){auto data=unhex(snapshot);pn::System system(decode(data));
if(op=='I')system.initialize();else if(op=='A')system.add({int16_t(x),int16_t(y)},std::uint16_t(points),yellow,times);else if(op=='U')system.update();else if(op=='R')system.prepare_render(scroll,std::uint16_t(line));else throw std::runtime_error("operation");
std::cout<<hex(encode(system.snapshot(),data))<<' '<<system.draws().size();for(const auto& d:system.draws())std::cout<<' '<<d.left<<' '<<d.top<<' '<<d.glyph<<' '<<unsigned(d.color);std::cout<<'\n';
if(op=='R'){Bytes screen(640*400);for(unsigned i=0;i<screen.size();++i)screen[i]=std::uint8_t((i*73+seed)&15);for(const auto& d:system.draws())pn::raster(font,d,[&](int x,int y,std::uint8_t c){screen[unsigned(y)*640+unsigned(x)]=c;});std::cout.write(reinterpret_cast<const char*>(screen.data()),screen.size());}}
}
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--main',type=Path,required=True);a=p.parse_args();src=a.repo/'port64';target=a.main.read_bytes();assert hashlib.sha256(target).hexdigest()=='077440a3c4e9ab52e72e9bae411276c47edc11995b5c2b83dfc83fbc039dc58b'
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    sys.path.insert(0,str(src));module=importlib.import_module('verify_point_numbers');rows=list(module.fixtures(target));files=[src/'pointnum_contracts.cpp',src/'point_numbers.cpp',src/'motion.cpp']
    with tempfile.TemporaryDirectory(prefix='th04-pointnum-')as raw:
        tmp=Path(raw);cpp=tmp/'oracle.cpp';cpp.write_text(files[0].read_text().split('static void contracts()')[0]+MAIN);exe=tmp/'oracle';subprocess.run(['c++','-std=c++17','-O2','-DGAME=4','-I',str(src),'-I',str(a.repo),str(cpp),*map(str,files[1:]),'-o',str(exe)],check=True)
        fixture=tmp/'fixtures.txt';fixture.write_text(''.join(' '.join(v.hex()if isinstance(v,bytes)else str(v)for v in r)+'\n'for r in rows))
        want=subprocess.Popen([str(exe),str(fixture),str(a.main)],stdout=subprocess.PIPE);got=subprocess.Popen(['luajit','tools/official-six/check_th04_point_numbers.lua',str(fixture)],stdout=subprocess.PIPE,cwd=ROOT);trace=hashlib.sha256();pixel_bytes=0
        try:
            for i,row in enumerate(rows):
                x,y=want.stdout.readline().strip(),got.stdout.readline().strip()
                if x!=y:
                    at=next((j for j,(l,r)in enumerate(zip(x,y))if l!=r),min(len(x),len(y)));raise AssertionError(dict(case=i,byte=at,expected=x[max(0,at-12):at+12].decode(),actual=y[max(0,at-12):at+12].decode()))
                trace.update(x)
                if row[0]=='R':
                    x,y=want.stdout.read(640*400),got.stdout.read(640*400);assert len(x)==len(y)==640*400 and x==y,('分数数字像素',i);trace.update(x);pixel_bytes+=len(x)
            assert not want.stdout.read(1)and not got.stdout.read(1);assert want.wait()==got.wait()==0
        finally:
            for proc in(want,got):
                if proc.poll()is None:proc.terminate();proc.wait()
    files +=[src/'verify_point_numbers.py',ROOT/'mod/GAME/original/pc98/th04_point_numbers.lua',ROOT/'mod/GAME/original/4/point_font.lua',ROOT/'tools/official-six/th04-point-font-manifest.json',ROOT/'tools/official-six/check_th04_point_numbers.lua',Path(__file__)]
    report=dict(upstream_commit=head,main_sha256=hashlib.sha256(target).hexdigest(),cases=len(rows),pixel_bytes=pixel_bytes,trace_sha256=trace.hexdigest(),scope='CPU上游全部分数数字状态及有序绘制请求、原始MAIN字库和640×400索引像素合成；含上游原始CPU产生的39帧池生命周期。不是原生Metal或完整游戏。',sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files})
    (ROOT/'tools/official-six/verification-th04-point-numbers.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04分数数字对照通过',len(rows),'组',pixel_bytes,'像素字节')
if __name__=='__main__':main()
