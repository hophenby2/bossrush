"""有实际移动反馈的合成场验证，不以卡名或预设难度给算法分支。"""
import ctypes
import json
from pathlib import Path
import tempfile
import unittest
import numpy as np
import csv
import os
from unittest.mock import patch


class PolicyTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.lib = ctypes.CDLL(os.environ['BOSSRUSH_REFUGE_LIBRARY'])
        cls.lib.refuge_observe.argtypes = [ctypes.POINTER(ctypes.c_double), ctypes.c_int]
        cls.lib.refuge_step.argtypes = [ctypes.c_double, ctypes.c_double, ctypes.POINTER(ctypes.c_double)]
        cls.lib.refuge_finish.argtypes = [ctypes.c_char_p]
        cls.lib.refuge_hit.argtypes = [ctypes.POINTER(ctypes.c_float),ctypes.c_double,ctypes.c_double]
        cls.lib.refuge_hit64.argtypes = [ctypes.POINTER(ctypes.c_double),ctypes.c_double,ctypes.c_double]
        cls.lib.refuge_volume_hit.argtypes = [ctypes.POINTER(ctypes.c_double),ctypes.POINTER(ctypes.c_double),ctypes.c_double,ctypes.c_double]
        cls.lib.refuge_hint.argtypes = [ctypes.c_int]+[ctypes.c_double]*6
        cls.lib.refuge_th10_vector_hint.argtypes = [ctypes.c_int]+[ctypes.c_double]*9
        cls.lib.refuge_observe_at.argtypes = [ctypes.POINTER(ctypes.c_double),ctypes.c_int,ctypes.c_double,ctypes.c_double,ctypes.c_int]
        cls.lib.refuge_protect.argtypes = [ctypes.c_double]
        cls.lib.refuge_laser_hint.argtypes=[ctypes.c_int]+[ctypes.c_double]*9+[ctypes.c_int]*2
        cls.lib.refuge_phase_laser_hint.argtypes=[ctypes.c_int]+[ctypes.c_double]*10

    def simulate(self, field, frames=360, hints=None, protection=None,lasers=None,phase_lasers=None,base_hints=None):
        self.lib.refuge_reset(33)
        next_position = (ctypes.c_double * 2)(0, -176)
        route = []
        for tick in range(frames):
            p = tuple(next_position)
            self.live_position=p
            rows = np.ascontiguousarray(field(tick), dtype='f8').reshape(-1, 20)
            pointer=rows.ctypes.data_as(ctypes.POINTER(ctypes.c_double))
            if protection is None:self.lib.refuge_observe(pointer,len(rows))
            else:
                remaining=protection(tick)
                self.lib.refuge_observe_at(pointer,len(rows),*p,int(remaining<=0))
                self.lib.refuge_protect(remaining)
            if hints is not None:
                values=hints(tick)
                for hint in values if isinstance(values[0],tuple) else [values]:self.lib.refuge_hint(*hint)
            if base_hints is not None:
                self.lib.refuge_th10_vector_hint(*base_hints(tick))
            if lasers is not None:
                for hint in lasers(tick):self.lib.refuge_laser_hint(*hint)
            if phase_lasers is not None:
                for hint in phase_lasers(tick):self.lib.refuge_phase_laser_hint(*hint)
            self.lib.refuge_step(*p, next_position)
            route.append(p)
        with tempfile.TemporaryDirectory(prefix='bossrush-refuge-unit-') as directory:
            prefix = Path(directory) / 'test'
            self.lib.refuge_finish(str(prefix).encode())
            result = json.loads(prefix.with_suffix('.refuge.json').read_text())
            with prefix.with_suffix('.events.tsv').open() as stream:
                result['events_rows'] = list(csv.DictReader(stream, delimiter='\t'))
            with prefix.with_suffix('.rings.tsv').open() as stream:
                result['rings_rows'] = list(csv.DictReader(stream, delimiter='\t'))
            flow=prefix.with_suffix('.entry_flow.tsv')
            if flow.exists():result['entry_flow']=np.loadtxt(flow,skiprows=1,ndmin=2)
        route = np.array(route)
        self.assertTrue(np.all(np.linalg.norm(np.diff(route, axis=0), axis=1) <= 4.5 + 1e-5))
        self.assertEqual(result['collision_frames'], 0)
        return result, route

    @staticmethod
    def box(id, x, y, vx, vy):
        return [0,id,0,2,x,y,2,10000,0,1,0,1,0,0,vx,vy,1,0,x,y]

    def test_rotating_laser_respects_warmup_and_expiry(self):
        import math
        def field(t):
            if t>=200:return []
            angle=-62.7-.45*min(t,179)
            full=60<t<=180
            width=16 if t>60 else (16*t/60 if t>30 else 1.2)
            if t>180:width=16*(1-(t-180)/20)
            length=512 if full else width/2
            offset=0 if full else (512-length)/2
            x=math.cos(math.radians(angle))*offset
            y=96+math.sin(math.radians(angle))*offset
            physical=[0,1,0,3,x,y,0,length,angle,1,0,int(t>=60),1,0,0,8,0,0,x,y]
            warning=[0,1,201,3,0,96,0,512,angle,1,0,0,3,0,0,8,0,2,0,96]
            return [physical]+([warning] if t<=60 else [])
        def phase(t):
            return [] if t>=200 else [(1,0,96,-62.7-.45*min(t,179),512,16,t,60,120,20,max(0,179-t))]
        with patch.dict(os.environ,{'BOSSRUSH_REFUGE_TARGET_POLICY':'nearest'}):
            result,route=self.simulate(field,frames=240,phase_lasers=phase)
        self.assertEqual(result['margin_violation_frames'],0)
        self.assertEqual(result['late_notices'],0)
        self.assertGreater(route[:,1].min(),-208)
        self.assertLess(route[:,1].max(),-120)
        self.assertLess(np.linalg.norm(route-[0,-176],axis=1).max(),64)

    def test_initial_area_is_reached_by_walking_not_teleport(self):
        with patch.dict(os.environ,{'BOSSRUSH_REFUGE_AREA_X':'168','BOSSRUSH_REFUGE_AREA_Y':'-176'}):
            result,route=self.simulate(lambda t:[],frames=90)
        self.assertTrue(np.all(route[0]==[0,-176]))
        self.assertTrue(np.all(route[-1]==[168,-176]))
        self.assertEqual(result['setup_complete'],1)
        self.assertGreater(result['setup_frames'],168/4.5)
        self.assertEqual(result['events'],0)

    def test_initial_area_does_not_force_a_path_through_active_fire(self):
        with patch.dict(os.environ,{'BOSSRUSH_REFUGE_AREA_X':'168','BOSSRUSH_REFUGE_AREA_Y':'-176'}):
            result,route=self.simulate(lambda t:[self.box(1,30,0,0,0)],frames=90)
        self.assertEqual(result['setup_abandoned'],1)
        self.assertTrue(np.all(route==[0,-176]))

    def test_equal_lifetime_targets_prefer_wider_reachable_corridor(self):
        def field(t):
            return [self.box(1,-16,0,0,0),self.box(2,48,0,0,0),
                    [0,3,0,0,0,-80-2*t,3,3,0,1,0,1,0,0,0,-2,1,0,0,0]]
        result,route=self.simulate(field,frames=180)
        self.assertGreater(route[-1,0],0)
        self.assertLess(route[-1,0],46)
        self.assertLessEqual(np.abs(route[:,1]+176).max(),4)
        self.assertEqual(result['margin_violation_frames'],0)

    def test_nearby_two_dimensional_fire_affects_equal_width_corridors(self):
        def field(t):
            rows=[self.box(1,-48,0,0,0),self.box(2,48,0,0,0),
                  [0,3,0,0,0,-80-2*t,3,3,0,1,0,1,0,0,0,-2,1,0,0,0]]
            for i,x in enumerate(range(-40,-7,4)):
                for side in [-1,1]:rows.append([0,100+2*i+(side>0),0,0,x,-176+side*10,2,2,0,1,0,1,0,0,0,0,1,0,x,-176+side*10])
            return rows
        result,route=self.simulate(field,frames=180)
        self.assertGreater(route[-1,0],0)
        self.assertEqual(result['margin_violation_frames'],0)

    def test_stationary_bullet_does_not_repeatedly_add_entry_flow(self):
        field=lambda t:[[0,1,0,0,40,-176,2,2,0,1,0,1,0,0,0,0,1,0,40,-176]]
        first,_=self.simulate(field,frames=60)
        short,_=self.simulate(field,frames=120)
        long,_=self.simulate(field,frames=240)
        np.testing.assert_allclose(first['entry_flow'],short['entry_flow'])
        self.assertTrue(np.all(long['entry_flow'][:,2]<1e-10))

    def test_entry_flow_uses_bullet_track_not_source_metadata(self):
        def field(t,source):
            return [[0,1,0,0,-100+t,80,2,2,0,1,0,1,0,source,1,0,1,0,source,-source]]
        a,_=self.simulate(lambda t:field(t,1),frames=120)
        b,_=self.simulate(lambda t:field(t,999999),frames=120)
        np.testing.assert_allclose(a['entry_flow'],b['entry_flow'])

    def test_reaction_clock_starts_at_first_visibility(self):
        def field(t):
            return [[0,1,0,0,0,-80-2*t,3,3,0,1,0,1,0,0,0,-2,1,0,0,0]]
        result,route=self.simulate(field,frames=120)
        e=result['events_rows'][0]
        self.assertGreaterEqual(int(e['depart']),12)
        self.assertLess(int(e['reaction_wait']),12)
        self.assertTrue(np.all(route[:12]==[0,-176]))

    def test_birth_deceleration_predicts_actual_arrival(self):
        # 已安装DECEL：当前9.5，后续每帧减0.3125，16次后保持4.5。
        def state(t):
            n=min(t,16)
            distance=9.5*t-.3125*(n*t-n*(n-1)/2)
            return -distance,9.5-.3125*n
        def field(t):
            y,v=state(t)
            return [[0,1,0,0,0,y,3,3,0,1,0,1,0,0,0,-v,1,0,0,y]]
        result,_=self.simulate(field,frames=120,
            hints=lambda t:(1,0,.3125,max(0,16-t),-1,0,-state(t)[1]))
        contacts=[e for e in result['events_rows'] if int(e['actual_closure'])>=0]
        self.assertTrue(contacts)
        self.assertLessEqual(abs(int(contacts[0]['deadline'])-int(contacts[0]['actual_closure'])),1)
        self.assertEqual(result['late_notices'],0)

    def test_birth_last_half_step_is_not_a_future_velocity(self):
        y=0.;speed=4.5;spawn=3;decel=0;states=[]
        for t in range(120):
            physical=0.
            if t:
                if spawn>0:
                    physical=speed*.5;spawn-=1
                if spawn==0:
                    if decel<=16:speed=9.5-.3125*decel
                    decel+=1;physical+=speed
                y-=physical
            states.append((y,physical,spawn,speed,decel))
        def field(t):
            y,physical,spawn,speed,age=states[t]
            return [[0,1,0,0,0,y,3,3,0,1,0,int(spawn==0),0,0,0,-physical,1,0,0,y]]
        def hint(t):
            y,physical,spawn,speed,age=states[t]
            return (1,0,-9.8125 if spawn else -speed,0,.3125,max(0,17-age),spawn,0,-2.25,spawn if spawn else 1)
        result,_=self.simulate(field,frames=120,base_hints=hint)
        contacts=[e for e in result['events_rows'] if int(e['actual_closure'])>=0]
        self.assertTrue(contacts)
        self.assertLessEqual(abs(int(contacts[0]['deadline'])-int(contacts[0]['actual_closure'])),1)
        self.assertEqual(result['late_notices'],0)

    def test_already_recorded_acceleration_after_wait_is_predicted(self):
        def state(t):
            n=min(120,max(0,t-44))
            y=-140-.001*t-.02*(n*(n+1)/2+max(0,t-164)*120)
            return y,.001+.02*n,n
        def field(t):
            y,v,n=state(t)
            return [[0,1,0,2,0,y,3,3,0,1,0,1,0,0,0,-v,1,0,0,y]]
        def hint(t):
            y,v,n=state(t)
            return (1,0,-v,0,-.02,120-n,0,0,0,max(1,45-t))
        result,_=self.simulate(field,frames=240,base_hints=hint)
        contacts=[e for e in result['events_rows'] if int(e['actual_closure'])>=0]
        self.assertTrue(contacts)
        self.assertLessEqual(abs(int(contacts[0]['deadline'])-int(contacts[0]['actual_closure'])),1)
        self.assertEqual(result['late_notices'],0)

    def test_newly_visible_threat_cannot_skip_reaction_delay(self):
        def field(t):
            return [] if t<50 else [[0,1,0,0,0,-80-2*(t-50),3,3,0,1,0,1,0,0,0,-2,1,0,0,0]]
        result,route=self.simulate(field,frames=180)
        self.assertGreaterEqual(int(result['events_rows'][0]['depart']),62)
        self.assertTrue(np.all(route[:62]==[0,-176]))

    def test_boundary_tangential_speed_is_not_pressure(self):
        results = []
        for speed in [.5, 1, 10]:
            result, route = self.simulate(lambda t: [self.box(1,-8,t*speed,0,speed),self.box(2,8,t*speed,0,speed)])
            self.assertEqual(result['events'], 0)
            self.assertTrue(np.all(route == [0,-176]))
            results.append(result['distance'])
        self.assertEqual(results, [0,0,0])

    def test_coherent_moving_refuge_is_followed_without_switches(self):
        result, route = self.simulate(lambda t: [self.box(1,-8+t*.25,0,.25,0),self.box(2,8+t*.25,0,.25,0)])
        self.assertEqual(result['events'], 0)
        self.assertGreater(result['following_frames'], 200)
        self.assertGreater(route[-1,0], 80)

    def test_single_intruder_requires_one_departure(self):
        def field(t):
            return [[0,1,0,0,0,-80-2*t,3,3,0,1,0,1,0,0,0,-2,1,0,0,-80-2*t]]
        result, _ = self.simulate(field)
        confirmed = [e for e in result['events_rows'] if int(e['actual_closure']) >= 0]
        self.assertEqual(len(confirmed), 1)
        self.assertGreaterEqual(int(confirmed[0]['early_tolerance']),20)
        # 选择晚出发不能把本来可提前完成的简单动作伪装成零帧操作窗口。

    def test_unreachable_cluster_has_no_effect(self):
        result, route = self.simulate(lambda t: [[0,1,0,0,170,100-t,3,3,0,1,0,1,0,0,0,-1,1,0,170,100-t]])
        self.assertEqual(result['events'], 0)
        self.assertTrue(np.all(route == [0,-176]))

    def test_landing_gap_includes_the_frames_when_the_volley_passes(self):
        result,route=self.simulate(
            lambda t:[[0,1,0,0,0,-80-2*t,3,3,0,1,0,1,0,0,0,-2,1,0,0,0]],frames=180)
        x,y=route[-1]
        moving=np.flatnonzero(np.linalg.norm(np.diff(route,axis=0),axis=1)>.01)
        settled=int(moving[-1])+1
        closest=min(np.hypot(x,y-(-80-2*t))-3 for t in range(settled,180))
        self.assertGreaterEqual(closest,7.9)
        self.assertEqual(result['late_notices'],0)

    def test_serial_parallel_column_is_selection_not_repeated_intrusion(self):
        def field(t):
            return [[0,i+1,0,0,0,-40-i*18-2*t,3,3,0,1,0,1,0,0,0,-2,1,0,0,0] for i in range(4)]
        result,_=self.simulate(field,frames=120)
        rows=[e for e in result['events_rows'] if int(e['actual_closure'])>=0]
        self.assertEqual(len(rows),1)
        self.assertEqual(int(rows[0]['stream_selection']),1)
        self.assertEqual(int(rows[0]['intruder_contacts']),0)

    def test_crossing_intruder_is_not_hidden_behind_parallel_column(self):
        def field(t):
            rows=[[0,i+1,0,0,0,-40-i*18-2*t,3,3,0,1,0,1,0,0,0,-2,1,0,0,0] for i in range(4)]
            rows.append([0,10,0,0,160-2*t,-176,3,3,0,1,0,1,0,0,-2,0,1,0,0,-176])
            return rows
        result,_=self.simulate(field,frames=120)
        rows=[e for e in result['events_rows'] if int(e['actual_closure'])>=0]
        self.assertTrue(any(int(e['intruder_contacts'])>0 and int(e['stream_selection'])==0 for e in rows))

    def test_subpixel_stable_point_is_not_used_as_normal_refuge(self):
        # 中央只有0.4宽的数学安定缝；出场保护提供60帧，必须去旁边宽区域。
        field=lambda t:[self.box(1,-2.2,0,0,0),self.box(2,2.2,0,0,0)]
        result,route=self.simulate(field,protection=lambda t:max(0,60-t))
        self.assertGreater(abs(route[-1,0]),5)
        self.assertEqual(result['margin_violation_frames'],0)

    def test_full_ring_is_recognized_but_horseshoe_gap_is_preserved(self):
        for full in [True,False]:
            angles=np.linspace(0,2*np.pi,48,endpoint=False) if full else np.linspace(np.pi/4,7*np.pi/4,48)
            def field(t):
                return [[0,i+1,0,0,(20+.2*t)*np.cos(a),(20+.2*t)*np.sin(a),2,2,0,1,0,1,0,0,.2*np.cos(a),.2*np.sin(a),1,0,0,0]
                        for i,a in enumerate(angles)]
            result,_=self.simulate(field,frames=180)
            self.assertEqual(bool(result['rings_rows']),full)
            if full:
                self.assertTrue(all(float(r['rms'])<1e-6 for r in result['rings_rows']))

    def test_sparse_ring_does_not_close_a_physically_open_stance(self):
        # 圆环经过自机半径，但相邻两条射线距自机约15坐标。
        # 环形外观不能凭空封死真实可长期停留的间隙。
        angles=np.linspace(0,2*np.pi,36,endpoint=False)+np.pi/36
        def field(t):
            return [[0,i+1,0,0,(150+.5*t)*np.cos(a),(150+.5*t)*np.sin(a),2,2,0,1,0,1,0,0,.5*np.cos(a),.5*np.sin(a),1,0,0,0]
                    for i,a in enumerate(angles)]
        result,route=self.simulate(field,frames=180)
        self.assertTrue(result['rings_rows'])
        self.assertEqual(result['events'],0)
        self.assertEqual(result['late_notices'],0)
        self.assertEqual(result['margin_violation_frames'],0)
        self.assertTrue(np.all(route==[0,-176]))

    def test_narrow_lane_between_ring_and_laser_is_followed(self):
        def field(t):
            rows=[[0,i+1,0,0,(171-.2*t)*np.cos(a),(171-.2*t)*np.sin(a),2,2,0,1,0,1,0,0,-.2*np.cos(a),-.2*np.sin(a),1,0,0,0]
                  for i,a in enumerate(np.linspace(0,2*np.pi,48,endpoint=False))]
            rows.append([0,1000,0,3,-192,-184+.2*t,0,384,0,10,0,1,1,0,0,4,0,0,-192,-184+.2*t])
            rows.extend([[0,1001+i,0,3,170,-200,0,64,90 if i<4 else 0,10,0,1,1,0,0,4,0,0,170,-200] for i in range(7)])
            return rows
        result,route=self.simulate(field,frames=180)
        self.assertEqual(result['events'],0)
        self.assertEqual(result['late_notices'],0)
        self.assertEqual(result['margin_violation_frames'],0)
        self.assertGreater(result['following_frames'],150)
        self.assertGreater(route[-1,1],-150)

    def test_known_reflection_is_predicted_before_child_exists(self):
        speed=getattr(self,'reflection_speed',12)
        states=[dict(id=1,x=4.,y=-176.,length=0.,angle=0.,pending=1)]
        birth=[]
        def field(t):
            if t:
                for s in list(states):
                    hx=s['x']+np.cos(s['angle'])*s['length']
                    if s['pending'] and hx>=192:
                        s['pending']=0;birth.append(t)
                        states.append(dict(id=2,x=float(np.float32(hx)),y=-176.,length=0.,angle=-np.pi,pending=0))
                for s in states:
                    if s['length']<128:s['length']=min(128,s['length']+speed)
                    else:s['x']=float(np.float32(s['x']+speed*np.cos(s['angle'])))
            rows=[]
            for s in states:
                x=float(np.float32(s['x']+.1*s['length']*np.cos(s['angle'])))
                rows.append([0,s['id'],0,3,x,-176,0,.8*s['length'],float(np.float32(s['angle']))*180/np.pi,10,0,int(s['length']>16),1,0,0,7,0,0,x,-176])
            return rows
        def hints(t):
            return [(s['id'],s['x'],s['y'],s['length'],128,s['angle'],speed,speed,0,7,0x400,s['pending']) for s in states]
        result,_=self.simulate(field,frames=120,lasers=hints)
        events=[e for e in result['events_rows'] if int(e['actual_closure'])>=0]
        self.assertEqual(len(events),1)
        self.assertGreaterEqual(result['first_reflection_prediction'],0)
        self.assertLess(result['first_reflection_prediction'],birth[0])
        self.assertGreaterEqual(int(events[0]['depart']),12)
        self.assertEqual(result['late_notices'],0)
        self.assertEqual(result['margin_violation_frames'],0)

    def test_fast_reflection_keeps_the_already_visible_parent_notice(self):
        self.reflection_speed=24
        self.test_known_reflection_is_predicted_before_child_exists()

    def test_area_can_shrink_away_from_player_without_any_movement(self):
        def field(t):
            rows=[self.box(1,-60,0,0,0),self.box(2,60,0,0,0)]
            rows.append([0,3,0,0,40,80-t*2,7,7,0,1,0,1,0,0,0,-2,1,0,40,80-t*2])
            return rows
        result,route=self.simulate(field,frames=240)
        self.assertTrue(np.all(route==[0,-176]))
        self.assertEqual(result['events'],0)
        self.assertEqual(result['late_notices'],0)

    def test_repeated_aimed_fire_does_not_force_a_prescribed_direction(self):
        bullets=[]
        def field(t):
            if t%60==0:
                x,y=self.live_position
                vx,vy=x,-80-y;length=np.hypot(vx,vy)
                bullets.append((10+t,x*0,-80,vx/length*3,-vy/length*3,t))
            rows=[self.box(1,-14,0,0,0),self.box(2,14,0,0,0)]
            for uid,x,y,vx,vy,born in bullets:
                age=t-born
                rows.append([0,uid,0,0,x+age*vx,y+age*vy,2,2,0,1,0,1,0,0,vx,vy,1,0,x,y])
            return rows
        result,route=self.simulate(field,frames=480)
        self.assertEqual(result['margin_violation_frames'],0)
        self.assertEqual(result['late_notices'],0)
        self.assertLess(np.abs(route[:,0]).max(),12)

    def test_late_departure_does_not_invent_an_extra_dodge_in_one_aimed_burst(self):
        bullets=[]
        def field(t):
            # 两段三连狙；控制器只在弹出生后看到它，不会拿到本列表的后续时刻。
            if t in [0,20,40,180,200,220]:
                source=np.array([0.,112.]);p=np.asarray(self.live_position)
                velocity=(p-source)/np.linalg.norm(p-source)*4.6
                bullets.append((10+t,source,velocity,t))
            return [[0,uid,0,0,*(source+v*(t-born)),5,5,0,1,0,1,0,0,*v,1,0,*source]
                    for uid,source,v,born in bullets if (source+v*(t-born))[1]>-240]
        result,route=self.simulate(field,frames=360)
        confirmed=[e for e in result['events_rows'] if int(e['actual_closure'])>=0
                   and int(e['executed']) and int(e['cause_id'])>=0]
        self.assertEqual(len(confirmed),2)
        self.assertEqual(result['late_notices'],0)
        self.assertEqual(result['margin_violation_frames'],0)

    def test_native_float_boundary_contacts(self):
        # 原生回调实测：1e-14左右的cos(pi/2)残差不能让自机站在恰好-半宽上。
        for radius,x,y in [(2,1.6544989526633e-14,-174.2000579834),
                           (3,1.9209819553199e-14,-173.72016906738),
                           (5,1.6520478087205e-14,-173.80018615723)]:
            row=np.array([0,1,0,2,x,y,radius,radius,0,1,0,1,0,0,0,0,0,0,x,y],dtype='f4')
            ptr=row.ctypes.data_as(ctypes.POINTER(ctypes.c_float))
            self.assertEqual(self.lib.refuge_hit(ptr,-radius,-176),1)
            self.assertEqual(self.lib.refuge_hit(ptr,-radius-.5,-176),0)

    def test_known_acceleration_is_not_extrapolated_as_constant_speed(self):
        def field(t):
            n=min(t,120);y=-100-.01*(n*(n+1)/2+(t-n)*n);vy=-.01*n
            return [[0,1,0,2,0,y,3,3,0,1,0,1,0,0,0,vy,1,0,0,y]]
        result,_=self.simulate(field,hints=lambda t:(1,0,-.01,max(0,120-t),0,0,-.01*min(t,120)))
        self.assertGreater(result['events'],0)

    def test_lua_laser_double_precision_is_preserved(self):
        row=np.array([0,1,0,3,0,96,0,640,270.00000068325,10,7,1,1,0,0,6,0,0,0,96],dtype='f8')
        pointer=row.ctypes.data_as(ctypes.POINTER(ctypes.c_double))
        self.assertEqual(self.lib.refuge_hit64(pointer,3,-176),1)
        self.assertEqual(self.lib.refuge_hit64(pointer,-3,-176),0)
        rounded=row.astype('f4')
        self.assertEqual(self.lib.refuge_hit(rounded.ctypes.data_as(ctypes.POINTER(ctypes.c_float)),3,-176),0)

    def test_visible_warning_links_to_later_laser_object(self):
        def field(t):
            if t<60:
                return [[0,1,15,3,0,-224,0,2400,90,6,0,0,3,0,0,8,60-t,1,0,-224]]
            return [[0,2,0,3,0,-224,0,300,90,10,0,1,1,0,0,8,0,0,0,-224]]
        result,_=self.simulate(field)
        events=[e for e in result['events_rows'] if int(e['actual_closure'])>=0]
        self.assertEqual(len(events),1)
        self.assertEqual(int(events[0]['actual_closure']),60)
        self.assertEqual(int(events[0]['warning']),60)

    def test_reading_includes_known_accelerating_bullets_starting_at_rest(self):
        starts=[(-8,-160),(0,-158),(8,-160)]
        accelerations=[(-x/210,(-176-y)/210) for x,y in starts]
        def field(t):
            n=min(t,20);integral=n*t-n*(n-1)/2
            return [[0,i+1,0,2,x+ax*integral,y+ay*integral,3,3,0,1,0,1,0,0,ax*n,ay*n,1,0,x,y]
                    for i,((x,y),(ax,ay)) in enumerate(zip(starts,accelerations))]
        def hints(t):return [(i+1,ax,ay,max(0,20-t),0,ax*min(t,20),ay*min(t,20)) for i,(ax,ay) in enumerate(accelerations)]
        result,_=self.simulate(field,hints=hints)
        self.assertGreater(float(result['events_rows'][0]['U']),5)

    def test_existing_immunity_is_observed_without_resetting_it(self):
        field=lambda t:[[0,1,0,0,0,-176,3,3,0,1,0,1,0,0,0,0,1,0,0,-176]]
        result,_=self.simulate(field,protection=lambda t:max(0,60-t))
        self.assertEqual(result['late_notices'],0)
        events=[e for e in result['events_rows'] if int(e['actual_closure'])>=0]
        self.assertEqual(len(events),1)
        self.assertEqual(int(events[0]['actual_closure']),60)

    def test_manual_checks_keep_their_own_player_position(self):
        self.lib.refuge_reset(36)
        for x in [0,10]:
            row=np.array([0,1,0,0,x,-176,3,3,0,1,0,1,0,0,0,0,0,0,x,-176],dtype='f8')
            self.lib.refuge_observe_at(row.ctypes.data_as(ctypes.POINTER(ctypes.c_double)),1,x,-176,1)
        output=(ctypes.c_double*2)()
        self.lib.refuge_step(20,-176,output)
        with tempfile.TemporaryDirectory(prefix='bossrush-phase-test-') as directory:
            prefix=Path(directory)/'test';self.lib.refuge_finish(str(prefix).encode())
            result=json.loads(prefix.with_suffix('.refuge.json').read_text())
            self.assertEqual(result['collision_frames'],1)
            hit=np.loadtxt(prefix.with_suffix('.hit_geometry.tsv'),ndmin=2)
            self.assertEqual(hit[0,1],0)

    def test_cover_masks_only_filter_volume_judgement(self):
        for shape,expected in [(0,1),(9,0)]:
            self.lib.refuge_reset(37)
            bullet=[0,1,2,shape,0,-176,3,3,0,1,0,1,0,0,0,0,0,0,0,-176]
            if shape==9:bullet=[0,1,2,9,0,-176,-3,-3,0,1,0,1,0,0,6,6,1,1,0,-176]
            mask=[0,1,101,10,0,-176,20,20,0,1,0,0,4,0,2,1,0,0,0,-176]
            rows=np.array([bullet,mask],dtype='f8')
            self.lib.refuge_observe(rows.ctypes.data_as(ctypes.POINTER(ctypes.c_double)),2)
            output=(ctypes.c_double*2)();self.lib.refuge_step(0,-176,output)
            with tempfile.TemporaryDirectory(prefix='bossrush-mask-test-') as directory:
                prefix=Path(directory)/'test';self.lib.refuge_finish(str(prefix).encode())
                result=json.loads(prefix.with_suffix('.refuge.json').read_text())
                self.assertEqual(result['collision_frames'],expected)

    def test_repeated_source_clock_does_not_replace_host_contact_clock(self):
        self.lib.refuge_reset(32)
        output=(ctypes.c_double*2)()
        for tick in range(8):
            row=np.array([tick//3,1,0,2,0,-176,2,2,0,1,0,int(tick in {1,3,6}),0,0,0,0,0,0,0,-176],dtype='f8')
            self.lib.refuge_observe_at(row.ctypes.data_as(ctypes.POINTER(ctypes.c_double)),1,0,-176,1)
            self.lib.refuge_step(0,-176,output)
        with tempfile.TemporaryDirectory(prefix='bossrush-clock-test-') as directory:
            prefix=Path(directory)/'test';self.lib.refuge_finish(str(prefix).encode())
            rows=prefix.with_suffix('.hits.tsv').read_text().splitlines()[1:]
            self.assertEqual([int(row.split()[0]) for row in rows],[1,3,6])

    def test_volume_push_out_is_fatal_and_contexts_stay_in_their_phase(self):
        self.lib.refuge_reset(37)
        volume=np.array([0,1,2,9,-174,0,-935,-21,90,5,0,1,0,0,660,44,.9,2/3,0,0],dtype='f8')
        context=np.array([0,1,202,15,-186,186,208,360,220,5,0,0,4,-208,360,0,0,192,-184,184],dtype='f8')
        pointer=lambda a:a.ctypes.data_as(ctypes.POINTER(ctypes.c_double))
        self.assertEqual(self.lib.refuge_hit64(pointer(volume),-184,184),0)
        self.assertEqual(self.lib.refuge_volume_hit(pointer(volume),pointer(context),-184,184),1)
        for far in [False,True]:
            r,c=volume.copy(),context.copy()
            if far:r[4]+=1000*2/3;c[6]+=1000;c[8]+=1000
            rows=np.stack([r,c])
            self.lib.refuge_observe_at(pointer(rows),2,-184,184,1)
        output=(ctypes.c_double*2)();self.lib.refuge_step(-184,184,output)
        with tempfile.TemporaryDirectory(prefix='bossrush-volume-phase-') as directory:
            prefix=Path(directory)/'test';self.lib.refuge_finish(str(prefix).encode())
            result=json.loads(prefix.with_suffix('.refuge.json').read_text())
            self.assertEqual(result['collision_frames'],1)
            self.assertTrue(prefix.with_suffix('.hit_context.tsv').read_text().strip())


if __name__ == '__main__': unittest.main()
