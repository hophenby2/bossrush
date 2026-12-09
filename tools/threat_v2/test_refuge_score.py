import unittest
import gzip
import json
import tempfile
from pathlib import Path
import numpy as np
from score_refuge import event_weight, combine_encounters, confirmed_encounters,read_card,peak_operations


class PeakOperationTests(unittest.TestCase):
    def event(self,tick,work=1):
        return {'actual_gap':12,'U':0,'depart':tick,'arrive':tick+3,
                'delay_tolerance':12,'route_work':work}

    def test_idle_padding_cannot_dilute_peak_score(self):
        events=[self.event(150),self.event(170),self.event(190)]
        for window in [60,120]:
            short=peak_operations(events,240,window)
            long=peak_operations(events,24000,window)
            self.assertEqual(short['score'],long['score'])
            self.assertEqual(short['necessary_operations'],3)

    def test_full_length_half_open_window_not_rounded_seconds(self):
        events=[self.event(59),self.event(60),self.event(119)]
        peak=peak_operations(events,180,60)
        self.assertEqual(peak['necessary_operations'],2)
        self.assertEqual(peak['end_frame_exclusive']-peak['start_frame'],60)

    def test_one_and_two_second_peaks_are_independent(self):
        events=[self.event(t) for t in [20,21,22,200,250,300,310]]
        one=peak_operations(events,420,60);two=peak_operations(events,420,120)
        self.assertEqual(one['necessary_operations'],3)
        self.assertEqual(two['necessary_operations'],4)
        self.assertLess(one['start_frame'],two['start_frame'])

    def test_weight_peak_and_count_peak_are_not_conflated(self):
        events=[self.event(10,10),*[self.event(t,.01) for t in [200,201,202]]]
        peak=peak_operations(events,360,60)
        self.assertEqual(peak['necessary_operations'],1)
        self.assertEqual(peak['maximum_count'],3)
        self.assertEqual(peak['encounter_indices'],[0])

    def test_merged_event_uses_first_actual_departure(self):
        event={**self.event(150),'encounter_first_depart':20}
        peak=peak_operations([event],240,60)
        self.assertLessEqual(peak['start_frame'],20)
        self.assertGreater(peak['end_frame_exclusive'],20)
        self.assertLessEqual(peak['end_frame_exclusive'],150)

    def test_two_second_window_does_not_shrink_at_end_of_card(self):
        event=self.event(239)
        peak=peak_operations([event],240,120)
        self.assertEqual(peak['start_frame'],120)
        self.assertAlmostEqual(peak['score'],50*event_weight(event))

    def test_missing_full_window_is_not_a_zero_or_an_extrapolation(self):
        self.assertIsNone(peak_operations([self.event(10)],59,60))
        self.assertIsNone(peak_operations([self.event(10)],119,120))
        empty=peak_operations([],120,120)
        self.assertEqual(empty['score'],0)
        self.assertEqual(empty['necessary_operations'],0)

    def test_event_outside_capture_is_rejected_not_clamped(self):
        with self.assertRaisesRegex(AssertionError,'起步帧'):
            peak_operations([self.event(240)],240,60)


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
                        self.assertGreaterEqual(event_weight(event),0)
                        self.assertLessEqual(event_weight(event),12)

    def test_replanning_preserves_actual_route_work_without_repeating_landing_precision(self):
        base={'actual_gap':12,'U':0,'depart':0,'arrive':3,'delay_tolerance':12,
              'actual_closure':10,'cause_id':1,'cause_part':0,'route_work':.2,'actual_distance':2}
        merged=combine_encounters([base,{**base,'route_work':.3,'actual_distance':4,'actual_closure':12}])[0]
        self.assertAlmostEqual(merged['verified_route_work_weighted'],.5)
        self.assertEqual(merged['encounter_actual_distance'],6)
        self.assertAlmostEqual(event_weight(merged),event_weight({**base,'route_work':.5}))

    def test_time_window_and_gap_are_secondary(self):
        base={'actual_gap':12,'U':0,'depart':0,'arrive':3,'warning':120,'delay_tolerance':12}
        # 已实测起步窗口时，发射到接触的总时长不能再次当作弹速压力。
        self.assertEqual(event_weight({**base,'warning':18}),event_weight(base))
        self.assertGreater(event_weight({**base,'actual_gap':1}),event_weight(base))
        self.assertGreater(event_weight({**base,'delay_tolerance':0}),event_weight(base))

    def test_longer_travel_in_the_same_corridor_requires_more_work(self):
        base={'actual_gap':12,'U':0,'depart':0,'arrive':3,'warning':120,'delay_tolerance':12,'route_work':.2}
        self.assertGreater(event_weight({**base,'route_work':.8}),event_weight(base))

    def test_wide_easy_relocations_do_not_have_a_fixed_unit_floor(self):
        event={'actual_gap':48,'U':0,'depart':0,'arrive':3,'warning':120,'delay_tolerance':60,'early_tolerance':60,'route_work':.001}
        self.assertLess(event_weight(event),.01)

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
        result={'workload_schema':1,'frames':n,'events':0,'collision_frames':0,'late_notices':0,'margin_violation_frames':0,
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

    def test_old_measurements_cannot_silently_acquire_zero_route_work(self):
        with tempfile.TemporaryDirectory() as directory:
            root=Path(directory);spec=self.make_capture(root,[1]);path=root/'33/bossrush/User/3300001.refuge.json'
            result=json.loads(path.read_text());del result['workload_schema'];path.write_text(json.dumps(result))
            with self.assertRaisesRegex(AssertionError,'逐帧换位负担'):
                read_card(root,spec)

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
