import unittest
import gzip
import json
import tempfile
from pathlib import Path
import numpy as np
from score_refuge import event_weight, combine_encounters, confirmed_encounters,read_card


class ScoreTests(unittest.TestCase):
    def test_replanning_cannot_multiply_one_bullet_encounter(self):
        base={'actual_gap':12,'U':0,'depart':0,'arrive':3,'warning':120,
              'delay_tolerance':12,'actual_closure':10,'cause_id':1,'cause_part':0,
              'area_loss_fraction':.25}
        once=combine_encounters([base])
        repeated=combine_encounters([base,{**base,'depart':3,'arrive':6,'actual_closure':12}])
        self.assertEqual(len(once),len(repeated))
        self.assertEqual(event_weight(once[0]),event_weight(repeated[0]))
        self.assertEqual(len(combine_encounters([base,{**base,'actual_closure':100}])),2)
        self.assertEqual(len(combine_encounters([base,{**base,'cause_id':2}])),2)
    def test_event_modifiers_are_bounded(self):
        for gap in [0,.5,3,12,1000]:
            for u in [0,10,28,1000]:
                for warning in [0,12,36,1000]:
                    for delay in [0,3,12]:
                        event={'actual_gap':gap,'U':u,'depart':0,'arrive':3,
                               'warning':warning,'delay_tolerance':delay}
                        self.assertGreaterEqual(event_weight(event),1)
                        self.assertLessEqual(event_weight(event),12)

    def test_time_window_and_gap_are_secondary(self):
        base={'actual_gap':12,'U':0,'depart':0,'arrive':3,'warning':120,'delay_tolerance':12}
        self.assertGreater(event_weight({**base,'warning':18}),event_weight(base))
        self.assertGreater(event_weight({**base,'actual_gap':1}),event_weight(base))
        self.assertGreater(event_weight({**base,'delay_tolerance':0}),event_weight(base))

    def test_no_speed_or_source_scatter_field(self):
        event={'actual_gap':12,'U':0,'depart':0,'arrive':3,'warning':120,'delay_tolerance':12}
        self.assertEqual(event_weight(event),event_weight({**event,'speed':10000,'source_scatter':1e30}))

    def test_stream_label_alone_cannot_discount_difficulty(self):
        base={'actual_gap':24,'U':0,'depart':0,'arrive':3,'warning':120,'delay_tolerance':12}
        self.assertEqual(event_weight({**base,'stream_selection':1}),event_weight(base))
        self.assertEqual(event_weight({**base,'stream_selection':0}),event_weight(base))

    def test_area_loss_is_neither_a_threat_nor_a_difficulty_multiplier(self):
        base={'actual_gap':24,'U':0,'depart':0,'arrive':3,'warning':120,
              'delay_tolerance':12,'actual_closure':20,'cause_id':1,'cause_part':0,'executed':1}
        def load(event):return sum(event_weight(e) for e in confirmed_encounters([event]))
        self.assertEqual(load({**base,'actual_closure':-1,'area_loss_fraction':1}),0)
        self.assertEqual(load({**base,'executed':0,'area_loss_fraction':1}),0)
        self.assertEqual(load({**base,'area_loss_fraction':.001}),load({**base,'area_loss_fraction':1}))


class CaptureScoreTests(unittest.TestCase):
    def make_capture(self,root,counts):
        spec={'key':3300001,'level':33,'index':1,'name':'fixture','work':'fixture'}
        folder=root/'33/bossrush/User';folder.mkdir(parents=True);n=len(counts);total=sum(counts)
        capture={'spec':spec,'complete':True,'geometry_complete':True,'lifecycle_complete':True,
                 'feedback':True,'observation_only':False,'live_geometry_encoding':'float64',
                 'sampled_frames':n,'records':total,'active':total,'shapes':{'2':total} if total else {},
                 'native_collision_frames':0,'native_collision_ticks':[],'fingerprint':'fixture',
                 'seed':17,'sourceTicks':0,'ended':'card_end'}
        result={'frames':n,'events':0,'collision_frames':0,'late_notices':0,'margin_violation_frames':0,
                'position_margin':1,'following_frames':0,'distance':0}
        (folder/'3300001.capture.json').write_text(json.dumps(capture))
        (folder/'3300001.refuge.json').write_text(json.dumps(result))
        states=np.zeros((n,12),dtype='<f4');states[:,0]=np.arange(n);states[:,1]=counts
        states[:,2]=np.cumsum(counts);states[:,5]=-176;states[:,11]=np.arange(n)+1
        with gzip.open(folder/'3300001.frames.f32.gz','wb') as f:f.write(states.tobytes())
        for suffix,header in [('events.tsv','actual_closure\texecuted\tkind'),('identity.tsv','frame'),
                              ('late.tsv','frame'),('hits.tsv','frame\tobject_id'),('continuations.tsv','tick')]:
            (folder/f'3300001.{suffix}').write_text(header+'\n')
        (folder/'3300001.route.tsv').write_text('frame\tx\ty\n'+''.join(f'{t}\t0\t-176\n' for t in range(n)))
        (folder/'3300001.commands.tsv').write_text('tick\tkind\tevent\tx\ty\tnext_x\tnext_y\n'+
             ''.join(f'{t}\t0\t-1\t0\t-176\t0\t-176\n' for t in range(n)))
        return spec

    def test_no_active_geometry_is_missing_evidence_not_zero_difficulty(self):
        with tempfile.TemporaryDirectory() as directory:
            root=Path(directory);spec=self.make_capture(root,[0])
            row=read_card(root,spec)
            self.assertEqual(row['status'],'no_active_geometry')
            self.assertIsNone(row['score']);self.assertFalse(row['score_eligible'])

    def test_float32_cumulative_counter_above_two_to_the_24_is_checked_at_storage_precision(self):
        with tempfile.TemporaryDirectory() as directory:
            root=Path(directory);spec=self.make_capture(root,[8388608,8388609])
            row=read_card(root,spec)
            self.assertEqual(row['active_geometry_records'],16777217)
            self.assertTrue(row['score_eligible'])

    def test_legacy_report_metadata_does_not_change_capture_identity(self):
        with tempfile.TemporaryDirectory() as directory:
            root=Path(directory);spec=self.make_capture(root,[1])
            enriched={**spec,'frames':1800,'policies':{'old_score':999},'meta':{'ended':'window'}}
            self.assertTrue(read_card(root,enriched)['score_eligible'])
            with self.assertRaisesRegex(AssertionError,'采样条目'):
                read_card(root,{**enriched,'index':2})

    def test_declared_duration_alias_is_checked_without_accepting_conflicting_durations(self):
        with tempfile.TemporaryDirectory() as directory:
            root=Path(directory);spec=self.make_capture(root,[1])
            path=root/'33/bossrush/User/3300001.capture.json'
            capture=json.loads(path.read_text());capture['spec']['declared_duration']=3600
            path.write_text(json.dumps(capture))
            self.assertTrue(read_card(root,{**spec,'duration':3600})['score_eligible'])
            with self.assertRaisesRegex(AssertionError,'采样条目'):
                read_card(root,{**spec,'duration':1800})
            with self.assertRaisesRegex(AssertionError,'声明时长冲突'):
                read_card(root,{**spec,'duration':1800,'declared_duration':3600})


if __name__=='__main__':unittest.main()
