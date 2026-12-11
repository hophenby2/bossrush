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
        cls.lib.refuge_motion_sample.argtypes=[ctypes.c_int]+[ctypes.c_double]*3+[ctypes.c_uint,ctypes.POINTER(ctypes.c_double)]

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
        self.assertEqual(result['illegal_motion_frames'], 0)
        return result, route

    @staticmethod
    def box(id, x, y, vx, vy):
        return [0,id,0,2,x,y,2,10000,0,1,0,1,0,0,vx,vy,1,0,x,y]

    def test_known_direct_fire_profile_restores_output_without_real_shots(self):
        # 超时采样只有已知主炮定义，没有实际发射自机弹；两侧都应回到能输出的宽区。
        for side in (-1,1):
            with patch.dict(os.environ,{'BOSSRUSH_REFUGE_AREA_X':str(side*140),
                                       'BOSSRUSH_REFUGE_AREA_Y':'-176'}):
                def field(t):
                    x,y=self.live_position
                    return [[t,10,256,2,x,y,1,2,0,4,1,1,6,0,0,12,0,0,1,4],
                            [t,11,32,2,0,80,12,12,0,2,0,1,5,0,0,0,0,0,0,0]]
                result,route=self.simulate(field,frames=180)
            # 开局整位后，输出代价不能永久为0而把自机留在预设边角。
            self.assertLess(abs(route[-1,0]),20)
            self.assertEqual(result['margin_violation_frames'],0)

    def test_waiting_plan_is_cancelled_when_observed_bullet_stops_short(self):
        # 最初匀速预测会触及自机，反应等待结束前实际已停在远处。
        # 应根据新速度0撤掉待执行动作，不能照旧警报时刻移动。
        def field(t):
            y=-60-6*min(t,8)
            return [[0,1,0,0,0,y,3,3,0,1,0,1,0,0,0,-6 if t<8 else 0,1,0,0,y]]
        result,route=self.simulate(field,frames=100)
        np.testing.assert_array_equal(route,np.tile([0,-176],(100,1)))
        self.assertEqual(result['late_notices'],0)
        self.assertFalse(any(int(e['executed']) for e in result['events_rows']))

    def test_observation_recording_preserves_the_actual_route(self):
        from finalize_recorded_view import verify_scene
        field=lambda t:[[0,1,0,0,120,100-t,2,2,0,1,0,1,0,0,0,-1,1,0,0,0]]
        _,expected=self.simulate(field,frames=18)
        with tempfile.TemporaryDirectory(prefix='refuge-scene-test-') as directory:
            scene=Path(directory)/'observations.gz'
            with patch.dict(os.environ,{'BOSSRUSH_REFUGE_OBSERVATIONS':str(scene)}):
                _,actual=self.simulate(field,frames=18)
            np.testing.assert_array_equal(actual,expected)
            route=np.column_stack([np.arange(len(actual)),actual])
            self.assertEqual(verify_scene(scene,route),len(actual))
            route[4,1]+=1
            with self.assertRaises(AssertionError):verify_scene(scene,route)

    def test_a_route_that_opens_after_reaction_wait_is_not_discarded(self):
        # 左侧弹墙先经过，随后留下宽区。胖来弹使旧墙内侧也不能落脚，
        # 必须在通道开放后越过x=-8；不以某个精确落点或固定高度代替时序检查。
        def field(t):
            return [[0,1,0,0,0,-80-2*t,9,9,0,1,0,1,0,0,0,-2,1,0,0,0],
                    [0,2,0,2,-8,-156-2*t,2,30,0,1,0,1,0,0,0,-2,1,0,0,0],
                    [0,3,0,2,16,-176,8,10000,0,1,0,1,0,0,0,0,1,0,0,0]]
        result,route=self.simulate(field,frames=120)
        self.assertEqual(result['late_notices'],0)
        self.assertEqual(result['margin_violation_frames'],0)
        self.assertLess(route[-1,0],-8)
        self.assertTrue(np.all(route[:25,0]>-6))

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
        # 168不保证可由原版固定速度的整数帧精确到达；不能靠末帧任意减速凑数。
        self.assertLessEqual(np.linalg.norm(route[-1]-[168,-176]),1)
        self.assertEqual(result['setup_complete'],1)
        self.assertGreater(result['setup_frames'],168/4.5)
        self.assertEqual(result['events'],0)

    def test_original_input_speeds_and_bounds(self):
        sample=self.lib.refuge_motion_sample;out=(ctypes.c_double*2)()
        for level,slow,fast,top in [(29,2,4,208),(30,2,4,208),(32,1.6,4,208),(33,2,4.5,192)]:
            sample(level,1,0,-176,128|4,out)
            self.assertAlmostEqual(out[0],slow,places=4)
            sample(level,1,0,-176,128,out)
            self.assertAlmostEqual(out[0],fast,places=4)
            sample(level,.5,0,-176,128|4,out)
            self.assertAlmostEqual(out[0],slow/2,places=4)
            sample(level,1,184,top,16|128,out)
            np.testing.assert_allclose(out,[184,top],atol=1e-5)
        sample(33,1,0,-176,16|128|4,out)
        np.testing.assert_allclose(out,[1.41,-174.59],atol=1e-8)

    def test_distant_space_does_not_override_an_adjacent_persistent_stop(self):
        def field(t):
            return [self.box(1,-16,0,0,0),self.box(2,48,0,0,0),
                    [0,3,0,0,0,-80-2*t,3,3,0,1,0,1,0,0,0,-2,1,0,0,0]]
        result,route=self.simulate(field,frames=180)
        # 大小参与择位后可以在当前通道内居中；8像素是旧最近点偏好，
        # 不是物理限制。真正要防的是为远处空区越过两面墙或无故向上逃。
        self.assertGreaterEqual(route[:,0].min(),-13)
        self.assertLessEqual(route[:,0].max(),45)
        self.assertLessEqual(np.abs(route[:,1]+176).max(),4)
        self.assertEqual(result['events'],1)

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

    def test_a_nearby_crack_does_not_hide_the_reachable_wide_opening(self):
        # 同一向下移动的弹墙：x=0..4只有一条细缝，x=20..52是宽通道。
        # 单纯最短路会移到x=2；当前必须比较整条路线及停留段的操作空间。
        def field(t):
            y=-60-2*t
            return [[0,i,0,2,x,y,a,2,0,1,0,1,0,0,0,-2,1,0,x,y]
                    for i,x,a in [(1,-100,100),(2,12,8),(3,136,84)]]
        result,route=self.simulate(field,frames=160)
        self.assertEqual(result['margin_violation_frames'],0)
        self.assertEqual(result['late_notices'],0)
        self.assertGreater(route[80,0],20)
        self.assertLess(route[80,0],52)
        self.assertLess(np.linalg.norm(route[-1]-[0,-176]),60)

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
        # 60帧档可在首帧就形成计划；反应12帧包含在等待里，不能在实际起步时重算。
        self.assertLess(int(e['depart']),45)
        self.assertTrue(np.all(route[:12]==[0,-176]))

    def test_hidden_start_time_cannot_anticipate_an_unannounced_wakeup(self):
        # 第12帧无预警启动，距接触不足12帧。未知倒计时不能被偷读，
        # 应如实记录反应不足，不能用隐藏状态豁免。
        def field(t):
            age=max(0,t-11);v=-2 if age else 0
            return [[0,1,0,0,0,-154-2*age,3,3,0,1,0,1,0,0,0,v,1,0,0,-154-2*age]]
        def installed(t):
            if t<12:return (1,0,0,0,-2,1,0,0,0,12-t)
            return (1,0,-2,0,0,30,0,0,-1,1)
        result,route=self.simulate(field,frames=70,base_hints=installed)
        plain,plain_route=self.simulate(field,frames=70)
        np.testing.assert_array_equal(route,plain_route)
        self.assertEqual(result['events_rows'],plain['events_rows'])
        self.assertGreater(result['late_notices'],0)
        self.assertTrue(np.all(route[:12]==[0,-176]))

    def test_hidden_deceleration_does_not_change_the_observed_velocity_plan(self):
        # 减速只能在发生后被观测；不再要求事前精确到1帧的到达时间。
        def state(t):
            n=min(t,16)
            distance=9.5*t-.3125*(n*t-n*(n-1)/2)
            return -distance,9.5-.3125*n
        def field(t):
            y,v=state(t)
            return [[0,1,0,0,0,y,3,3,0,1,0,1,0,0,0,-v,1,0,0,y]]
        result,route=self.simulate(field,frames=120,
            hints=lambda t:(1,0,.3125,max(0,16-t),-1,0,-state(t)[1]))
        plain,plain_route=self.simulate(field,frames=120)
        np.testing.assert_array_equal(route,plain_route)
        self.assertEqual(result['events_rows'],plain['events_rows'])
        contacts=[e for e in result['events_rows'] if int(e['actual_closure'])>=0]
        self.assertTrue(contacts)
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
        result,route=self.simulate(field,frames=120,base_hints=hint)
        plain,plain_route=self.simulate(field,frames=120)
        np.testing.assert_array_equal(route,plain_route)
        self.assertEqual(result['events_rows'],plain['events_rows'])
        contacts=[e for e in result['events_rows'] if int(e['actual_closure'])>=0]
        self.assertTrue(contacts)
        # 半速突然切全速不可事先读取；反应不足与无隐藏参数运行一致。
        self.assertEqual(result['late_notices'],plain['late_notices'])

    def test_observed_speed_change_replans_without_hidden_acceleration(self):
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
        result,route=self.simulate(field,frames=240,base_hints=hint)
        plain,plain_route=self.simulate(field,frames=240)
        np.testing.assert_array_equal(route,plain_route)
        self.assertEqual(result['events_rows'],plain['events_rows'])
        contacts=[e for e in result['events_rows'] if int(e['actual_closure'])>=0]
        self.assertTrue(contacts)
        # 不能预知45帧后的变速，也不要求匀速预测精确命中真实加速轨迹的接触帧。
        self.assertGreaterEqual(int(contacts[0]['decision']),45)
        self.assertEqual(result['late_notices'],0)

    def test_newly_visible_threat_cannot_skip_reaction_delay(self):
        def field(t):
            return [] if t<50 else [[0,1,0,0,0,-80-2*(t-50),3,3,0,1,0,1,0,0,0,-2,1,0,0,0]]
        result,route=self.simulate(field,frames=180)
        self.assertGreaterEqual(int(result['events_rows'][0]['depart']),62)
        self.assertTrue(np.all(route[:62]==[0,-176]))

    def test_newly_visible_boundary_uses_reaction_and_weighted_escape(self):
        # 有限弹墙向板底逼近：跟随不能绕过反应等待，也不能强制骑到墙与板底的细缝。
        def field(t):
            return [[0,1,0,2,0,-168-.25*t,30,2,0,1,0,1,0,0,0,-.25,1,4,0,0]]
        result,route=self.simulate(field,frames=140)
        np.testing.assert_array_equal(route[:12],np.tile([0,-176],(12,1)))
        self.assertEqual(result['late_notices'],0)
        self.assertEqual(result['margin_violation_frames'],0)
        self.assertGreater(abs(route[-1,0]),32)

    def test_invalidated_source_cell_can_depart_into_a_certified_region(self):
        # 已见静止弹开始有判定，当前位置仍无实际容错接触，但单元覆盖余量已失效。
        # 不能因入口没有等待窗口而原地卡死；新执行位置必须进入认证自由区。
        def field(t):
            return [[0,1,0,2,4.46,-173.86,3,3,0,1,0,int(t>=31),0,-1,0,0,1,0,4.46,-173.86]]
        result,route=self.simulate(field,frames=70)
        self.assertEqual(result['late_notices'],0)
        self.assertEqual(result['margin_violation_frames'],0)
        self.assertLess(route[-1,0],-1)

    def test_boundary_tangential_speed_is_not_pressure(self):
        results = []
        for speed in [.5, 1, 10]:
            result, route = self.simulate(lambda t: [self.box(1,-8,t*speed,0,speed),self.box(2,8,t*speed,0,speed)])
            self.assertEqual(result['events'], 0)
            self.assertTrue(np.all(route == [0,-176]))
            results.append(result['distance'])
        self.assertEqual(results, [0,0,0])

    def test_safe_parallel_column_does_not_cause_recentering(self):
        # 单侧仍有宽区，且弹列在±1°完整外推带之外，不应为了居中而移动。
        result,route=self.simulate(lambda t:[self.box(1,12,-2*t,0,-2)],frames=180)
        self.assertEqual(result['events'],0)
        self.assertEqual(result['distance'],0)
        self.assertTrue(np.all(route==[0,-176]))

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
        early=int(confirmed[0]['early_tolerance']);late=float(confirmed[0]['delay_tolerance'])
        self.assertGreater(early,0);self.assertGreater(late,0)
        self.assertGreaterEqual(early+late,32)
        # 同一个宽操作窗口可分布在实际起步时刻的两侧；不能只量提前部分，
        # 也不能选择晚出发后把本来可提前完成的简单动作伪装成零帧窗口。

    def test_an_isolated_straight_bullet_does_not_cause_a_long_diagonal_detour(self):
        for x,y,vx,vy in [(0,-80,0,-2),(-96,-176,2,0)]:
            def field(t):
                return [[0,1,0,0,x+vx*t,y+vy*t,3,3,0,1,0,1,0,0,vx,vy,1,0,x,y]]
            result,route=self.simulate(field,frames=150)
            travel=np.linalg.norm(np.diff(route,axis=0),axis=1).sum()
            # 二维区域允许任一合法方向；修正域要求与弹体保持余量。
            # 总路程限制在一个20像素邻域内，防止为单颗弹绕远或连续漂移。
            self.assertLessEqual(travel,20)
            self.assertEqual(result['late_notices'],0)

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
        # 操作容错统一为1；旧测试要求走到8坐标的“舒适”距离，反而
        # 强迫程序进入安全缝后继续走。这里核对真实容错与经过后的缝宽记录。
        self.assertGreaterEqual(closest,1.-1e-5)
        self.assertEqual(result['margin_violation_frames'],0)
        event=next(e for e in reversed(result['events_rows']) if int(e['executed']))
        arrival=int(event['arrive']);edges=[]
        times=np.arange(arrival,min(len(route),arrival+15))
        offsets=np.array([(dx,dy) for dx in [-1,0,1] for dy in [-1,0,1]])
        for axis in range(2):
            for sign in [-1,1]:
                distances=np.arange(.25,32.01,.25)
                probes=np.repeat(route[times,None,:],len(distances),axis=1)
                probes[:,:,axis]+=sign*distances
                centers=np.column_stack([np.zeros(len(times)),-80-2*times])
                delta=probes[:,:,None,:]+offsets[None,None,:,:]-centers[:,None,None,:]
                occupied=np.any(np.sum(delta*delta,axis=-1)<9,axis=(0,2))
                hits=np.flatnonzero(occupied)
                edges.append(float(distances[hits[0]]-.25) if len(hits) else 32.)
        self.assertEqual(float(event['actual_gap']),min(sum(edges[:2]),sum(edges[2:])))
        # 提前完成移动时，落脚后15帧可能还没有弹经过，64是合法的测量上限。
        # 用独立圆形几何核验记录，不强迫控制器等到狭窄时刻才离开。
        self.assertEqual(result['late_notices'],0)

    def test_serial_parallel_column_is_selection_not_repeated_intrusion(self):
        def field(t):
            return [[0,i+1,0,0,0,-40-i*18-2*t,3,3,0,1,0,1,0,0,0,-2,1,0,0,0] for i in range(4)]
        result,_=self.simulate(field,frames=120)
        rows=[e for e in result['events_rows'] if int(e['actual_closure'])>=0]
        self.assertEqual(len(rows),1)
        self.assertEqual(int(rows[0]['stream_selection']),1)
        self.assertEqual(int(rows[0]['intruder_contacts']),0)

    def test_uncertainty_avoids_close_column_without_fabricating_a_contact(self):
        # x=5的近弹列会被扩大的方向误差带覆盖，允许小幅退让。
        # 这不能变成向发弹源的大绕路，也不能伪造实测接触来计必要操作。
        def field(t):
            return [[0,i+1,0,0,5,20-2*(t-i*8),2,2,0,1,0,1,0,0,0,-2,1,0,5,20]
                    for i in range(40) if i*8<=t<i*8+130]
        result,route=self.simulate(field,frames=360)
        np.testing.assert_array_equal(route[:,1],np.full(360,-176))
        self.assertLess(route[:,0].min(),0)
        self.assertGreaterEqual(route[:,0].min(),-6)
        self.assertLessEqual(route[:,0].max(),0)
        self.assertEqual(result['late_notices'],0)
        self.assertFalse(any(int(e['actual_closure'])>=0 for e in result['events_rows']))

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

    def test_accelerating_bullet_replans_from_updated_observations(self):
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

    def test_reading_includes_observed_bullets_that_started_at_rest(self):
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
