"""防止旧报告、漏跑和可见窗口被当成全量无头通过。"""
from copy import deepcopy
import unittest
from native import validate


class NativeReportTests(unittest.TestCase):
    def setUp(self):
        self.config={'run_id':'new','source_fingerprint':'current','diagnostic':True,'modes':['timeout']}
        entry={'key':'6/1/timeout','game':6,'id':1,'kind':'spell','mode':'timeout'}
        self.report={'run_id':'new','source_fingerprint':'current','diagnostic':True,
            'passed':True,'finished':True,'errors':[],'missing':[],
            'window':{'visible':False,'focused':False,'activation_policy':2},
            'expected':[entry], 'records':[{**entry,'passed':True,'frames':20,'renders':20,'initialized':1,'ended':1,'remaining':0}]}

    def test_valid_diagnostic(self): validate(self.report,self.config)
    def test_old_run(self):
        self.report['run_id']='old'
        with self.assertRaises(ValueError): validate(self.report,self.config)
    def test_visible_window(self):
        self.report['window']['visible']=True
        with self.assertRaises(ValueError): validate(self.report,self.config)
    def test_duplicate_records(self):
        self.report['records']*=2
        with self.assertRaises(ValueError): validate(self.report,self.config)
    def test_missing_mode(self):
        self.config['modes']=['timeout','defeat']
        with self.assertRaises(ValueError): validate(self.report,self.config)
    def test_wrong_identity(self):
        self.report['records'][0]['id']=2
        with self.assertRaises(ValueError): validate(self.report,self.config)
    def test_missing_cleanup(self):
        self.report['records'][0]['remaining']=1
        with self.assertRaises(ValueError): validate(self.report,self.config)
    def test_cannot_promote_partial_to_acceptance(self):
        self.report['diagnostic']=False;self.config['diagnostic']=False
        self.config['works']=[{'game':6}]
        with self.assertRaises(ValueError): validate(self.report,self.config)


if __name__=='__main__': unittest.main()
