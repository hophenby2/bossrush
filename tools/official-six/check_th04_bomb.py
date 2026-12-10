#!/usr/bin/env python3
"""对照固定上游角色Bomb：48星、共享RNG、调色板、圆环与顺序绘制请求。"""
import argparse,hashlib,json,random,struct,subprocess,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
MAIN=r'''
int main(int argc,char** argv){std::ifstream input(argv[1]);char op;while(input>>op){auto f=parse(input);
 b::Effect effect(f.stars);c::System circles(f.circles);r::SharedRandomRing random;unsigned index=0;
 random.fill([&]{return std::uint8_t(index++*73+19);});for(unsigned i=0;i<f.cursor;++i)random.next16();
 for(unsigned i=0;i<f.steps;++i){b::Context context{f.life,random,circles,f.stage,f.mod4};
 if(op=='S')effect.render_stars(Character(f.character),context);else effect.render(Character(f.character),context);
 print(f,effect,random,circles);if(op=='L'){++f.life.bomb_frame;++f.stage;f.mod4=std::uint8_t(f.stage%4);}}}}
'''
def fixtures():
    rng=random.Random(20261210);rows=[]
    for character in range(2):
        for i in range(800):
            frame=rng.choice((0,47,48,49,80,81,84,119,120,160,161,175,255))
            stars=b''.join(struct.pack('<hhBB',rng.choice((-32768,-128,0,2048,4096,6144,6272,32767)),rng.choice((-32768,-128,0,5888,6144,32767)),rng.randrange(256),rng.randrange(256))for _ in range(48))
            circles=b''.join(struct.pack('<BBhhhh',rng.randrange(3),rng.randrange(256),rng.randrange(-32768,32768),rng.randrange(-32768,32768),rng.randrange(-32768,32768),rng.randrange(-32768,32768))for _ in range(16))
            rows.append([rng.choice('FS'),character,1,frame,rng.randrange(65536),rng.randrange(4),rng.randrange(256),rng.randrange(65536),rng.randrange(256),rng.randrange(256),stars.hex(),circles.hex()])
        rows.append(['L',character,128,48,65500,0,0,100,0,0,bytes(288).hex(),bytes(160).hex()])
    return rows
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);args=p.parse_args();src=args.repo/'port64'
    head=subprocess.check_output(['git','-C',str(args.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    files=[src/name for name in('player_bomb.cpp','player_bomb_contracts.cpp','circles.cpp','motion.cpp','random_ring.cpp','random_lcg.cpp')]
    rows=fixtures()
    with tempfile.TemporaryDirectory(prefix='th04-bomb-')as raw:
        tmp=Path(raw);logic=tmp/'bomb.cpp';logic.write_text(files[0].read_text().split('Graphics::Graphics')[0]+'}\n')
        cpp=tmp/'oracle.cpp';cpp.write_text(files[1].read_text().split('Bytes screen(')[0]+'}\n'+MAIN)
        exe=tmp/'oracle';subprocess.run(['c++','-std=c++17','-O2','-DGAME=4','-I',str(src),'-I',str(args.repo),str(cpp),str(logic),*map(str,files[2:]),'-o',str(exe)],check=True)
        vectors=tmp/'vectors.txt';vectors.write_text(''.join(' '.join(map(str,row))+'\n'for row in rows))
        want=subprocess.check_output([str(exe),str(vectors)],text=True).splitlines();got=subprocess.check_output(['luajit','tools/official-six/check_th04_bomb.lua',str(vectors)],cwd=ROOT,text=True).splitlines()
        assert len(want)==len(got)==sum(row[2]for row in rows)
        for i,(a,b)in enumerate(zip(want,got)):assert a==b,dict(case=i,expected=a,actual=b)
    files +=[ROOT/s for s in('mod/GAME/original/pc98/th04_bomb.lua','mod/GAME/original/pc98/th04_circles.lua','tools/official-six/check_th04_bomb.lua')]+[Path(__file__)]
    receipt=dict(upstream_commit=head,cases=len(rows),frames=len(want),scope='CPU角色Bomb完整星池、RNG、圆环池、调色板状态与顺序绘制请求；两个角色各128帧连续路径。未包含索引图形合成或原生游戏。',sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files})
    (ROOT/'tools/official-six/verification-th04-bomb.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH04角色Bomb对照通过',len(want),'帧')
if __name__=='__main__':main()
