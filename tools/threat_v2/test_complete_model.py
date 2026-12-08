"""检验实际几何与物理关系，不用指定卡名或排名当作评分测试。"""
import tempfile
import unittest
from pathlib import Path
import numpy as np
from complete_model import Kernel,build,CompleteParameters,connected_width,summary,cost
from relative_motion import relative_cadence
from reachability import filter_unreachable


def primitive(ident=1,shape=2,x=0,y=0,a=4,b=1,angle=0,part=0,role=0):
    row=np.zeros(20,dtype=np.float32);row[[1,2,3,4,5,6,7,8,11,12]]=[ident,part,shape,x,y,a,b,angle,1,role]
    return row


class CompleteModelTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp=tempfile.TemporaryDirectory();cls.library=build(Path(cls.temp.name)/'kernel.dylib');cls.kernel=Kernel(cls.library)
    @classmethod
    def tearDownClass(cls):cls.temp.cleanup()
    def test_actual_rectangle_corner_and_rotation(self):
        row=primitive()
        self.assertAlmostEqual(self.kernel.lib.complete_distance(row,5,2,0),np.sqrt(2))
        row[8]=90
        self.assertAlmostEqual(self.kernel.lib.complete_distance(row,2,5,0),np.sqrt(2))
        self.assertAlmostEqual(self.kernel.lib.complete_distance(row,0,0,.75),-1.75)
    def test_taper_matches_source_inside_rule(self):
        row=primitive(shape=3,a=10,b=20);row[14:16]=[10,8]
        for x in np.linspace(-2,42,47):
            for y in np.linspace(-5,5,29):
                width=(x/10*4 if x<10 else 4 if x<30 else (40-x)/10*4)
                expected=0<x<40 and abs(y)<width
                d=self.kernel.lib.complete_distance(row,float(x),float(y),0)
                if abs(d)>1e-7:self.assertEqual(d<0,expected)
    def field(self,rows):
        rows=np.array(rows,dtype=np.float32);old=rows.copy();old[:,5]+=2
        return self.kernel.field((rows,old,np.ones(len(rows),dtype=np.float32)),np.array([0.]),CompleteParameters(y=0))
    def test_duplicate_parts_do_not_inflate_pressure(self):
        a=primitive(x=5,y=0);b=a.copy();b[2]=1
        np.testing.assert_allclose(self.field([a]),self.field([a,b]))
        b[1]=2
        self.assertGreater(self.field([a,b])[0,2],self.field([a])[0,2])
    def test_reading_is_local_velocity_not_origin(self):
        a=primitive(x=7);b=primitive(ident=2,x=-7)
        self.assertAlmostEqual(self.field([a,b])[0,4],0)
        far=primitive(ident=3,x=170,y=180)
        self.assertAlmostEqual(self.field([a,b,far])[0,4],0)
    def test_connected_gap_interpolates_surface_zero(self):
        np.testing.assert_allclose(connected_width(np.array([-1.,1.,3.,1.,-1.]),np.arange(5.)),[0,3,3,3,0])
    def test_local_reading_factor_does_not_borrow_quiet_frame(self):
        p=CompleteParameters();rows=np.zeros((4,6));rows[:,1]=100;rows[:2,0]=4;rows[2:,4]=84
        result=summary(rows,np.full(4,368.),p)
        self.assertLess(result['mean_score'],result['old_global_reading_aggregation'])
    def test_planner_cannot_jump_through_wall(self):
        costs=np.zeros((12,15));costs[:,7]=1e6;costs[:,10:]=-.1
        route=self.kernel.path(costs,3,3)
        self.assertTrue(np.all(route<7));self.assertLessEqual(abs(np.diff(route)).max(),3)
    def test_relative_speed_is_invariant_under_common_translation(self):
        bullets=np.array([[2.,-3.],[2.,-3.]])
        player=np.array([[0.,0.],[2.,0.]])
        original=relative_cadence(bullets,player,np.array([2.,2.]))
        shifted=relative_cadence(bullets+5,player+5,np.array([2.,2.]))
        np.testing.assert_allclose(original,shifted)
        self.assertGreater(original[0],original[1])
    def test_prediction_filter_preserves_pressure_and_collision_cost(self):
        random=np.random.default_rng(719);rows=np.array([primitive(i+1,x=random.uniform(-200,200),y=random.uniform(-250,250),angle=random.uniform(0,360)) for i in range(1000)])
        old=rows.copy();old[:,4:6]-=random.uniform(-6,6,(len(rows),2))
        frame=(rows,old,np.ones(len(rows),dtype=np.float32));x=np.arange(-184,185.)
        p=CompleteParameters(y=-176);full=self.kernel.field(frame,x,p)
        filtered=self.kernel.field(frame,x,p,cutoff=0,born=np.zeros(len(rows)+1))
        np.testing.assert_allclose(cost(full,x,p),cost(filtered,x,p),rtol=0,atol=1e-12)
    def test_laser_sliding_along_its_axis_has_no_false_sweep_speed(self):
        row=primitive(shape=3,x=-100,y=12,a=0,b=200);row[14:16]=[0,8]
        moving=row.copy();moving[4]-=60
        p=CompleteParameters(y=0);x=np.array([0.]);dt=np.array([1.],dtype=np.float32)
        still=self.kernel.field((row[None,:],row[None,:],dt),x,p)
        along=self.kernel.field((row[None,:],moving[None,:],dt),x,p)
        np.testing.assert_allclose(still,along,equal_nan=True)
    def test_laser_moving_across_its_axis_retains_real_sweep_speed(self):
        row=primitive(shape=3,x=-100,y=12,a=0,b=200);row[14:16]=[0,8]
        previous=row.copy();previous[5]+=8
        p=CompleteParameters(y=0);x=np.array([0.]);dt=np.array([1.],dtype=np.float32)
        still=self.kernel.field((row[None,:],row[None,:],dt),x,p)
        across=self.kernel.field((row[None,:],previous[None,:],dt),x,p)
        self.assertGreater(across[0,0],still[0,0]);self.assertGreater(across[0,3],still[0,3])
    def test_player_motion_parallel_to_laser_has_no_false_timing_cost(self):
        normal=np.array([[0.,1.],[0.,1.]])
        result=relative_cadence(np.zeros((2,2)),np.array([[4.5,0.],[0.,2.]]),[4,4],normals=normal)
        np.testing.assert_allclose(result,[0,.25])
    def filtered(self,rows,old=None):
        rows=np.asarray(rows,dtype=np.float32);old=rows.copy() if old is None else np.asarray(old,dtype=np.float32)
        return filter_unreachable([(rows,old,np.ones(len(rows),dtype=np.float32))],self.library,CompleteParameters(y=0,player_radius=0))
    def test_harmless_laser_outside_domain_is_removed_even_if_aabb_overlaps(self):
        row=primitive(shape=3,x=-204,y=118.26,a=0,b=640,angle=-10);row[14:16]=[0,8]
        old=row.copy();old[4]-=60;old[5]+=60*np.tan(np.deg2rad(10))
        # 延长轴线会在屏外越过y=0，激光的包围框也覆盖y=0；真实多边形不会碰到控制器横线。
        frames,audit,_=self.filtered([row],[old])
        self.assertEqual(len(frames[0][0]),0);self.assertEqual(audit['removed_objects'],1)
        field=self.kernel.field(frames[0],np.array([0.]),CompleteParameters(y=0,player_radius=0))
        self.assertEqual(field[0,0],0);self.assertEqual(field[0,2],0);self.assertEqual(field[0,3],0)
    def test_future_returning_bullet_retains_entire_trace(self):
        far=primitive(shape=0,y=30,a=1);near=far.copy();near[5]=0
        frames=[(far[None,:],far[None,:],np.ones(1,dtype=np.float32)),(near[None,:],far[None,:],np.ones(1,dtype=np.float32))]
        selected,audit,_=filter_unreachable(frames,self.library,CompleteParameters(y=0,player_radius=0))
        self.assertEqual([len(f[0]) for f in selected],[1,1]);self.assertEqual(audit['removed_parts'],0)
    def test_fast_crossing_between_samples_is_conservatively_kept(self):
        row=primitive(shape=0,y=-10,a=1);old=row.copy();old[5]=10
        selected,audit,_=self.filtered([row],[old])
        self.assertEqual(len(selected[0][0]),1);self.assertEqual(audit['removed_parts'],0)
    def test_tiny_off_grid_collision_is_kept(self):
        row=primitive(shape=0,x=.251,y=0,a=.001)
        selected,_,_=self.filtered([row]);self.assertEqual(len(selected[0][0]),1)
    def test_harmless_part_does_not_remove_dangerous_part_in_same_parent(self):
        safe=primitive(shape=0,y=20,a=1);danger=safe.copy();danger[2]=1;danger[5]=0
        selected,audit,_=self.filtered([safe,danger])
        self.assertEqual(selected[0][0][:,2].tolist(),[1]);self.assertEqual(audit['removed_parts'],1)
        self.assertEqual(audit['removed_objects'],0)
    def test_rotating_shape_is_kept_by_conservative_envelope(self):
        row=primitive(shape=2,y=8,a=10,b=1);old=row.copy();old[8]=180
        selected,_,_=self.filtered([row],[old]);self.assertEqual(len(selected[0][0]),1)
    def test_filter_preserves_every_actual_collision_on_the_domain(self):
        random=np.random.default_rng(20261208)
        rows=np.array([primitive(i+1,shape=i%2*2,x=random.uniform(-220,220),y=random.uniform(-30,30),a=random.uniform(.01,10),b=random.uniform(.01,10),angle=random.uniform(0,360)) for i in range(300)])
        old=rows.copy();old[:,4:6]-=random.uniform(-12,12,(len(rows),2))
        selected,_,_=self.filtered(rows,old);p=CompleteParameters(y=0,player_radius=0);x=np.arange(-184,184.01,.25)
        full=self.kernel.field((rows,old,np.ones(len(rows),dtype=np.float32)),x,p)
        reduced=self.kernel.field(selected[0],x,p)
        np.testing.assert_array_equal(full[:,1]<=0,reduced[:,1]<=0)
