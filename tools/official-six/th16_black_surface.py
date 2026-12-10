"""纯色截图只允许由冻结STD几何和原始全黑不透明纹理独立解释的情形。"""
import hashlib,subprocess
from pathlib import Path
from PIL import Image
PROBE=Path(__file__).with_name('probe_th16_stage_surface.lua')
def verify(app,chapter,shot,image):
    game=app/'Contents/Resources/game';rows=subprocess.check_output(['luajit',str(PROBE),str(chapter),str(shot['frame'])],cwd=game,text=True).splitlines();triangles=[];textures=set();sky=None
    for row in rows:
        fields=row.split()
        if fields[0]=='SKY':sky=list(map(float,fields[1:]));continue
        assert fields[0]=='QUAD';texture=f'Resources/Original/16/{fields[1]}_{fields[2]}.png';textures.add(texture);values=list(map(float,fields[3:]));assert len(values)==16
        points=[values[n:n+4]for n in range(0,16,4)]
        for indices in((0,1,2),(1,2,3)):triangles.append([points[n]for n in indices])
    assert sky is not None and triangles
    for texture in textures:
        with Image.open(game/texture)as im:assert im.convert('RGBA').getextrema()==((0,0),(0,0),(0,0),(255,255)),('参考仅允许实际原始全黑不透明纹理',texture)
    assert sky[1]>sky[0];left,top,right,bottom=shot['viewport'];maximum=0;samples=[]
    for column in range(17):
        for line in range(19):
            u,v=(column+.5)/17,(line+.5)/19;x,y=128+u*384,16+v*448;hits=[]
            for a,b,c in triangles:
                if min(a[3],b[3],c[3])<=0:continue
                det=(b[1]-c[1])*(a[0]-c[0])+(c[0]-b[0])*(a[1]-c[1])
                if abs(det)<1e-12:continue
                wa=((b[1]-c[1])*(x-c[0])+(c[0]-b[0])*(y-c[1]))/det;wb=((c[1]-a[1])*(x-c[0])+(a[0]-c[0])*(y-c[1]))/det;wc=1-wa-wb
                if min(wa,wb,wc)<0:continue
                weights=(wa,wb,wc);points=(a,b,c);depth=sum(w*p[2]for w,p in zip(weights,points))
                if not 0<=depth<=1:continue
                fog=[min(1,max(0,(sky[1]-p[3])/(sky[1]-sky[0])))for p in points]
                factor=sum(w*f/p[3]for w,f,p in zip(weights,fog,points))/sum(w/p[3]for w,p in zip(weights,points));hits.append((depth,factor))
            assert hits,('黑色场景参考没有覆盖采样点',column,line)
            _,factor=min(hits);expected=[round(color*(1-factor))for color in(sky[4],sky[3],sky[2])]
            px,py=int(left+u*(right-left)),int(top+v*(bottom-top));actual=image.getpixel((px,py));error=max(abs(a-b)for a,b in zip(actual,expected));maximum=max(maximum,error)
            assert error<=2,('冻结STD黑色表面像素不符',chapter,shot['frame'],column,line,expected,actual,factor)
            samples.append(dict(point=[px,py],expected=expected,actual=actual))
    return dict(scope='全黑不透明原始纹理、普通混合、无叠层；冻结STD的近表面和透视顶点雾，323点实际Metal像素对照，容差2，不代表整幅逐像素验证',max_channel_error=maximum,samples=samples,probe_sha256=hashlib.sha256(PROBE.read_bytes()).hexdigest())
