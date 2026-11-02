"""Actual worker decisions with isolated fixtures; no real Codex/network calls."""
import importlib.util
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('worker_reactivation',ROOT/'scripts/codex_mission_worker.py')
w=importlib.util.module_from_spec(spec);spec.loader.exec_module(w)


class WorkerReactivationTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory(dir=ROOT/'archive/overnight/architecture-confidence/scheduler')
        self.home=Path(self.tmp.name)
    def tearDown(self):self.tmp.cleanup()
    def test_explicit_new_generation_unblocks_prior_denial(self):
        path=self.home/'completion.json';w.atomic(path,{'status':'BLOCKED'})
        self.assertTrue(w.completion_blocks({'generation':1},path))
        self.assertTrue(w.completion_blocks({'generation':0,'reactivation_evidence':'receipt'},path))
        self.assertFalse(w.completion_blocks({'generation':1,'reactivation_evidence':'receipt'},path))
    def test_pass_is_never_replayed_even_with_new_generation(self):
        path=self.home/'completion.json';w.atomic(path,{'status':'PASS'})
        self.assertTrue(w.completion_blocks({'generation':9,'reactivation_evidence':'receipt'},path))
    def test_validation_and_teardown_reserved_inside_budget(self):
        c={'unit_timeout_seconds':600,'minimum_unit_budget_seconds':60}
        self.assertEqual(w.child_budget({'validation_commands':[['test']]},c,900),600)
        self.assertEqual(w.child_budget({'validation_commands':[['test']]},c,300),180)
        self.assertEqual(w.child_budget({'validation_commands':[['test']]},c,179),0)
        self.assertEqual(w.child_budget({},c,90),60)
    def test_empty_canonical_queue_does_not_authenticate_or_infer(self):
        w.atomic(self.home/'config.json',dict(anchor_utc='2026-10-29T23:20:00Z',expected_user_sid='fixture',codex_executable='unused',run_timeout_seconds=900))
        old=w.HOME
        try:
            with patch.dict(w.os.environ,{'VIBE_SCHEDULER_USER_SID':'fixture','VIBE_SCHEDULER_ADMIN':'False'}),patch.object(w,'ordered_units',return_value=[]),patch.object(w,'auth_check',side_effect=AssertionError('No auth allowed')):
                self.assertEqual(w.run_worker(manual=True,home=self.home),0)
            result=w.read(next((self.home/'runs').glob('*/summary.json')))
            self.assertEqual(result['status'],'NO_ELIGIBLE_WORK');self.assertTrue(result['manual'])
        finally:w.HOME=old
    def test_only_terminal_quota_failure_without_edits_can_retry(self):
        source=self.home/'source.txt';source.write_text('baseline')
        events=self.home/'events';events.write_text('{"type":"turn.failed","error":"usage limit reached"}\n')
        cp={'input_hashes':{str(source):w.sha(source)}}
        self.assertTrue(w.quota_without_edits(cp,events))
        source.write_text('partial edit');self.assertFalse(w.quota_without_edits(cp,events))
        source.write_text('baseline');events.write_text('{"type":"error","error":"usage limit reached"}\n')
        self.assertFalse(w.quota_without_edits(cp,events))
    def test_dynamic_dependency_refresh_continues_two_real_loop_units(self):
        w.atomic(self.home/'config.json',dict(anchor_utc='2026-10-29T23:20:00Z',expected_user_sid='fixture',codex_executable='unused',run_timeout_seconds=900,unit_timeout_seconds=60))
        a=dict(id='fixture-a',priority='P1',status='NOT_STARTED',resources=[])
        b=dict(id='fixture-b',priority='P1',status='NOT_STARTED',resources=[],dependencies=['fixture-a'])
        ledger={'version':2,'work_units':[a,b]};original_read=w.read
        def read(path):return ledger if path==w.MISSION/'results/resume-backlog.json' else original_read(path)
        def implement(unit,*args):
            unit['status']='PASS'
            return {'unit':unit['id'],'status':'PASS'}
        old=w.HOME
        try:
            with patch.dict(w.os.environ,{'VIBE_SCHEDULER_USER_SID':'fixture','VIBE_SCHEDULER_ADMIN':'False'}),patch.object(w,'read',side_effect=read),patch.object(w,'auth_check',return_value={'authentication':'ChatGPT'}),patch.object(w,'implement_owned_unit',side_effect=implement):
                self.assertEqual(w.run_worker(manual=True,home=self.home),0)
            result=original_read(next((self.home/'runs').glob('*/summary.json')))
            self.assertEqual([u['unit'] for u in result['units']],['fixture-a','fixture-b'])
        finally:w.HOME=old


if __name__=='__main__':unittest.main()
