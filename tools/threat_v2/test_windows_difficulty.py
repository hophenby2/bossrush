"""Windows 与 macOS 双组评分口径、练习目录与归档验证。"""
import json
import tempfile
import unittest
from pathlib import Path

import numpy as np

from run_windows_difficulty import covered, selected, rotation_independent, measurements_complete
from score_refuge_difficulty import safety_sight, windows
from score_windows_catalogue import audit_run, can_reuse_contact, COLUMNS, SAFETY_COLUMNS, measure, START

ARCHIVE = Path(__file__).with_name('difficulty-windows')/'windows.npz'
MAC_ARCHIVE = Path(__file__).with_name('difficulty-macos')/'macos.npz'


class CatalogueTests(unittest.TestCase):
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
            self.assertIn(info['schema'], (1, 2))
            columns = SAFETY_COLUMNS if info['schema'] == 2 else COLUMNS
            self.assertEqual(info['columns'], columns)
            self.assertEqual(len(data.files),2*len(rows)+1)
            for row in rows:
                key=row['card']['key']
                for mode in ('run','shoot'):
                    with self.subTest(key=key,mode=mode):
                        z=data[f'{mode}_{key}']
                        audit=row[mode]
                        self.assertEqual(z.shape[1],len(columns))
                        if info['schema'] == 2:
                            vision = z[:,len(COLUMNS):]
                            self.assertTrue(np.all((vision >= 0) & (vision <= 1.00001)))
                            self.assertTrue(np.all(vision[:,6:8] + z[:,[7,10]] <= 1.00001))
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
