"""恢复运行只能保留同版、同种子、完整迁入并通过接触核对的批次。"""
import gzip
import json
from pathlib import Path
import tempfile
import unittest
import hashlib
import os
from unittest.mock import patch
import run_refuge
from run_refuge import final_batch_complete,adopt_complete_run,require_validation


class ResumeTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory();self.root=Path(self.temp.name)
        self.batch={'id':'33_0000','level':33,'keys':[3300001,3300002]}
        self.folder=self.root/'33/bossrush/User';self.folder.mkdir(parents=True)

    def tearDown(self):self.temp.cleanup()

    def write_card(self,key):
        meta={'spec':{'key':key,'level':33},'complete':True,'geometry_complete':True,'lifecycle_complete':True,
              'fingerprint':'current','seed':17,'sampled_frames':2,'feedback':True,'observation_only':False,
              'live_geometry_encoding':'float64','ended':'card_end'}
        result={'frames':2,'position_margin':1,'collision_frames':0}
        (self.folder/f'{key}.capture.json').write_text(json.dumps(meta))
        (self.folder/f'{key}.refuge.json').write_text(json.dumps(result))
        (self.folder/f'{key}.hits.tsv').write_text('frame\tobject_id\n')
        for suffix in ['route.tsv','events.tsv','commands.tsv','continuations.tsv','identity.tsv']:(self.folder/f'{key}.{suffix}').write_text('header\n')
        with gzip.open(self.folder/f'{key}.frames.f32.gz','wb') as f:f.write(bytes(96))
        with gzip.open(self.folder/f'{key}.region_masks.bin.gz','wb') as f:f.write(b'RFGMASK1')

    def check(self,fingerprint='current',seed=17):
        return final_batch_complete(self.root,self.batch,fingerprint,seed,1)

    def test_absent_batch_must_run(self):self.assertFalse(self.check())

    def test_partial_destination_cannot_masquerade_as_whole_batch(self):
        self.write_card(3300001)
        with self.assertRaises(AssertionError):self.check()

    def test_complete_current_batch_can_resume(self):
        for key in self.batch['keys']:self.write_card(key)
        self.assertTrue(self.check())

    def test_other_version_or_seed_is_rejected(self):
        for key in self.batch['keys']:self.write_card(key)
        with self.assertRaises(AssertionError):self.check('old')
        with self.assertRaises(AssertionError):self.check(seed=18)

    def test_truncated_state_file_is_rejected(self):
        for key in self.batch['keys']:self.write_card(key)
        with gzip.open(self.folder/'3300001.frames.f32.gz','wb') as f:f.write(bytes(48))
        with self.assertRaises(AssertionError):self.check()

    def test_truncated_region_mask_is_rejected(self):
        for key in self.batch['keys']:self.write_card(key)
        with gzip.open(self.folder/'3300001.region_masks.bin.gz','wb') as f:f.write(b'RFGMASK1'+b'x')
        with self.assertRaises(AssertionError):self.check()

    def test_resume_rejects_different_initial_area(self):
        for key in self.batch['keys']:self.write_card(key)
        with self.assertRaises(AssertionError):
            final_batch_complete(self.root,self.batch,'current',17,1,[168,-176])

    def prepare_adoption(self):
        for key in self.batch['keys']:self.write_card(key)
        expected={k:{'key':k,'level':33} for k in self.batch['keys']}
        plan={'fingerprint':'current','seed_base':17,'position_margin':1,'runner_sha256':'test',
              'cards':list(expected.values())}
        (self.root/'plan.json').write_text(json.dumps(plan))
        return expected,self.root/'consolidated'

    def test_adoption_keeps_full_payload_and_provenance(self):
        expected,destination=self.prepare_adoption()
        proof=adopt_complete_run(self.root,destination,expected,'current',17,1)
        self.assertEqual([r['key'] for r in proof['cards']],self.batch['keys'])
        for key in self.batch['keys']:
            self.assertEqual((self.folder/f'{key}.capture.json').read_bytes(),
                             (destination/f'33/bossrush/User/{key}.capture.json').read_bytes())

    def test_adopting_all_fresh_catalogue_cards_does_not_schedule_another_game(self):
        expected,destination=self.prepare_adoption()
        kernel=b'current kernel';fingerprint='source:'+hashlib.sha256(kernel).hexdigest()
        fresh=[dict(spec,declared_duration=120) for spec in expected.values()]
        plan=json.loads((self.root/'plan.json').read_text());plan.update(cards=fresh,fingerprint=fingerprint)
        (self.root/'plan.json').write_text(json.dumps(plan))
        for spec in fresh:
            p=self.folder/f"{spec['key']}.capture.json";meta=json.loads(p.read_text())
            meta.update(spec=spec,fingerprint=fingerprint);p.write_text(json.dumps(meta))
        def build(folder,source):
            (folder/'refuge_kernel.cpp').write_bytes(kernel)
            return folder/'librefuge.dylib'
        argv=['run_refuge','--run-dir',str(destination),'--keys','3300001,3300002',
              '--adopt-native-run',str(self.root),'--seed-base','17','--start-area=0,-176',
              '--batch-size','1','--diagnostic','--target-policy','nearest']
        with patch.dict(os.environ),patch('sys.argv',argv),patch.object(run_refuge,'build',side_effect=build),\
             patch.object(run_refuge,'verify_app'),patch.object(run_refuge,'source_fingerprint',return_value='source'),\
             patch.object(run_refuge,'selected',return_value=[dict(s,duration=120) for s in fresh]),\
             patch.object(run_refuge,'discover',return_value=fresh),patch.object(run_refuge,'capture') as capture:
            run_refuge.main()
        capture.assert_not_called()
        merged=json.loads((destination/'plan.json').read_text())
        self.assertEqual(merged['cards'],fresh)
        self.assertEqual(merged['execution_attempts'][-1]['scheduled_batch_ids'],[])

    def test_adoption_rejects_old_version_and_modified_destination(self):
        expected,destination=self.prepare_adoption()
        with self.assertRaises(AssertionError):adopt_complete_run(self.root,destination,expected,'old',17,1)
        adopt_complete_run(self.root,destination,expected,'current',17,1)
        (destination/'33/bossrush/User/3300001.events.tsv').write_text('changed')
        with self.assertRaises(AssertionError):adopt_complete_run(self.root,destination,expected,'current',17,1)

    def test_adoption_cannot_include_missing_or_partial_card(self):
        expected,destination=self.prepare_adoption()
        (self.folder/'3300002.capture.json').unlink()
        with self.assertRaises(FileNotFoundError):adopt_complete_run(self.root,destination,expected,'current',17,1)

    def test_adoption_cannot_mix_initial_area_strategies(self):
        expected,destination=self.prepare_adoption()
        with self.assertRaises(AssertionError):
            adopt_complete_run(self.root,destination,expected,'current',17,1,[168,-176])

    def test_diagnostic_requires_current_technical_validation_without_claiming_ranking(self):
        gate={'kernel_sha256':'kernel','source_fingerprint':'source','sampling_passed':True,
              'technical_passed':True,'geometry_oracle_points':650480,'passed':False,
              'sample_reference_passed':False,'audited_levels':[29,30,33]}
        require_validation(gate,'source:kernel',[29,30,32,33],diagnostic=True)
        with self.assertRaises(AssertionError):require_validation(gate,'source:kernel',[29,30,32,33])
        with self.assertRaises(AssertionError):require_validation(gate,'old:kernel',[29],diagnostic=True)
        with self.assertRaises(AssertionError):require_validation({**gate,'technical_passed':False},'source:kernel',[29],diagnostic=True)
        with self.assertRaises(AssertionError):require_validation({**gate,'geometry_oracle_points':1},'source:kernel',[29],diagnostic=True)


if __name__=='__main__':unittest.main()
