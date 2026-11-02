"""Offline worker ownership/crash tests; no model, package or service operations."""
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('scheduler_worker',ROOT/'scripts/codex_mission_worker.py')
w=importlib.util.module_from_spec(spec);spec.loader.exec_module(w)


class SchedulerTests(unittest.TestCase):
    def test_auth_accepts_current_and_future_stable_codex(self):
        for release in ('0.165.0', '0.166.0', '0.200.0', '1.0.0', '10.0.0'):
            with self.subTest(release=release), patch.object(w.subprocess, 'run', side_effect=[
                subprocess.CompletedProcess([], 0, 'codex-cli '+release+'\n', ''),
                subprocess.CompletedProcess([], 0, 'Logged in using ChatGPT\n', ''),
            ]) as run, patch.object(w.Path, 'read_text', return_value='model="gpt-6.1-sol"'):
                result=w.auth_check('codex', {})
                self.assertEqual(result['version'], 'codex-cli '+release)
                self.assertEqual(result['authentication'], 'ChatGPT')
                self.assertEqual(run.call_count, 2)

    def test_auth_rejects_old_unrecognized_and_failed_versions_before_login(self):
        for output, code in [('codex-cli 0.164.9', 0), ('codex-cli 0.99.0', 0),
                             ('codex-cli 0.166.0-alpha.1', 0), ('codex-cli unknown', 0),
                             ('other-cli 1.0.0', 0), ('codex-cli 0.166.0', 1)]:
            with self.subTest(output=output, code=code), patch.object(w.subprocess, 'run',
                return_value=subprocess.CompletedProcess([], code, output, '')) as run:
                with self.assertRaises(RuntimeError):w.auth_check('codex', {})
                self.assertEqual(run.call_count, 1)

    def test_newer_codex_still_requires_chatgpt_authentication(self):
        with patch.object(w.subprocess, 'run', side_effect=[
            subprocess.CompletedProcess([], 0, 'codex-cli 0.166.0', ''),
            subprocess.CompletedProcess([], 0, 'Logged in using an API key', ''),
        ]):
            with self.assertRaisesRegex(RuntimeError, 'ChatGPT subscription'):
                w.auth_check('codex', {})

    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory(dir=ROOT/'archive/overnight/architecture-confidence/scheduler')
        self.home=Path(self.tmp.name)
        self.original=w.HOME
    def tearDown(self):
        w.HOME=self.original;self.tmp.cleanup()
    def test_atomic_writes_leave_valid_json_and_no_fixed_temp(self):
        p=self.home/'value.json'
        for i in range(30):w.atomic(p,{'value':i});self.assertEqual(w.read(p)['value'],i)
        self.assertFalse(list(self.home.glob('*.tmp')))
    def test_duplicate_kernel_lock_across_processes(self):
        lock=self.home/'worker.lock'
        code=("import sys;sys.path.insert(0,"+repr(str(ROOT/'scripts'))+");from codex_mission_worker import Lease;from pathlib import Path;"
              "l=Lease(Path(sys.argv[1]));assert l.acquire();print('READY',flush=True);input();l.close()")
        p=subprocess.Popen([sys.executable,'-B','-c',code,str(lock)],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
        try:
            self.assertEqual(p.stdout.readline().strip(),'READY')
            other=w.Lease(lock);self.assertFalse(other.acquire())
        finally:p.communicate('\n',timeout=10)
        again=w.Lease(lock);self.assertTrue(again.acquire());again.close()
    def test_active_scheduled_child_blocks_new_worker(self):
        w.atomic(self.home/'active-child.json',{'status':'STARTED','pid':123,'creation_time':99,'stdout':str(self.home/'events')})
        with patch.object(w,'child_identity',return_value=99):
            self.assertEqual(w.reconcile_owned_child(self.home),'SKIP_PREVIOUS_SCHEDULED_CHILD_ACTIVE')
    def test_dead_child_without_terminal_event_is_not_assumed_stopped(self):
        w.atomic(self.home/'active-child.json',{'status':'STARTED','pid':123,'creation_time':99,'stdout':str(self.home/'events')})
        with patch.object(w,'child_identity',return_value='DEAD'):
            self.assertEqual(w.reconcile_owned_child(self.home),'BLOCKED_OWNED_CHILD_UNRECONCILED')
    def test_launch_crash_gap_fails_closed(self):
        w.atomic(self.home/'active-child.json',{'status':'LAUNCHING','pid':None})
        self.assertEqual(w.reconcile_owned_child(self.home),'BLOCKED_OWNED_CHILD_UNRECONCILED')
    def test_terminal_checkpoint_recovers_without_replaying_work(self):
        events=self.home/'events';events.write_text('{"type":"turn.completed"}\n')
        w.atomic(self.home/'active-child.json',{'status':'STARTED','pid':123,'creation_time':99,'stdout':str(events)})
        with patch.object(w,'child_identity',return_value='DEAD'):self.assertIsNone(w.reconcile_owned_child(self.home))
        self.assertEqual(w.read(self.home/'active-child.json')['status'],'TERMINAL')
    def test_unknown_owner_access_is_blocked_even_with_terminal_text(self):
        events=self.home/'events';events.write_text('{"type":"turn.completed"}\n')
        w.atomic(self.home/'active-child.json',{'status':'STARTED','pid':123,'creation_time':99,'stdout':str(events)})
        with patch.object(w,'child_identity',return_value='UNKNOWN'):self.assertIsNotNone(w.reconcile_owned_child(self.home))
    def test_five_hour_slots_cross_midnight_without_daily_reset(self):
        c={'anchor_utc':'2026-10-29T23:20:00Z'};anchor=1793316000
        anchor=__import__('datetime').datetime.fromisoformat(c['anchor_utc'].replace('Z','+00:00')).timestamp()
        self.assertIsNone(w.slot_for(c,anchor-1))
        for n in range(40):self.assertEqual(w.slot_for(c,anchor+n*18000),n)
    def test_other_owner_conflict_does_not_block_independent_unit(self):
        op={'active':[{'owner':'interactive-codex','resources':['templates/services/litellm-mcp.py']}]}
        self.assertTrue(w.conflicts({'resources':['templates/services/litellm-mcp.py']},op))
        self.assertFalse(w.conflicts({'resources':['templates/apps/cheatsheet.json']},op))
    def test_child_environment_cannot_select_api_key_billing(self):
        with patch.dict(w.os.environ,{'OPENAI_API_KEY':'dummy','CODEX_API_KEY':'dummy','CODEX_ACCESS_TOKEN':'dummy'}):
            env=w.billing_environment()
            self.assertNotIn('OPENAI_API_KEY',env);self.assertNotIn('CODEX_API_KEY',env);self.assertNotIn('CODEX_ACCESS_TOKEN',env)
    def test_fresh_exec_never_resumes_interactive_last_session(self):
        args=w.command('codex',self.home,self.home/'final',self.home/'schema')
        self.assertEqual(args[1],'exec');self.assertNotIn('resume',args);self.assertNotIn('--last',args)
        self.assertIn('workspace-write',args);self.assertIn('forced_login_method="chatgpt"',args)
    def prepare_dry_run(self):
        w.atomic(self.home/'config.json',{'anchor_utc':'2026-10-29T23:20:00Z','codex_executable':'mock','run_timeout_seconds':30})
    def test_dry_run_runs_while_interactive_codex_exists(self):
        self.prepare_dry_run()
        # No process enumeration or mutation of interactive context: only owned
        # child_identity would be queried if an owned marker existed.
        fixtures=[{'id':'fixture-dry','resources':[]}]
        with patch.dict(w.os.environ,{'SCHEDULER_TEST_INTERACTIVE_CODEX_ACTIVE':'1'}),patch.object(w,'auth_check',return_value={'authentication':'ChatGPT'}),patch.object(w,'ordered_units',return_value=fixtures),patch.object(w,'child_identity',side_effect=AssertionError('Unowned process queried')):
            self.assertEqual(w.run_worker(dry_run=True,home=self.home),0)
        result=w.read(next((self.home/'runs').glob('*/summary.json')))
        self.assertEqual(result['status'],'DRY_RUN_PASS');self.assertTrue(result['units'])
    def test_duplicate_worker_occurrence_is_skipped(self):
        lock=w.Lease(self.home/'worker.lock');self.assertTrue(lock.acquire())
        try:self.assertEqual(w.run_worker(dry_run=True,home=self.home),0)
        finally:lock.close()
        self.assertEqual(w.read(next((self.home/'runs').glob('*/summary.json')))['status'],'SKIP_SCHEDULED_WORKER_ACTIVE')
    def test_auth_failure_is_logged_and_nonzero(self):
        self.prepare_dry_run()
        with patch.object(w,'auth_check',side_effect=RuntimeError('No ChatGPT credentials')):
            self.assertEqual(w.run_worker(dry_run=True,home=self.home),1)
        self.assertEqual(w.read(next((self.home/'runs').glob('*/summary.json')))['status'],'FAILED_FAST')
    def test_completed_unit_index_is_rebuilt_after_crash(self):
        self.prepare_dry_run()
        unit='mcp-static-forwarding-001'
        w.atomic(self.home/'runs/prior'/unit/'checkpoint.json',{'unit':unit,'status':'PROPOSED'})
        fixtures=[{'id':'fixture-a','resources':['fixture-a']},{'id':'fixture-b','resources':['fixture-b']}]
        with patch.object(w,'auth_check',return_value={'authentication':'ChatGPT'}),patch.object(w,'conflicts',return_value=False),patch.object(w,'ordered_units',return_value=fixtures):
            self.assertEqual(w.run_worker(dry_run=True,home=self.home),0)
        self.assertTrue((self.home/'completions'/ (unit+'.json')).exists())
        result=[w.read(p) for p in (self.home/'runs').glob('*/summary.json')][0]
        self.assertNotIn(unit,[x['unit'] for x in result['units']])
    def ledger(self):
        return {'version':2,'work_units':[
            {'id':'p2-item','priority':'P2','status':'NOT_STARTED','dependencies':[],'resources':[]},
            {'id':'p0-item','priority':'P0','status':'NOT_STARTED','dependencies':[],'resources':[]},
            {'id':'already-complete','priority':'P0','status':'PASS','dependencies':[],'resources':[]},
            {'id':'other-owner','priority':'P0','status':'IN_PROGRESS','dependencies':[],'resources':[]},
            {'id':'blocked-item','priority':'P0','status':'BLOCKED','dependencies':[],'resources':[]},
            {'id':'failed-item','priority':'P0','status':'FAIL','dependencies':[],'resources':[]},
            {'id':'dependent','priority':'P1','status':'NOT_STARTED','dependencies':['p0-item'],'resources':[]}]}
    def test_v2_priority_order_skips_all_terminal_or_owned_states(self):
        self.assertEqual([u['id'] for u in w.ordered_units(self.ledger())],['p0-item','p2-item'])
    def test_dependencies_require_canonical_pass_not_staged_proposal(self):
        b=self.ledger();b['work_units'][1]['status']='PASS'
        self.assertEqual([u['id'] for u in w.ordered_units(b)],['dependent','p2-item'])
        b['work_units'][1]['status']='BLOCKED'
        self.assertNotIn('dependent',[u['id'] for u in w.ordered_units(b)])
    def test_bad_schema_duplicate_id_and_path_traversal_fail_closed(self):
        for kind in ['schema','duplicate','path']:
            b=self.ledger()
            if kind=='schema':b['version']=1
            elif kind=='duplicate':b['work_units'].append(b['work_units'][0])
            else:b['work_units'][0]['id']='../escape'
            with self.assertRaises(RuntimeError):w.ordered_units(b)
    def test_unknown_dependency_fails_closed(self):
        b=self.ledger();b['work_units'][0]['dependencies']=['missing']
        with self.assertRaises(RuntimeError):w.ordered_units(b)
    def test_snapshot_never_creates_or_changes_any_agents_file(self):
        original=w.sha(ROOT/'AGENTS.md');workspace=self.home/'workspace';workspace.mkdir()
        w.snapshot({'resources':['AGENTS.md']},workspace)
        self.assertEqual(w.sha(ROOT/'AGENTS.md'),original)
        self.assertFalse([p for p in workspace.rglob('*') if p.name.lower()=='agents.md'])
        self.assertTrue((workspace/'inputs/AGENTS.md.instructions.txt').exists())
    def test_activation_gate_blocks_missed_slot_without_auth_or_model_call(self):
        self.prepare_dry_run();config=w.read(self.home/'config.json')
        config.update(anchor_utc='2020-01-01T00:00:00Z',activation_not_before_utc='2099-01-01T00:00:00Z',expected_user_sid='fixture-user')
        w.atomic(self.home/'config.json',config)
        with patch.dict(w.os.environ,{'VIBE_SCHEDULER_USER_SID':'fixture-user','VIBE_SCHEDULER_ADMIN':'False'}),patch.object(w,'auth_check',side_effect=AssertionError('Auth/model must not launch')):
            self.assertEqual(w.run_worker(home=self.home),0)
        r=w.read(next((self.home/'runs').glob('*/summary.json')))
        self.assertEqual(r['status'],'WAIT_FUTURE_ANCHORED_OCCURRENCE');self.assertFalse((self.home/'slots').exists())
    def test_activation_gate_opens_at_configured_instant(self):
        c={'activation_not_before_utc':'2026-10-30T04:20:00Z'}
        ts=__import__('datetime').datetime.fromisoformat(c['activation_not_before_utc'].replace('Z','+00:00')).timestamp()
        self.assertTrue(w.before_activation(c,ts-1));self.assertFalse(w.before_activation(c,ts))
    def test_low_credit_does_not_stop_after_one_work_item(self):
        self.prepare_dry_run();c=w.read(self.home/'config.json');c['max_units_per_run']=1;w.atomic(self.home/'config.json',c)
        fixtures=[{'id':'fixture-a','resources':['fixture-a']},{'id':'fixture-b','resources':['fixture-b']}]
        with patch.object(w,'auth_check',return_value={'authentication':'ChatGPT'}),patch.object(w,'conflicts',return_value=False),patch.object(w,'ordered_units',return_value=fixtures):
            self.assertEqual(w.run_worker(dry_run=True,home=self.home),0)
        r=w.read(next((self.home/'runs').glob('*/summary.json')))
        self.assertGreater(len(r['units']),1);self.assertTrue(all(x['status']=='DRY_RUN_ELIGIBLE' for x in r['units']))
    def test_completed_or_blocked_review_continues_independent_work(self):
        self.prepare_dry_run();c=w.read(self.home/'config.json');c.update(run_timeout_seconds=120,unit_timeout_seconds=60,expected_user_sid='fixture-user');w.atomic(self.home/'config.json',c)
        seen=[]
        def fake(unit,*args):
            seen.append(unit['id'])
            return {'unit':unit['id'],'status':'BLOCKED' if len(seen)==1 else 'PROPOSED'}
        fixtures=[{'id':'fixture-a','resources':['fixture-a']},{'id':'fixture-b','resources':['fixture-b']}]
        with patch.dict(w.os.environ,{'VIBE_SCHEDULER_USER_SID':'fixture-user','VIBE_SCHEDULER_ADMIN':'False'}),patch.object(w,'auth_check',return_value={'authentication':'ChatGPT'}),patch.object(w,'implement_owned_unit',side_effect=fake),patch.object(w,'ordered_units',return_value=fixtures):
            self.assertEqual(w.run_worker(manual=True,home=self.home),0)
        self.assertGreater(len(seen),1)


if __name__=='__main__':unittest.main()
