"""Windows 与 macOS 双组评分口径、练习目录与归档验证。"""
import json
import tempfile
import unittest
from pathlib import Path

import numpy as np

from run_windows_difficulty import covered, selected, rotation_independent, measurements_complete
from score_refuge_difficulty import (motor, motor_cost, motor_score, safety_sight, timing_window,
                                     windows, ACTION_FIELDS, duration_factor, key_presses, press_cost,
                                     PAIRED_FIELDS, RATE_FIELDS, timing_steps, READING_FIELDS, reading_layers, reading_factors)
from score_windows_catalogue import (audit_run, can_reuse_contact, COLUMNS, SAFETY_COLUMNS,
                                    RISK_COLUMNS, ACTION_COLUMNS, READING_COLUMNS, PAIRED_COLUMNS, RATE_COLUMNS,
                                    SCHEMAS, measure, START)

ARCHIVE = Path(__file__).with_name('difficulty-windows')/'windows.npz'
MAC_ARCHIVE = Path(__file__).with_name('difficulty-macos')/'macos.npz'


class CatalogueTests(unittest.TestCase):
    def test_boundary_and_unrelated_shot_are_complementary(self):
        r=np.zeros((3,len(READING_FIELDS)))
        r[:,0:2]=1
        r[:,19]=.5
        r[1,25]=1
        r[2,26]=1
        rooms,local,*_=reading_layers(r)
        self.assertAlmostEqual(rooms[1],.06*rooms[0])
        self.assertEqual(local[1],local[0])
        self.assertAlmostEqual(local[2],.06*local[0])
        self.assertEqual(rooms[2],rooms[0])

    def test_room_motion_and_local_threats(self):
        b=np.zeros((9,len(READING_FIELDS)))
        b[:,19]=1
        b[1:6,19]=.6
        b[1:6,4]=.5
        b[2,20]=.7
        b[3,16]=.4
        b[4,17]=.4
        b[5,18]=.4
        b[6:,:2]=1
        b[7,7]=.2
        b[8,8]=.2
        rooms,local,*_=reading_layers(b)
        self.assertEqual(rooms[0]+local[0],0)
        self.assertGreater(rooms[1],0)
        self.assertGreater(rooms[2],rooms[1])
        # 交集的漏判、多报、重叠占比只供排查。不能再按交集变化额外收费。
        np.testing.assert_array_equal(rooms[3:6],rooms[1])
        np.testing.assert_array_equal(reading_factors(b).prod(axis=0)[3:6],
                                      reading_factors(b).prod(axis=0)[1])
        self.assertEqual(local[1],0)
        self.assertEqual(rooms[6],0)
        self.assertTrue(np.all(local[7:]>local[6]))

    def test_reading_is_multiplicative_and_uses_same_frames_for_both_modes(self):
        z=np.zeros((180,len(READING_COLUMNS)))
        reading=z[:,len(ACTION_COLUMNS):]
        reading[:,:2]=[2,1]
        reading[:,19]=.5
        reading[0,21]=reading[1,22]=reading[2,23]=.8
        reading[4,1]=.1
        reading[5,15]=.8
        reading[6,24]=.6
        reading[7,3]=.5
        factors=reading_factors(reading)
        v=factors.prod(axis=0)
        self.assertTrue(v[0]>v[1]>v[2]>v[3]>v[4])
        self.assertTrue(v[5]<v[3]<v[6] and v[7]>v[3])
        w=np.convolve(v,np.ones(120)/120,'valid')
        s=measure(z,0,len(z))
        self.assertAlmostEqual(s['score'][1],50*(.6*w.mean()+.4*w.max()))
        self.assertAlmostEqual(s['rooms_score']+s['local_score'],s['score'][1],places=3)
        self.assertEqual(s['score'][1],s['previous'][1])
        z[:,len(COLUMNS)+1:len(COLUMNS)+5]=.5
        self.assertEqual(s['score'],measure(z,0,len(z))['score'])
        reading[0,1]=3
        with self.assertRaises(ValueError):
            measure(z,0,len(z))

    def test_direction_press_duration_and_overlap(self):
        np.testing.assert_allclose(duration_factor([1,2,3,4,5,6,60]),[1,.73,.52,.37,.28,.25,.25])
        a=np.zeros((80,len(ACTION_FIELDS)))
        keys=a[:,2:].reshape(80,4,14)
        # 右键跨过上键短按，两个键的最紧时刻重合。无必要性和无时机风险均取消。
        for key,start,stop in [(3,10,30),(0,28,30),(2,40,42),(1,44,47)]:
            keys[start,key,:3]=[1,5,min(5,stop-start)]
            keys[stop,key,:3]=[-1,min(5,stop-start),5]
            keys[start,key,-1]=key!=2
        keys[[10,30],3,3:5]=[[.5,.5],[1,1]]
        keys[[28,30],0,3:5]=[[.25,.25],[1,1]]
        keys[40,2,3:5]=1
        events=key_presses(a)
        self.assertEqual([(e.direction,e.tick) for e in events],[(0,30),(3,30),(2,40),(1,44)])
        np.testing.assert_allclose([e.cost for e in events],[4*.73,1,0,0])
        fees=press_cost(len(a),events)
        self.assertEqual(np.count_nonzero(fees),1)
        self.assertAlmostEqual(fees[30],3.92)
        keys[60,0,0]=1
        self.assertTrue(key_presses(a)[-1].clipped)
        keys[70,0,0]=1
        with self.assertRaises(ValueError):
            key_presses(a)

    def test_combined_timing_consumes_two_frames_and_charges_once(self):
        z=np.zeros((120,len(PAIRED_COLUMNS)))
        a=z[:,len(RISK_COLUMNS):len(RISK_COLUMNS)+len(PAIRED_FIELDS)]
        right=a[:,2:len(ACTION_FIELDS)].reshape(120,4,14)[:,3]
        right[20,:3]=[1,5,5]
        right[20,-1]=1
        right[26,:3]=[-1,5,5]
        # 单端各偏移 1 帧没事，同时拉长和缩短 4 帧均产生碰撞。
        joint=a[:,len(ACTION_FIELDS):].reshape(120,4,10)[:,3]
        joint[20,2:4]=1
        e,=key_presses(a)
        self.assertEqual((e.down,e.up,e.tick),(0,0,26))
        self.assertAlmostEqual(e.length_timing,.6**4)
        self.assertAlmostEqual(e.cost,.6**4)
        z[:,len(RISK_COLUMNS)+len(PAIRED_FIELDS)+19]=.5
        score=measure(z,0,len(z))['score']
        self.assertAlmostEqual(score[0],100*.6**4)
        self.assertGreater(score[1],0)
        self.assertAlmostEqual(score[2],np.sqrt(score[0]*score[1]))
        right[20,-1]=0
        self.assertEqual(key_presses(a)[0].cost,0)
        joint[20,7]=1
        with self.assertRaises(ValueError):
            key_presses(a)

    def test_slow_motion_scales_each_tolerated_input_before_threshold_selection(self):
        # 两侧各容许一帧，W 分别为 2、4、8。低风险的第一档也可能重新成为最大值。
        depth=np.zeros((1,10))
        depth[0,2:4]=1
        def timing(rate):
            steps=timing_steps(np.full(20,rate),[10])
            return timing_window(depth,np.array([[5,5]]),steps=steps)[0][0]
        self.assertAlmostEqual(timing(1.),.8**4)
        self.assertAlmostEqual(timing(.5),.6**4)
        self.assertAlmostEqual(timing(.25),.2**4)
        self.assertAlmostEqual(timing(0.),.8**4)
        depth[0,:2]=.2
        self.assertAlmostEqual(timing(1.),.8**4)
        self.assertAlmostEqual(timing(.5),.2)
        depth[0,:2]=1
        self.assertEqual(timing(.25),1.)
        # 一帧常速和三帧三分之一速恰好达到免收阈值。
        rates=np.ones(20,dtype='f4')
        rates[10:13]=1/3
        depth[0]=[0,0,1,0,1,0,1,1,1,1]
        self.assertEqual(timing_window(depth,np.array([[5,5]]),steps=timing_steps(rates,[10]))[0][0],0)

    def test_slow_motion_at_both_edges_and_across_section_boundary(self):
        z=np.zeros((150,len(RATE_COLUMNS)))
        a=z[:,len(RISK_COLUMNS):len(RISK_COLUMNS)+len(RATE_FIELDS)]
        a[:,-1]=1
        a[20,2:5]=[1,5,5]
        a[20,15]=1
        a[30,2:5]=[-1,5,5]
        a[[20,30],7:9]=1
        a[20,len(ACTION_FIELDS)+2:len(ACTION_FIELDS)+4]=1
        self.assertEqual(key_presses(a),key_presses(a[:,:-1]))
        # 按下提前用第 19 帧，松开延后用第 30 帧。伸长一步得 2+4，缩短一步得 1+1。
        a[19,-1]=.5
        a[30,-1]=.25
        e,=key_presses(a)
        self.assertAlmostEqual(e.down,.7**4)
        self.assertAlmostEqual(e.up,.5**4)
        self.assertAlmostEqual(e.length_timing,.2**4)
        z[20,0]=1
        z[20,len(SAFETY_COLUMNS)+2:len(SAFETY_COLUMNS)+4]=1
        z[20,len(RISK_COLUMNS)-1]=1
        for mode in ('press','switch'):
            self.assertAlmostEqual(measure(z,20,140,mode=mode)['score'][0],100*.7**4)
        a[30,-1]=-1
        with self.assertRaises(ValueError):
            key_presses(a)

    def test_short_press_cannot_be_charged_twice_for_omission(self):
        a=np.zeros((30,len(PAIRED_FIELDS)))
        a[3,2:5]=[1,3,2]
        a[3,15]=1
        a[5,2:5]=[-1,2,5]
        a[3,len(ACTION_FIELDS)+1]=1
        self.assertEqual(key_presses(a)[0].length_timing,0)

    def test_pressed_key_crosses_segment_boundary(self):
        z=np.zeros((300,len(ACTION_COLUMNS)))
        a=z[:,len(RISK_COLUMNS):]
        right=a[:,2:].reshape(300,4,14)[:,3]
        right[10,:3]=[1,5,5]
        right[10,-1]=1
        right[40,:5]=[-1,5,5,1,1]
        a[-120:,:2]=1
        first=measure(z,0,30)
        rest=measure(z,30,300)
        other=measure(z,30,300,mode='switch')
        self.assertEqual(first['presses'],0)
        self.assertEqual(rest['presses'],rest['press_charged'])
        self.assertEqual(rest['presses'],1)
        self.assertEqual(rest['score'],other['previous'])
        self.assertEqual(rest['previous'],other['score'])
        self.assertEqual(other['score'][0],0)
        self.assertEqual(rest['score'][1],other['score'][1])
        self.assertEqual(rest['peak'],[1,100,0])
        self.assertAlmostEqual(rest['score'][2],np.sqrt(np.prod(rest['score'][:2])))
        self.assertGreater(rest['score'][2],.6*rest['avg'][2]+.4*rest['peak'][2])
        with self.assertRaises(ValueError):
            measure(z[:,:len(RISK_COLUMNS)],0,30,mode='press')

    def test_sight_deadline_and_linear_scale(self):
        z=np.zeros((40,14))
        v=np.zeros((40,8))
        v[:4,3]=[1,.75,.5,.25]
        v[16:20,4]=[1,.75,.5,.25]
        expected=np.zeros(40)
        expected[12:20]=np.arange(8,0,-1)/8
        np.testing.assert_allclose(safety_sight(z,v),2*expected)
        v[:]=0
        z[:,7]=.2
        a=windows(z,width=40,safety=v,urgency=expected,key_cost=np.zeros(40))
        self.assertAlmostEqual(a[1,0],150+100*expected.mean())
        self.assertEqual(a[2,0],0)
        with self.assertRaises(ValueError):
            key_presses(np.ones((3,len(ACTION_FIELDS)))*np.nan)

    def test_contiguous_timing_window(self):
        # 两侧同样紧时，保持原有的五档四次衰减。只有一边紧时要计入另一边容限。
        depth = np.zeros((9,10))
        depth[:5] = np.repeat(np.eye(5),2,axis=1)
        depth[5,1] = 1
        depth[6,0] = 1
        depth[7,0:2] = .2
        depth[7,2:4] = 1
        limits = np.full((9,2),5)
        timing,level,span = timing_window(depth,limits)
        np.testing.assert_allclose(timing,[1,.4096,.1296,.0256,.0016,.0625,.0625,.4096,0])
        np.testing.assert_equal(span[5:],[[5,0],[0,5],[1,1],[5,5]])
        np.testing.assert_equal(level[5:],[1,1,1,0])
        # 一侧只有两帧真实输入，后面被截断的偏移不能反复增加容限。
        limits[5,0] = 2
        timing,_,span = timing_window(depth,limits)
        np.testing.assert_equal(span[5],[2,0])
        self.assertAlmostEqual(timing[5],.8**4)

    def test_action_class_and_necessity(self):
        z = np.zeros((8,14))
        z[:,0] = 1
        z[1:4,1:3] = [[1,0],[0,1],[1,1]]
        risk = np.ones((8,13))
        risk[4,-1] = .5
        risk[5,-1] = 0
        risk[6,:10] = 0
        z[7,0] = 0
        np.testing.assert_allclose(motor_cost(z,risk),[1,4,4,4,.5,0,0,0])
        risk[0,9] = np.nan
        with self.assertRaises(ValueError):
            motor_cost(z,risk)

    def test_two_frame_archive_reproduces_old_costs(self):
        z = np.zeros((8, 14))
        z[:, 0] = 1
        z[1, 1] = z[2, 2] = 1
        risk = np.zeros((len(z), 6))
        risk[3, 4:] = 1
        risk[4, 0] = .5
        risk[5, 2] = 1
        risk[6, :4] = 1
        z[7, 1:3] = 1
        risk[7, :] = 1
        np.testing.assert_allclose(motor_cost(z,risk),
            [0,0,0,0,16/27,16/27,32/27,4])
        # 短按、急停、必要性都达到上限时，宽松的时机仍抵消整笔费用。
        risk[7, :4] = 0
        self.assertEqual(motor_cost(z,risk)[7], 0)
        risk[7, 1] = 1
        self.assertEqual(motor_cost(z,risk)[7], 4)
        risk.fill(0)
        z[:,1:3] = 0
        risk[:,1] = np.linspace(1,0,len(z))
        self.assertTrue(np.all(np.diff(motor_cost(z,risk)) < 0))
        risk[0,0] = 1.1
        with self.assertRaises(ValueError):
            motor_cost(z,risk)

    def test_motor_windows_are_raw_cost_sums(self):
        z = np.zeros((120,14))
        z[:, :3] = 1
        risk = np.ones((len(z),13))
        for width in (1,7,120):
            curve = windows(z,width,motor_risk=risk)
            np.testing.assert_allclose(curve[0], 4*width)
            np.testing.assert_equal(curve,windows(np.column_stack((z,risk)),width))
        z[:, 0] = 0
        self.assertEqual(windows(z,motor_risk=risk)[0,0], 0)

    def test_motor_score_is_linear_and_uncapped(self):
        np.testing.assert_allclose(motor_score(np.array([0,.25,1,2,2.4])),[0,25,100,200,240])
        z = np.zeros((120,len(RISK_COLUMNS)))
        z[30,0:2] = 1
        z[30,25:] = 1
        r = measure(z,0,len(z),trend=True)
        self.assertEqual(r['score'][0],400.)
        self.assertEqual((r['avg'][0],r['peak'][0],r['trend'][0][1]),(4.,4.,4.))
        raw = windows(z[:,:14],safety=z[:,17:25],motor_risk=z[:,25:])
        np.testing.assert_allclose(r['score'][1:],raw[1:,0],atol=.0005)

    def test_five_frame_archive_uses_original_switch_limits_for_subsegments(self):
        z = np.zeros((251,len(RISK_COLUMNS)))
        z[5:245:10,0:3] = 1
        z[5:245:10,-1] = 1
        z[5:245:10,34] = 1
        a = measure(z,5,245)
        self.assertAlmostEqual(a['score'][0],100*12*4*.1**4,places=3)
        self.assertEqual(a['precision'],10.)
        self.assertEqual(a['need'],6.)
        self.assertAlmostEqual(a['previous'][0],100*12*4*.0016,places=3)
        self.assertEqual((a['charged'],a['cancelled'],a['sensitive']),(24,0,24))
        z[5:245:20,-1] = 0
        b = measure(z,5,245)
        self.assertEqual((b['charged'],b['cancelled'],b['sensitive']),(12,12,24))
        z[5:245:10,25] = .5
        # F15 单独取一帧时，仍然使用同一份完整试验。统计边界不能改变这笔费用。
        self.assertEqual(measure(z,15,16)['score'][0],measure(z,10,21)['score'][0])

    def test_two_frame_archive_and_binary_comparison(self):
        z = np.zeros((240,len(SCHEMAS[3])))
        z[::10,0:2] = 1
        z[::10,4] = .5
        z[:,18] = .25
        z[::10,25] = .25
        a = measure(z,0,len(z))
        old = measure(z[:,:25],0,len(z))
        self.assertEqual(a['previous'][1:],old['score'][1:])
        self.assertEqual(a['previous'][0],24.)
        self.assertAlmostEqual(a['score'][0],12 * 4 * (2/3)**2 * .25,places=3)
        self.assertEqual(a['score'][1],old['score'][1])
        z[::10,25] = .75
        b = measure(z,0,len(z))
        self.assertGreater(b['score'][0],a['score'][0])
        self.assertEqual(b['previous'],a['previous'])
        self.assertEqual(b['sensitive'],a['sensitive'])
        self.assertEqual((b['charged'],b['cancelled']),(24,0))
        z[::20,25] = 0
        c = measure(z,0,len(z))
        self.assertEqual((c['charged'],c['cancelled']),(12,12))
        self.assertEqual(c['sensitive'],b['sensitive'])

    def test_fifth_frame_in_both_directions(self):
        cmd = np.zeros((24,8))
        cmd[6:,7] = 128
        cmd[6:,3] = 4*np.arange(18)
        cmd[6:,5] = cmd[6:,3]+4
        for shift in (5,6):
            bullets = np.array([[1,4*shift+1,0,1,1,0,0],[2,-1,0,1,1,0,0]])
            off = np.searchsorted([6,6+shift],np.arange(len(cmd)+1))
            _,risk = motor(dict(cmd=cmd,b=bullets,off=off,ls=[]),208,with_risk=True)
            np.testing.assert_equal(risk[6],[0]*8+[int(shift==5)]*2+[1,1,1])

    def test_omit_only_one_switch_then_resume_original_input(self):
        # F5 松开右键，F7 按左。F8 实测 x=16，漏松右键 x=24，持续右移 x=32，持续停下 x=20。
        cmd = np.zeros((24,8))
        cmd[:5,7] = 128
        cmd[7:,7] = 64
        cmd[:,5] = np.cumsum(np.where(cmd[:,7]==128,4,np.where(cmd[:,7]==64,-4,0)))
        cmd[1:,3] = cmd[:-1,5]
        for x,expected in [(19,[0,1,0]),(25,[0,0,1])]:
            sample = dict(cmd=cmd,b=np.array([[1,x,0,1,1,0,0]]),
                          off=np.searchsorted([8],np.arange(len(cmd)+1)),ls=[])
            z,risk = motor(sample,208,with_risk=True)
            np.testing.assert_equal(risk[5,-3:],expected)
            self.assertEqual(motor_cost(z,risk)[5]>0,x==25)

    def test_motor_uses_original_frames_speed_mode(self):
        # 右移一帧后松开方向键。第 3 帧出现的弹只威胁晚起步的路线。
        def delayed(top, focus, idle_focus, distance):
            cmd = np.zeros((6, 8))
            cmd[1, 7] = 128 | focus
            cmd[2:, 7] = idle_focus
            cmd[1:, 5] = cmd[2:, 3] = 2 if focus else (4.5 if top == 192 else 4)
            sample = dict(cmd=cmd, b=np.array([[1, -1-distance, 0, 1, 1, 0, 0]]),
                          off=np.array([0,0,0,0,1,1,1]), ls=[])
            return motor(sample,top)[1,4]
        self.assertEqual(delayed(192,4,0,4.5),.5)
        self.assertEqual(delayed(208,4,0,4.5),0)
        self.assertEqual(delayed(208,0,4,2),.5)
        self.assertEqual(delayed(208,0,4,2.01),0)

    def test_safety_vision_is_separate_from_motor(self):
        z = np.zeros((240,len(SAFETY_COLUMNS)),dtype='f4')
        z[::12,0] = 1
        z[:,6] = .3
        old = measure(z[:,:17],0,240)
        z[:,17] = .2
        no_pressure = measure(z,0,240)
        self.assertEqual(no_pressure['previous'][0],old['score'][0])
        self.assertLess(no_pressure['score'][0],old['score'][0])
        self.assertEqual(no_pressure['score'][1],0)
        z[:,18] = .25
        coupled = measure(z,0,240)
        z[:,17] = 0
        self.assertGreater(coupled['score'][1],measure(z,0,240)['score'][1])
        self.assertEqual(coupled['score'][0],no_pressure['score'][0])
        z[:,20] = .1
        early = measure(z,0,240)
        z[:,20:22] = [0,.1]
        late = measure(z,0,240)
        self.assertGreater(early['score'][1],late['score'][1])
        self.assertEqual(early['score'][0],late['score'][0])
        z[120:,24] = .02
        self.assertGreater(measure(z,120,240)['score'][1],measure(z,0,120)['score'][1])
        self.assertEqual(measure(z,0,120)['score'],late['score'])

    def test_successful_prediction_is_discounted_without_discounting_misses(self):
        z = np.zeros((3, 14))
        v = np.zeros((3, 8))
        v[:, 6:] = np.array([.01, .02, .10])[:, None]
        read = safety_sight(z, v)
        self.assertTrue(np.all(np.diff(read) > 0))
        self.assertLess(read[2], .12)
        self.assertLess(read[1], 2*read[0])
        z[:, [7, 10]] = .05
        z[:, [9, 12]] = .01
        miss = safety_sight(z, v*0)
        np.testing.assert_allclose(miss, safety_sight(z, v*0, previous=True))
        np.testing.assert_allclose(safety_sight(z, v), miss + read)

    def test_free_taps_share_cost_but_required_changes_keep_full_price(self):
        z = np.zeros((120, len(SAFETY_COLUMNS)))
        z[[20, 22, 24], 0] = 1
        burst = measure(z, 0, 120)
        self.assertEqual((burst['switches'],burst['sensitive']), (3,0))
        z[[20, 24], 1:3] = 1
        self.assertEqual(measure(z, 0, 120)['score'],burst['score'])
        spaced = np.zeros_like(z)
        spaced[[20, 32, 44], 0] = 1
        self.assertLess(burst['score'][0], measure(spaced, 0, 120)['score'][0])
        # 分别只有延用或停止试验、早晚一帧、早晚两帧触及余量。
        z[[20,22,24], [3,4,5]] = .5
        critical = measure(z, 0, 120)
        self.assertEqual((critical['sensitive'],critical['hold_only']), (2,1))
        self.assertLess(critical['score'][0],critical['previous'][0])
        z[20,3] = 0
        self.assertEqual(measure(z,0,120)['score'],critical['score'])
        z[20,4] = .5
        self.assertEqual(measure(z,0,120)['score'],measure(z,0,120)['previous'])

    def test_long_segment_preserves_peak_weight(self):
        z = np.zeros((9000,len(SAFETY_COLUMNS)))
        z[321:441,7] = .2
        s = measure(z,0,len(z))
        np.testing.assert_allclose(s['score'],.6*np.array(s['avg'])+.4*np.array(s['peak']),atol=.001)
        self.assertEqual(s['pos'][2],321)

    def test_adjustment_windows_are_independent_of_other_inputs(self):
        z = np.zeros((153, 14))
        z[[0, 1, 3, 6, 12, 24, 121, 123, 150], 0] = 1
        z[[1, 121], 4] = .5
        v = np.zeros((len(z),8))
        for width in (1, 9, 120):
            curve = windows(z, width, safety=v)
            for t, scores in enumerate(curve.T):
                s = slice(t,t+width)
                np.testing.assert_allclose(scores, windows(z[s],width,safety=v[s])[:,0], atol=1e-10)

    def test_safety_sidecar_required_only_for_new_archive(self):
        with tempfile.TemporaryDirectory() as folder:
            p=Path(folder)
            meta=p/'1.refuge.json'
            meta.write_text('{"frames":3}')
            np.zeros((3,17),'f4').tofile(p/'1.difficulty.f32')
            self.assertTrue(measurements_complete(p,1))
            meta.write_text('{"frames":3,"vision_schema":1}')
            self.assertFalse(measurements_complete(p,1))
            np.zeros((2,8),'f4').tofile(p/'1.vision.f32')
            self.assertFalse(measurements_complete(p,1))
            np.zeros((3,8),'f4').tofile(p/'1.vision.f32')
            self.assertTrue(measurements_complete(p,1))
            meta.write_text('{"frames":3,"vision_schema":1,"motor_schema":1}')
            self.assertFalse(measurements_complete(p,1))
            np.zeros((2,6),'f4').tofile(p/'1.motor.f32')
            self.assertFalse(measurements_complete(p,1))
            np.zeros((3,6),'f4').tofile(p/'1.motor.f32')
            self.assertTrue(measurements_complete(p,1))
            meta.write_text('{"frames":3,"vision_schema":1,"motor_schema":2}')
            self.assertFalse(measurements_complete(p,1))
            np.zeros((3,13),'f4').tofile(p/'1.motor.f32')
            self.assertTrue(measurements_complete(p,1))
            meta.write_text('{"frames":3,"vision_schema":1,"motor_schema":2,"action_schema":1}')
            self.assertFalse(measurements_complete(p,1))
            np.zeros((2,len(ACTION_FIELDS)),'f4').tofile(p/'1.actions.f32')
            self.assertFalse(measurements_complete(p,1))
            np.zeros((3,len(ACTION_FIELDS)),'f4').tofile(p/'1.actions.f32')
            self.assertTrue(measurements_complete(p,1))
            meta.write_text('{"frames":3,"vision_schema":1,"motor_schema":2,"action_schema":1,"reading_schema":1}')
            self.assertFalse(measurements_complete(p,1))
            np.zeros((2,len(READING_FIELDS)),'f4').tofile(p/'1.reading.f32')
            self.assertFalse(measurements_complete(p,1))
            np.zeros((3,len(READING_FIELDS)),'f4').tofile(p/'1.reading.f32')
            self.assertTrue(measurements_complete(p,1))
            meta.write_text('{"frames":3,"vision_schema":1,"motor_schema":2,"action_schema":2,"reading_schema":1}')
            self.assertFalse(measurements_complete(p,1))
            np.zeros((3,len(PAIRED_FIELDS)),'f4').tofile(p/'1.actions.f32')
            self.assertTrue(measurements_complete(p,1))
            meta.write_text('{"frames":3,"vision_schema":1,"motor_schema":2,"action_schema":3,"reading_schema":1}')
            self.assertFalse(measurements_complete(p,1))
            np.zeros((3,len(RATE_FIELDS)),'f4').tofile(p/'1.actions.f32')
            self.assertTrue(measurements_complete(p,1))

    def test_rotation_recheck(self):
        for level, boxes in [(35,4),(36,2),(37,4),(38,2),(39,2),(40,2),(41,2)]:
            data = dict(spec=dict(level=level), shapes={'2':boxes*200}, sampled_frames=200)
            self.assertTrue(rotation_independent(data))
            data['shapes']['2']+=1
            self.assertFalse(rotation_independent(data))
        self.assertTrue(rotation_independent(dict(spec=dict(level=33))))

    def test_attack_filter(self):
        rows = [dict(level=level, role=role, aggregate=aggregate) for level, role, aggregate in
                [(31, 'boss', False), (100, None, False), (29, 'road', False),
                 (40, 'boss', True), (40, 'boss', False), (41, 'mid', False),
                 (36, 'alternate', False), (36, 'lastspell', False)]]
        self.assertEqual(selected(rows), rows[4:])

    def test_missing_beam_hook(self):
        row = dict(complete=True, manual_classes={})
        self.assertTrue(covered(row))
        entry = dict(checks=1, unframed_active_records=32000)
        row['manual_classes']['@mod/GAME/th39/runtime.lua:894'] = entry
        self.assertFalse(covered(row))
        entry.update(checks=32000, unframed_active_records=0)
        self.assertTrue(covered(row))

    def test_common_end_is_exclusive(self):
        z = np.zeros((480, len(COLUMNS)), dtype='f4')
        z[240:, 0] = 1
        self.assertEqual(measure(z, 0, 240)['score'], [0, 0, 0])
        self.assertGreater(measure(z, 0, 480)['score'][0], 0)
        self.assertEqual(measure(z, 0, 480)['score'][1], 0)
        self.assertEqual(measure(z, 240, 480)['pos'][0], 240)
        self.assertIsNone(measure(z, 240, 240))
        self.assertEqual(measure(z, 0, 50)['avg'], measure(z, 0, 50)['peak'])
        self.assertEqual((START[3300015], START[3300001]), (660, 1950))

    def test_audit_uses_frame_sets(self):
        z = np.zeros((240, len(COLUMNS)), dtype='f4')
        z[[2, 5], 13] = 1
        z[40:45, 15] = 3
        z[40:44, 16] = 3
        info = dict(native_collision_ticks=[2, 4], shot_frames=0, other_damaged=0,
                    other_depleted=0, boss_damage=0, sourceTicks=0,
                    incomplete_plans=0, margin_violation_frames=0)
        stats = audit_run(z, info, 120, 200)
        self.assertEqual((stats['hits'], stats['diff'], stats['first']), (3, 2, 2))
        self.assertEqual((stats['warnings'], stats['timed'], stats['unknown']), (5, 4, 1))
        self.assertNotIn('direct_waves', stats)
        self.assertNotIn('period_matches', stats)
        info.update(direct_waves=8, fan_waves=1, stream_updates=5, stream_pulls=2, stream_turns=1,
                    beam_period=0, period_matches=8)
        updated = audit_run(z, info, 120, 200)
        self.assertEqual(updated['stream_updates'], 5)
        self.assertEqual((updated['beam_period'], updated['period_matches']), (0, 8))
        self.assertEqual(updated['full'], stats['full'])
        self.assertFalse(can_reuse_contact(37,z,info))
        info['native_collision_ticks']=[2,5]
        self.assertTrue(can_reuse_contact(37,z,info))
        for level in (39,41):
            self.assertFalse(can_reuse_contact(level,z,info))

    def test_trend_does_not_change_score(self):
        z = np.zeros((371, len(COLUMNS)), dtype='f4')
        z[171:291, 0] = 1
        z[40:160, 6] = .1
        for end in (31, 171, len(z)):
            stats = measure(z, 17, end, trend=True)
            samples = stats.pop('trend')
            self.assertEqual(stats, measure(z, 17, end))
            self.assertEqual(samples[0][0], 17)
            self.assertEqual(samples[-1][0], max(17, end-120))
            by_frame = {t: values for t, *values in samples}
            for i, pos in enumerate(stats['pos']):
                self.assertAlmostEqual(by_frame[pos][i], stats['peak'][i], delta=.006)

    def test_replay_scores_match_current_scale(self):
        page=(MAC_ARCHIVE.parent/'replay-effort.html').read_text(encoding='utf8')
        records=json.loads(page.split('<script id="records" type="application/json">',1)[1].split('</script>',1)[0])
        self.assertEqual(records['motorFactor'],motor_score(1))
        self.assertEqual(records['visionFactor'],50)
        for row in records['runs']+records['levels']+records['parts']:
            for model in ('press','switch'):
                stats=row[model]
                motor,vision,total=stats['score']
                self.assertAlmostEqual(motor,motor_score(.6*stats['avg'][0]+.4*stats['peak'][0]))
                self.assertAlmostEqual(total,np.sqrt(motor*vision))

    @unittest.skipUnless(ARCHIVE.is_file(),'没有 Windows 全库归档')
    def test_published_pairs(self):
        self.check_archive(ARCHIVE)

    @unittest.skipUnless(MAC_ARCHIVE.is_file(),'没有 macOS 全库归档')
    def test_macos_pairs(self):
        self.check_archive(MAC_ARCHIVE)

    def check_archive(self, archive):
        with np.load(archive,allow_pickle=False) as data:
            info=json.loads(data['manifest'].tobytes())
            rows=info['rows']
            cards=[r['card'] for r in rows]
            self.assertEqual(len(cards),info['expected'])
            self.assertEqual(len(cards)+len(info['excluded']),info['catalogue'])
            self.assertEqual(selected(cards+info['excluded']),cards)
            self.assertEqual(len(set(c['key'] for c in cards)),len(cards))
            self.assertIn(info['schema'], SCHEMAS)
            columns = SCHEMAS[info['schema']]
            self.assertEqual(info['columns'], columns)
            self.assertEqual(len(data.files),2*len(rows)+1)
            for row in rows:
                key=row['card']['key']
                for mode in ('run','shoot'):
                    with self.subTest(key=key,mode=mode):
                        z=data[f'{mode}_{key}']
                        audit=row[mode]
                        self.assertEqual(z.shape[1],len(columns))
                        if info['schema'] >= 2:
                            vision = z[:,len(COLUMNS):len(SAFETY_COLUMNS)]
                            self.assertTrue(np.all((vision >= 0) & (vision <= 1.00001)))
                            self.assertTrue(np.all(vision[:,6:8] + z[:,[7,10]] <= 1.00001))
                        if info['schema'] >= 3:
                            risk = z[:,len(SAFETY_COLUMNS):]
                            self.assertTrue(np.all((risk >= 0) & (risk <= 1)))
                        self.assertGreater(len(z),START.get(key,0))
                        self.assertTrue(np.isfinite(z).all())
                        self.assertTrue(np.all(z[:,16]<=z[:,15]))
                        self.assertEqual(audit['shot_frames']>0,mode=='shoot')
                        self.assertEqual(np.flatnonzero(z[:,13]).tolist(),audit.get('native_collision_ticks',[]))
                        if row['card']['level']==36:
                            self.assertGreater(audit['sourceTicks'],0)
                        if archive == MAC_ARCHIVE:
                            self.assertEqual(info['platform'], 'macOS')
                            self.assertEqual(audit['route_planner'], info['planner'])
                            self.assertEqual(audit['fingerprint'], info['current'])
                            self.assertFalse({'other_damaged','other_depleted','boss_damage'} & audit.keys())
                        elif row['card']['level'] in (39,41):
                            self.assertIn(audit['fingerprint'],(info['current'],info['previous_visual']))


if __name__ == '__main__':
    unittest.main()
