"""TH16原始敌机/ECL布局夹具；运动指令使用原始参数读取和分发代码。"""
import struct
from pe32_oracle import PE32Oracle
from unicorn.x86_const import UC_X86_REG_FPCW, UC_X86_REG_MXCSR

POSITIONS=('prev_final_pos','final_pos','abs_pos','rel_pos')
CURVES={'abs_pos_i':(0x2f8,3),'rel_pos_i':(0x360,3),
        'abs_angle_i':(0x3c8,1),'abs_speed_i':(0x3f8,1),'rel_angle_i':(0x428,1),'rel_speed_i':(0x458,1),
        'abs_radial_dist_i':(0x488,2),'rel_radial_dist_i':(0x4cc,2),'abs_ellipse_i':(0x510,2),'rel_ellipse_i':(0x554,2)}

class ActorOracle(PE32Oracle):
    def __init__(self,identity):
        super().__init__(identity['path'],identity['sha256'])
        self.uc.mem_map(0,4096) # 原始分发器的SEH链FS:[0]。
        self.uc.reg_write(UC_X86_REG_FPCW,0x37f);self.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
        a=self.scratch;self.data=a;self.full=a+0x10000;self.context=a+0x20000;self.code=a+0x50000
        for address,value in ((self.full+0xc,self.context),(self.context+0x1018,self.full),
                              (self.full+0x11f8,a+0x30000),(a+0x3008c,a+0x40000),(a+0x40004,self.code-16),
                              (0x4c0f48,a+0x60000),(0x4a6ef8,a+0x70000),(0x4a6dc0,a+0x80000),
                              (a+0x80180,a+0x81000),(a+0x81000,a+0x90000)):
            self.pack(address,'I',value)
        self.pack(self.context+4,'2i',0,0);self.pack(a+0x80048,'i',17);self.pack(a+0x95740,'i',17)
        self.pack(a+0x91250,'3f',-48,144,.25);self.pack(0x4c10b6,'B',0)
    def initialize(self,c):
        a=self.data;self.write(a,bytes(0x4530));self.pack(a+0x44b8,'I',self.full)
        for n,values in enumerate(c['positions']):self.pack(a+n*0x44,'16fI',*values)
        self.pack(a+0x4060,'I',c['flags']);self.pack(a+0x3f58,'6f',32,24,*c['limit_center'],*c['limit_size'])
        for name,(offset,dim) in CURVES.items():
            v=c['curves'][name]
            fields=('current','initial','goal','bezier_1','bezier_2')if dim==3 else('initial','goal','bezier_1','bezier_2','current')
            values=[x for field in fields for x in v[field]];self.pack(a+offset,'f'*len(values),*values)
            at=a+offset+dim*20
            self.pack(at,'iifIIi',*v['time'],v['duration'])
            if dim==3:self.pack(at+24,'3iiI',*v['methods_1d'],v['mode'],v['axis_flags'])
            else:self.pack(at+24,'i',v['mode'])
        self.pack(0x4a5788,'f',c['scale']);self.pack(self.scratch+0x70610,'3f',c['player_x'],400,0)
        self.pack(0x4a6d88,'HHI',c['seed'],0,0xfffffff0)
    def command(self,op,args):
        self.write(self.code,bytes(256));self.pack(self.code,'iHHHBBI',0,op,16+len(args)*4,0,31,len(args),0)
        for n,arg in enumerate(args):self.pack(self.code+16+n*4,arg['type'],arg['value'])
        result=self.call(0x41dcb0,ecx=self.data)
        assert result==0,('原始运动分发返回异常',op,result)
    def snapshot(self):
        out=[];kinds=[]
        def add(values,types):out.extend(values);kinds.extend(types)
        for n in range(4):add(self.unpack(self.data+n*0x44,'16fI'),'f'*16+'I')
        add(self.unpack(self.data+0x4060,'I'),'I');add(self.unpack(self.data+0x3f58,'6f'),'f'*6)
        for name,(offset,dim)in CURVES.items():
            add(self.unpack(self.data+offset,'f'*(5*dim)),'f'*(5*dim))
            add(self.unpack(self.data+offset+dim*20,'iifIIi'),'iifIIi')
            if dim==3:add(self.unpack(self.data+offset+dim*20+24,'3iiI'),'iiiiI')
            else:add(self.unpack(self.data+offset+dim*20+24,'i'),'i')
        add((self.unpack(0x4a6d88,'H')[0],self.unpack(0x4a6d8c,'I')[0]),'II')
        return out,kinds
