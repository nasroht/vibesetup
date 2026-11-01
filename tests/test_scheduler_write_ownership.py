"""No real repository writes, CLI, services or inference."""
import importlib.util
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

spec=importlib.util.spec_from_file_location('write_worker',Path(__file__).resolve().parents[1]/'scripts/codex_mission_worker.py')
w=importlib.util.module_from_spec(spec);spec.loader.exec_module(w)

class OwnershipTests(unittest.TestCase):
    def test_offline_proof_cannot_admit_deployment_or_escape_evidence_root(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);mission=root/'mission';mission.mkdir();evidence=mission/'trace.json';evidence.write_text('{}')
            record={'status':'PASS','runtime_verified':False,'historical_runtime_evidence_reconciled':True,'evidence_paths':['mission/trace.json']}
            with patch.object(w,'ROOT',root),patch.object(w,'MISSION',mission):
                self.assertFalse(w.acceptance_record_valid('deployment',record))
                self.assertTrue(w.acceptance_record_valid('reconciliation',record))
                self.assertTrue(w.acceptance_record_valid('deployment',dict(record,runtime_verified=True)))
                for paths in ([],['../escape'],['missing.json'],'mission/trace.json',[None]):
                    self.assertFalse(w.acceptance_record_valid('deployment',dict(record,runtime_verified=True,evidence_paths=paths)))
    def test_four_stage_categories_fail_closed_and_legacy_survives(self):
        unit={'id':'fixture','priority':'P0','status':'NOT_STARTED','resources':[],'dependencies':[]}
        self.assertEqual(len(w.ordered_units({'version':2,'work_units':[unit]})),1)
        for stage,category in [(0,'implementation'),(True,'assessment'),(5,'validation'),(1,'unrestricted')]:
            with self.assertRaises(RuntimeError):w.ordered_units({'version':2,'work_units':[dict(unit,stage=stage,category=category)]})
        for stage in range(1,5):
            for category in ('implementation','deployment','validation','assessment','reconciliation'):
                self.assertEqual(len(w.ordered_units({'version':2,'work_units':[dict(unit,stage=stage,category=category)]})),1)
    def test_foreign_operation_skips_without_execution(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);w.atomic(root/'operations.json',{'active':[{'id':'foreign','owner':'interactive','resources':['x.py']}]})
            with patch.object(w,'MISSION',root),patch.object(w,'execute_unit',side_effect=AssertionError('must not execute')):
                self.assertEqual(w.implement_owned_unit({'id':'fixture','resources':['x.py']},root/'run',{},{} )['status'],'SKIP_CONFLICT')
    def test_unknown_turn_keeps_operation_for_recovery(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);w.atomic(root/'operations.json',{'active':[]})
            with patch.object(w,'MISSION',root),patch.object(w,'ROOT',root),patch.object(w,'execute_unit',return_value={'status':'BLOCKED_TIMEOUT'}):
                w.implement_owned_unit({'id':'fixture','resources':['x.py']},root/'run',{'unit_timeout_seconds':10},{})
            self.assertEqual(w.read(root/'operations.json')['active'][0]['id'],'fixture')
    def test_command_uses_real_writable_workspace(self):
        args=w.command('codex',w.ROOT,Path('final'),Path('schema'))
        self.assertEqual(args[args.index('--sandbox')+1],'workspace-write')
        self.assertEqual(args[args.index('-C')+1],str(w.ROOT))
    def test_newly_satisfied_dependency_runs_without_restart(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);home=root/'scheduler';home.mkdir()
            w.atomic(home/'config.json',{'expected_user_sid':'fixture','anchor_utc':'2020-01-01T00:00:00Z','codex_executable':'mock','run_timeout_seconds':120,'unit_timeout_seconds':30})
            for name in ('state.json','operations.json','changes.json','baseline.json'):w.atomic(root/name,{})
            (root/'CHECKPOINT.md').write_text('fixture')
            w.atomic(root/'results/autonomous-execution-policy.json',{'checkpoint_every_work_item':True,'checkpoint_is_stop':False,'continue_after_pass_or_independent_block':True})
            units=[{'id':'first','status':'NOT_STARTED','priority':'P0','resources':['a'],'dependencies':[]},{'id':'second','status':'NOT_STARTED','priority':'P0','resources':['b'],'dependencies':['first']}]
            w.atomic(root/'results/resume-backlog.json',{'version':2,'work_units':units})
            seen=[]
            def completed(unit,*args):
                seen.append(unit['id']);book=w.read(root/'results/resume-backlog.json')
                next(u for u in book['work_units'] if u['id']==unit['id'])['status']='PASS';w.atomic(root/'results/resume-backlog.json',book)
                return {'unit':unit['id'],'status':'PASS'}
            original=w.HOME
            try:
                with patch.object(w,'MISSION',root),patch.object(w,'implement_owned_unit',side_effect=completed),patch.object(w,'auth_check',return_value={}),patch.dict(w.os.environ,{'VIBE_SCHEDULER_USER_SID':'fixture','VIBE_SCHEDULER_ADMIN':'False'}):
                    self.assertEqual(w.run_worker(manual=True,home=home),0)
                self.assertEqual(seen,['first','second'])
            finally:w.HOME=original

if __name__=='__main__':unittest.main()
