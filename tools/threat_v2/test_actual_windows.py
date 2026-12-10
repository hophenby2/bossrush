"""实测按键窗口的几何与反应约束，独立于在线规划。"""
import gzip
from pathlib import Path
import struct
import tempfile
import unittest

import numpy as np
from actual_windows import audit


class ActualWindowTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.directory=tempfile.TemporaryDirectory(prefix='actual-window-tests-')
        cls.folder=Path(cls.directory.name)

    @classmethod
    def tearDownClass(cls):
        cls.directory.cleanup()

    def run_case(self,name,positions,keys,event,body):
        count=len(positions);route=np.column_stack([np.arange(count),positions]);commands=np.zeros((count,9))
        commands[:,0]=np.arange(count);commands[:,3:5]=positions;commands[:,5:7]=np.vstack([positions[1:],positions[-1:]])
        commands[:,7]=keys;commands[:,8]=1
        scene=self.folder/(name+'.gz')
        with gzip.open(scene,'wb') as f:
            for t,p in enumerate(positions):
                rows=body(t);f.write(struct.pack('<4d',t,*p,len(rows)));f.write(rows.astype('<f8').tobytes())
        return audit(scene,route,commands,[event],Path(__file__).with_name('refuge_kernel.cpp'),self.folder/(name+'.json'),33)['events']['0']

    def test_late_confirmation_does_not_zero_an_available_early_window(self):
        positions=np.tile([0.,-176.],(120,1));positions[51,0]=-2;positions[52:,0]=-4
        keys=np.zeros(120,dtype=int);keys[50:52]=68
        def body(t):
            r=np.zeros((1,20));r[0,[0,1,3,4,5,6,7,11,17]]=[t,1,2,0,-102-t,1,3,1,4];return r
        event=dict(depart=50,arrive=52,decision=50,executed=1,actual_closure=70,cause_id=1,warning=70)
        measured=self.run_case('known-bullet',positions,keys,event,body)
        # 最早12帧后反应，能提前38帧；延后19帧时，第一步在T70撞进膨胀后的框。
        self.assertEqual(measured['early'],38)
        self.assertEqual(measured['late'],18)

    def test_stop_uses_earlier_position_instead_of_teleporting_to_the_original_endpoint(self):
        positions=np.tile([0.,-176.],(240,1));positions[:31,0]=np.arange(-60,2,2)
        keys=np.zeros(240,dtype=int);keys[:30]=132
        event=dict(depart=30,arrive=30,decision=30,executed=1,actual_closure=60,cause_id=1,warning=60)
        measured=self.run_case('stop',positions,keys,event,lambda t:np.empty((0,20)))
        self.assertEqual(measured['early'],18)
        self.assertEqual(measured['late'],120)


if __name__=='__main__':unittest.main()
