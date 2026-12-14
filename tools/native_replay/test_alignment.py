"""验证录像对照的观测边界、几何转换与原版输入桥接协议。"""
import ctypes
import json
from pathlib import Path
import socket
import struct
import subprocess
import tempfile
import unittest

import numpy as np

from align_refuge import canonical_rows, configure
from live_refuge import receive
from safety_horizons import load_scene


class AlignmentTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp=tempfile.TemporaryDirectory(prefix='native-replay-projection-test-')
        path=Path(cls.tmp.name)/'projection.dylib'
        subprocess.run(['clang++','-O2','-std=c++17','-ffp-contract=off','-dynamiclib',
                        str(Path(__file__).with_name('replay_projection.cpp')),'-lz','-o',str(path)],check=True)
        cls.lib,cls.ptr=configure(path)

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def life(self,points,active=1,metadata=0):
        self.lib.replay_projection_reset(33,0.)
        for t,y in enumerate(points):
            row=np.zeros((1,20));row[0,[1,3,5,6,7,11,13,17,18,19]]=[1,2,y,2,2,active,metadata,4,metadata,metadata]
            self.lib.replay_projection_observe(row.ctypes.data_as(self.ptr),1)
        out=(ctypes.c_double*6)();self.lib.replay_projection_point(0.,-176.,0,out)
        return list(out)[:3]

    def test_current_velocity_replaces_old_velocity_without_extrapolating_acceleration(self):
        self.assertEqual(self.life([-100,-104,-105]),[69.,120.,0.])
        self.assertEqual(self.life([-100,-104,-105,-106]),[68.,120.,0.])

    def test_age_or_unrelated_metadata_does_not_reveal_future_acceleration(self):
        self.assertEqual(self.life([-100,-104,-105],metadata=0),self.life([-100,-104,-105],metadata=999))

    def test_inactive_bullet_is_not_awakened_by_a_hidden_countdown(self):
        self.assertEqual(self.life([-100,-104,-105],active=0,metadata=1),[120.,120.,1.])

    def test_external_target_reports_a_feasible_departure(self):
        self.lib.replay_projection_reset(33, 1.)
        target = self.lib.replay_projection_target
        target.argtypes = [ctypes.c_double]*4 + [self.ptr]
        target.restype = None
        out = (ctypes.c_double*6)()
        target(0., -176., 0., -176., out)
        self.assertEqual(list(out[:4]), [120., 0., 0., 120.])
        target(0., -176., 8., -176., out)
        self.assertGreater(out[1], 0)
        self.assertGreaterEqual(out[2], 0)
        self.assertEqual(sum(out[1:4]), 120.)

    def test_conversion_preserves_raw_data_and_uses_native_player_footprint(self):
        raw=np.zeros((2,20));raw[:,1]=[9000,-1e12];raw[:,3]=[2,3];raw[:,6:8]=[2,3];raw[:,17]=99
        before=raw.copy();rows=canonical_rows(raw,10,{},0)
        np.testing.assert_array_equal(raw,before)
        np.testing.assert_array_equal(rows[:,6:8],[[3,4],[3,4]])
        np.testing.assert_array_equal(rows[:,3],[2,11]);self.assertEqual(rows[0,17],4)

    def test_local_region_clips_the_board_instead_of_counting_outside_space(self):
        self.lib.replay_projection_reset(33,0.)
        empty=np.zeros((0,20));self.lib.replay_projection_observe(empty.ctypes.data_as(self.ptr),0)
        out=(ctypes.c_double*6)();self.lib.replay_projection_region(0.,-208.,0,60,out)
        self.assertEqual(list(out)[1:3],[48.,24.]);self.assertLess(out[0],1225)
        self.lib.replay_projection_region(0.,-208.,80,60,out);self.assertEqual(out[5],1)

    def test_friendly_shots_and_hurt_targets_keep_their_actual_size(self):
        raw=np.zeros((3,20));raw[:,1]=[1,-2e12,-1e10];raw[:,3]=2
        raw[:,6:8]=[2,3];raw[:,11]=1;raw[:,12]=[0,4,5]
        raw[:,17]=[9,1,9];raw[1,18]=4_000_000_000
        rows=canonical_rows(raw,10,{},0)
        np.testing.assert_array_equal(rows[:,6:8],[[3,4],[2,3],[2,3]])
        np.testing.assert_array_equal(rows[:,17],[4,1,0])
        self.assertEqual(rows[1,18],4_000_000_000)
        from safety_horizons import contact,clearance
        self.assertFalse(contact(rows[1:],(0,0)).any())
        self.assertEqual(len(clearance(rows[1:],(0,0))),0)

    def test_protocol_reads_a_complete_message_and_rejects_a_truncated_one(self):
        a,b=socket.socketpair()
        with a,b:
            a.sendall(b'ab');a.sendall(b'cdef');self.assertEqual(receive(b,6),b'abcdef')
            a.sendall(b'x');a.shutdown(socket.SHUT_WR)
            with self.assertRaises(EOFError):receive(b,2)

    def test_range_audit_does_not_require_unrelated_stage_transition_frames(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp);scene=p/'scene';reference=p/'reference';scene.mkdir();reference.mkdir()
            columns='counter\tstage\tx100\ty100\tspell\tspell_flags\n'
            text=columns+'10\t3\t0\t43200\t0\t0\n11\t3\t0\t43200\t0\t0\n'
            (reference/'native-replay.tsv').write_text(text)
            (scene/'native-replay.tsv').write_text(text+'999\t5\t0\t43200\t0\t0\n')
            (scene/'native-scene-frames.tsv').write_text('stage\tcounter\tbullets\thalfx\thalfy\n3\t10\t0\t1\t1\n3\t11\t0\t1\t1\n')
            (scene/'native-scene.f64').write_bytes(struct.pack('<8d',10,0,-208,0,11,0,-208,0))
            frames,audit=load_scene(scene,reference,10,ranges=[(3,10,11)])
            self.assertEqual(len(frames),2);self.assertEqual(audit['trace_position_max_error'],0.)

    def test_disjoint_requested_ranges_may_have_a_gap_but_each_range_must_be_complete(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp);ticks=[10,11,20,21]
            (p/'native-scene-frames.tsv').write_text('stage\tcounter\tbullets\thalfx\thalfy\n'+
                ''.join(f'3\t{t}\t0\t1\t1\n' for t in ticks))
            (p/'native-scene.f64').write_bytes(b''.join(struct.pack('<4d',t,0,-208,0) for t in ticks))
            frames,_=load_scene(p,game=10,ranges=[(3,10,11),(3,20,21)])
            self.assertEqual(len(frames),4)
            with self.assertRaisesRegex(AssertionError,'Missing frames'):
                load_scene(p,game=10,ranges=[(3,10,21)])


if __name__=='__main__':unittest.main()
