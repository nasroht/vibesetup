"""Subscription-authenticated bounded repository/runtime mission work units.

Scheduled and interactive Codex may coexist. The scheduled singleton and owned
child journal are unrelated to the existence of any interactive Codex process.
Repository writes require declared resources and cooperative mission ownership.
"""
import argparse
from contextlib import ExitStack
import ctypes
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time
import tomllib
import uuid

ROOT = Path(__file__).resolve().parents[1]
MISSION = ROOT/'archive/overnight/architecture-confidence'
HOME = MISSION/'scheduler'
MIN_CODEX_VERSION = (0, 165, 0)


def now():
    """Return the current UTC time as an ISO 8601 formatted string."""
    return datetime.now(timezone.utc).isoformat()


def atomic(path, value):
    """Write value as JSON to path atomically using a temp file and os.replace()."""
    path.parent.mkdir(parents=True, exist_ok=True)
    text = json.dumps(value, indent=2); json.loads(text)
    temp = path.with_name(path.name+'.'+uuid.uuid4().hex+'.tmp')
    with temp.open('w', encoding='utf-8') as stream:
        stream.write(text); stream.flush(); os.fsync(stream.fileno())
    os.replace(temp, path)


def read(path):
    """Read and parse JSON from the specified file path."""
    return json.loads(path.read_text(encoding='utf-8-sig'))


def sha(path):
    """Calculate and return the SHA-256 hash of the file's contents."""
    return hashlib.sha256(path.read_bytes()).hexdigest()


class Lease:
    """Kernel lock is released after a crash; stale metadata is never a lock."""
    def __init__(self, path): self.path, self.stream = path, None
    def acquire(self):
        """Acquire the lease lock. Returns True if successful, False otherwise."""
        self.path.parent.mkdir(parents=True, exist_ok=True)
        self.stream = self.path.open('a+b'); self.stream.seek(0)
        if self.path.stat().st_size == 0:
            self.stream.write(b'0'); self.stream.flush(); self.stream.seek(0)
        try:
            if os.name == 'nt':
                import msvcrt
                msvcrt.locking(self.stream.fileno(), msvcrt.LK_NBLCK, 1)
            else:
                import fcntl
                fcntl.flock(self.stream, fcntl.LOCK_EX | fcntl.LOCK_NB)
            return True
        except OSError:
            self.stream.close(); self.stream = None; return False
    def close(self):
        """Close the lease lock."""
        if self.stream is not None:
            self.stream.close(); self.stream = None


def child_identity(pid):
    """PID plus creation time, not PID alone. Unknown access fails closed."""
    if os.name != 'nt': return 'UNKNOWN'
    from ctypes import wintypes
    kernel = ctypes.WinDLL('kernel32', use_last_error=True)
    kernel.OpenProcess.restype = wintypes.HANDLE
    kernel.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
    kernel.GetProcessTimes.argtypes = [wintypes.HANDLE] + [ctypes.POINTER(wintypes.FILETIME)]*4
    kernel.GetExitCodeProcess.argtypes = [wintypes.HANDLE, ctypes.POINTER(wintypes.DWORD)]
    kernel.CloseHandle.argtypes = [wintypes.HANDLE]
    handle = kernel.OpenProcess(0x1000, False, pid)
    if not handle: return 'DEAD' if ctypes.get_last_error() == 87 else 'UNKNOWN'
    try:
        code = wintypes.DWORD()
        times = [wintypes.FILETIME() for _ in range(4)]
        if not kernel.GetExitCodeProcess(handle, ctypes.byref(code)): return 'UNKNOWN'
        if code.value != 259: return 'DEAD'
        if not kernel.GetProcessTimes(handle, *(ctypes.byref(t) for t in times)): return 'UNKNOWN'
        return (times[0].dwHighDateTime << 32) | times[0].dwLowDateTime
    finally: kernel.CloseHandle(handle)


def terminal_event(path):
    """Check if the path contains a terminal event (completed or failed)."""
    if not path.exists(): return False
    for line in path.read_text(encoding='utf-8', errors='replace').splitlines():
        try: event = json.loads(line)
        except ValueError: continue
        if event.get('type') in ('turn.completed', 'turn.failed'): return True
    return False


def reconcile_owned_child(control):
    """Reconcile the state of an owned child process."""
    path = control/'active-child.json'
    if not path.exists(): return None
    record = read(path)
    if record['status'] == 'TERMINAL': return None
    if not record.get('pid'):return 'BLOCKED_OWNED_CHILD_UNRECONCILED'
    identity = child_identity(record['pid'])
    if identity not in ('DEAD', 'UNKNOWN') and identity == record.get('creation_time'):
        return 'SKIP_PREVIOUS_SCHEDULED_CHILD_ACTIVE'
    # A dead CLI alone does not prove the associated turn stopped in a shared
    # background server. Require a saved terminal event, else human reconciliation.
    if identity != 'UNKNOWN' and terminal_event(Path(record['stdout'])):
        record['status']='TERMINAL'; record['reconciled']=now(); atomic(path, record)
        return None
    return 'BLOCKED_OWNED_CHILD_UNRECONCILED'


def slot_for(config, timestamp):
    """Calculate the slot for the given timestamp based on the configuration."""
    anchor = datetime.fromisoformat(config['anchor_utc'].replace('Z', '+00:00')).timestamp()
    return int((timestamp-anchor)//18000) if timestamp >= anchor else None


def before_activation(config, timestamp):
    """Check if the activation is before the specified timestamp."""
    value=config.get('activation_not_before_utc')
    return bool(value and timestamp < datetime.fromisoformat(value.replace('Z','+00:00')).timestamp())


def ordered_units(backlog):
    """Canonical ledger v2; a staged proposal is not a satisfied dependency."""
    if backlog.get('version') != 2:raise RuntimeError('Unsupported backlog schema')
    units=backlog['work_units'];index={u['id']:u for u in units}
    if len(index)!=len(units):raise RuntimeError('Duplicate work IDs')
    for u in units:
        if u.get('category','implementation') not in ('implementation','deployment','validation','assessment','reconciliation'):
            raise RuntimeError('Unsupported mission work category')
        if 'stage' in u and (type(u['stage']) is not int or u['stage'] not in (1,2,3,4)):
            raise RuntimeError('Unsupported mission stage')
        if not re.fullmatch(r'[a-z0-9][a-z0-9-]*',u['id']):raise RuntimeError('Unsafe work ID')
        if u['status'] not in ('NOT_STARTED','IN_PROGRESS','PASS','FAIL','BLOCKED') or u['priority'] not in ('P0','P1','P2'):
            raise RuntimeError('Invalid work status/priority')
        if any(d not in index for d in u.get('dependencies',[])):raise RuntimeError('Unknown dependency')
    return sorted((u for u in units if u['status']=='NOT_STARTED' and
                   all(index[d]['status']=='PASS' for d in u.get('dependencies',[]))),
                  key=lambda u:(u['priority'],u.get('order',units.index(u)),u['id']))


def completion_blocks(unit, completion):
    """Never replay PASS; explicit evidenced reactivation supersedes old blockers."""
    if not completion.exists():return False
    previous=read(completion)
    return not (previous.get('status') in ('BLOCKED','FAIL','FAILED','PROPOSED')
                and unit.get('reactivation_evidence')
                and unit.get('generation',0)>previous.get('generation',0))


def child_budget(unit, config, remaining):
    # Validation can consume90seconds after the child. Keep journal/teardown
    # time inside the run rather than starting a child at the last second.
    reserve=120 if unit.get('validation_commands') else 30
    available=int(remaining-reserve)
    return min(config['unit_timeout_seconds'],available) if available>=config.get('minimum_unit_budget_seconds',60) else 0


def quota_without_edits(checkpoint, stdout):
    """Only a terminal quota failure with unchanged owned files can auto-defer."""
    if not terminal_event(stdout):return False
    if not re.search(r'usage.limit|quota.exceeded|rate_limit_exceeded|credits.exhausted',stdout.read_text(encoding='utf-8',errors='replace'),re.I):return False
    return all((sha(ROOT/name) if (ROOT/name).is_file() else None)==digest
               for name,digest in checkpoint['input_hashes'].items())


def execution_policy():
    policy=read(MISSION/'results/autonomous-execution-policy.json')
    if (policy.get('checkpoint_every_work_item') is not True or
        policy.get('checkpoint_is_stop') is not False or
        policy.get('continue_after_pass_or_independent_block') is not True):
        raise RuntimeError('Continuous autonomous execution policy missing/incompatible; no launch')
    return policy


def conflicts(unit, operations):
    resources = set(unit['resources'])
    for op in operations.get('active', []):
        owned = op.get('resources', [])
        if isinstance(owned, str): owned = [owned]
        paths = op.get('paths', [])
        if isinstance(paths, dict): paths = list(paths.values())
        if isinstance(paths,str):paths=[paths]
        files=op.get('files',[])
        paths=list(paths)+[x.get('path','') if isinstance(x,dict) else x for x in files]
        for p in list(owned)+paths:
            value=str(p).replace('\\','/').rstrip('/')
            if any(value==r or value==str(ROOT/r).replace('\\','/') or (value and r.startswith(value+'/')) for r in resources): return True
    return False


def billing_environment():
    env = dict(os.environ)
    for key in ('OPENAI_API_KEY','CODEX_API_KEY','CODEX_ACCESS_TOKEN','OPENAI_BASE_URL',
                'AZURE_OPENAI_API_KEY','AZURE_OPENAI_ENDPOINT'):
        env.pop(key, None)
    return env


def auth_check(executable, env):
    version = subprocess.run([executable,'--version'],env=env,capture_output=True,text=True,timeout=20)
    match = re.fullmatch(r'codex-cli ([0-9]+)\.([0-9]+)\.([0-9]+)', version.stdout.strip())
    if version.returncode or not match:
        raise RuntimeError('Cannot verify a stable Codex CLI version; no package change or automatic upgrade')
    if tuple(map(int, match.groups())) < MIN_CODEX_VERSION:
        minimum = '.'.join(map(str, MIN_CODEX_VERSION))
        raise RuntimeError(f'Codex CLI {minimum} or newer required; no package change or automatic upgrade')
    status = subprocess.run([executable,'login','status'],env=env,capture_output=True,text=True,timeout=20)
    if status.returncode or 'Logged in using ChatGPT' not in status.stdout+status.stderr:
        raise RuntimeError('Saved ChatGPT subscription authentication not confirmed; never use API billing')
    config = tomllib.loads((Path.home()/'.codex/config.toml').read_text())
    if config.get('model_provider') not in (None,'openai') or config.get('model_providers',{}).get('openai'):
        raise RuntimeError('Custom provider requires review; refusing possible API billing')
    return {'version':version.stdout.strip(),'authentication':'ChatGPT','api_key_environment':'removed in child only'}


def command(executable, workspace, final, schema):
    return [executable,'exec','--sandbox','workspace-write','--json','--color','never',
            '-c','forced_login_method="chatgpt"','-c','approval_policy="never"',
            '-m','gpt-6.1-sol','-C',str(workspace),'--output-schema',str(schema),
            '--output-last-message',str(final),'-']


def snapshot(unit, workspace):
    digests = {}
    inputs = workspace/'inputs'; inputs.mkdir(parents=True)
    names = unit['resources'] + [
        'archive/overnight/architecture-confidence/CHECKPOINT.md',
        'archive/overnight/architecture-confidence/state.json',
        'archive/overnight/architecture-confidence/operations.json',
        'archive/overnight/architecture-confidence/changes.json',
        'archive/overnight/architecture-confidence/baseline.json',
        'archive/overnight/architecture-confidence/results/autonomous-execution-policy.json',
        'archive/overnight/architecture-confidence/results/resume-backlog.json']
    for name in names:
        if name.startswith('runtime:'):continue
        source = (ROOT/name).resolve()
        if not source.is_relative_to(ROOT): raise RuntimeError('Invalid snapshot source: '+name)
        if not source.exists() and name in unit['resources']:
            digests[name]=None
            continue
        if not source.is_file():raise RuntimeError('Invalid snapshot source: '+name)
        data = source.read_bytes(); digest = hashlib.sha256(data).hexdigest()
        if sha(source) != digest: raise RuntimeError('Source changed during snapshot')
        # Protected instruction files must never be created/copied as AGENTS.md.
        # The snapshot is plain text; native ancestor instruction discovery remains.
        target=inputs/name
        if source.name.lower()=='agents.md':target=target.with_name(source.name+'.instructions.txt')
        target.parent.mkdir(parents=True,exist_ok=True);target.write_bytes(data)
        if name in unit['resources']: digests[name] = digest
    # Never create or change ANY AGENTS.md. Native parent instruction discovery
    # applies; copy instruction text only into an ordinary input .txt file.
    agents = [ROOT/'AGENTS.md']
    for resource in unit['resources']:
        if resource.startswith('runtime:'):continue
        p = (ROOT/resource).parent
        while p != ROOT:
            if p.exists():agents += [x for x in p.iterdir() if x.is_file() and x.name.lower()=='agents.md']
            p=p.parent
    text='\n\n'.join(str(p.relative_to(ROOT))+'\n'+p.read_text() for p in sorted(set(agents)))
    (inputs/'applicable-agent-instructions.txt').write_text(text,encoding='utf-8')
    return digests


def execute_unit(unit, run, config, env):
    folder = run/unit['id']; folder.mkdir()
    workspace=folder/'workspace'; workspace.mkdir()
    digests=snapshot(unit,workspace)
    if conflicts(unit,{'active':[o for o in read(MISSION/'operations.json').get('active',[]) if o.get('owner') != run.name]}): return {'unit':unit['id'],'status':'SKIP_CONFLICT'}
    final=folder/'final.json';stdout=folder/'events.jsonl';stderr=folder/'stderr.log'
    args=command(config['codex_executable'],ROOT,final,HOME/'response-schema.json')
    prompt = ('Implement the authorized VibeSetup mission work unit '+unit['id']+': '+unit['objective']+'\n'
              'Working directory is the real repository. Read applicable AGENTS.md and overnight/architecture-confidence/CHECKPOINT.md, results/resume-backlog.json, operations.json, changes.json, state.json and results/autonomous-execution-policy.json. '
              'This unit is owned by scheduled worker '+run.name+'. Respect all other operation owners; skip conflicting files. '
              'Edit/create ONLY declared resources '+json.dumps(unit['resources'])+' and tests explicitly declared there. Do not touch protected AGENTS files or historical evidence. '
              'Implement and run bounded offline tests. Return PASS only for implemented, tested changes; FAIL for failed tests; BLOCKED for missing prerequisites. Record exact test commands and results in findings. '
              'The parent worker owns checkpoint/backlog/operation writes; return your result for atomic persistence. Never rewrite those shared journals yourself. '
              'No paid API calls, downloads, package changes, model eviction/promotion, security/credential changes, Git commits/pushes or blocked32k retry. Runtime access/deployment only under explicit four-stage category authorization below; implementation-only items remain offline. '
              'Use existing command-tool PowerShell builtins; avoid unnecessary nested pwsh.exe WindowsApps alias launches. Never bypass a denied operation. '
              'Criteria: '+json.dumps(unit.get('pass_criteria'))+'. Checkpoint is not stop: parent persists your work then immediately selects the next independent eligible unit.')
    if unit.get('category') in ('deployment','validation','assessment','reconciliation'):
        prompt += ('\nFOUR-STAGE AUTHORIZATION: existing SSH/read-only diagnostics are permitted. Targeted runtime code deployment and directly affected user-service restart are permitted ONLY for category deployment, after actual idle/model/owner baseline, preserved private settings, backup and durable operation record. No elevation, security/network/credential changes or unrestricted sandbox. If an operation is denied, record exact executable/host/path/privilege and stop that operation; never bypass it. '
                   'Write owned evidence under overnight/architecture-confidence/evidence/'+unit['id']+'/ and result under results/'+unit['id']+'.json. Runtime category PASS requires result status PASS, runtime_verified true, evidence_paths listing actual saved command/result evidence and explicit remaining limitations. Offline tests alone cannot validate deployment. Preserve private values; never print secrets. Parent owns shared deployment reconciliation; include proposed mapping updates in owned result, not another owner files.')
    (folder/'prompt.txt').write_text(prompt,encoding='utf-8')
    checkpoint={'unit':unit['id'],'owner':run.name,'status':'STARTED','started':now(),'generation':unit.get('generation',0),
                'input_hashes':digests,'command':args,'deadline_unix':time.time()+config['unit_timeout_seconds'],
                'scope':'AUTHORIZED_REPOSITORY_IMPLEMENTATION','next_action':'Reconcile active-child and terminal events before any retry'}
    atomic(folder/'checkpoint.json',checkpoint)
    active=HOME/'active-child.json'
    atomic(active,{'status':'LAUNCHING','owner':run.name,'unit':unit['id'],
                   'pid':None,'stdout':str(stdout),'started':now()})
    with stdout.open('w',encoding='utf-8') as out, stderr.open('w',encoding='utf-8') as err:
        child=subprocess.Popen(args,env=env,cwd=workspace,stdin=subprocess.PIPE,stdout=out,stderr=err,text=True)
        child_record={'status':'STARTED','owner':run.name,'unit':unit['id'],'pid':child.pid,
                      'creation_time':child_identity(child.pid),'stdout':str(stdout),'started':now()}
        atomic(active,child_record)
        try:
            child.communicate(prompt,timeout=config['unit_timeout_seconds'])
        except subprocess.TimeoutExpired:
            # Only this exact child handle, never an existing interactive Codex,
            # shared server, descendant tree or session. Unknown turn => gate future workers.
            child.terminate()
            try:child.wait(timeout=10)
            except subprocess.TimeoutExpired:pass
            child_record['status']='UNRECONCILED_TIMEOUT';atomic(active,child_record)
            checkpoint.update(status='BLOCKED_TIMEOUT',finished=now(),next_action='Verify only this scheduled turn ended; do not clear marker or start new workers blindly')
            atomic(folder/'checkpoint.json',checkpoint);return checkpoint
    terminal=terminal_event(stdout)
    if terminal:
        child_record.update(status='TERMINAL',exit=child.returncode);atomic(active,child_record)
    checkpoint.update(exit=child.returncode,finished=now())
    if not terminal:
        checkpoint.update(status='BLOCKED_UNKNOWN_TURN',next_action='Inspect owned child/turn; do not launch another scheduled worker')
    elif child.returncode != 0 or not final.exists():
        checkpoint.update(status='DEFERRED_QUOTA' if quota_without_edits(checkpoint,stdout) else 'FAILED',next_action='No same-run retry; terminal unchanged quota failures may retry at next scheduled occurrence')
    elif conflicts(unit,{'active':[o for o in read(MISSION/'operations.json').get('active',[]) if o.get('owner') != run.name]}):
        checkpoint.update(status='SKIP_CONFLICT',next_action='Keep staged response; no root application, select independent unit')
    else:
        result=read(final)
        if result.get('work_unit') != unit['id'] or result.get('status') not in ('PASS','FAIL','BLOCKED'):
            checkpoint.update(status='FAILED',next_action='Review invalid final response; no automatic retry')
        else:
            checkpoint.update(status=result['status'],result=str(final),next_action='Implementation result durable; parent reconciles ledger and selects independent work')
    atomic(folder/'checkpoint.json',checkpoint)
    return checkpoint


def acceptance_record_valid(category, record):
    """Admit saved proof at its stated scope; this is not a functional oracle."""
    paths=record.get('evidence_paths')
    if not isinstance(paths,list) or not paths:return False
    for name in paths:
        if not isinstance(name,str) or not name:return False
        path=(ROOT/name).resolve()
        if not path.is_relative_to(MISSION.resolve()) or not path.is_file():return False
    proof=record.get('runtime_verified') is True
    if category=='reconciliation':
        proof=proof or record.get('historical_runtime_evidence_reconciled') is True or record.get('repository_verified') is True
    return record.get('status')=='PASS' and proof


def implement_owned_unit(unit, run, config, env):
    """Hold cooperative mission lease; persist ownership before repository edits."""
    lease=Lease(MISSION/'mission-write.lock')
    if not lease.acquire():return {'unit':unit['id'],'status':'SKIP_CONFLICT'}
    try:
        operations=read(MISSION/'operations.json')
        if conflicts(unit,operations):return {'unit':unit['id'],'status':'SKIP_CONFLICT'}
        operation={'id':unit['id'],'owner':run.name,'status':'IN_PROGRESS',
                   'resources':unit['resources'],'started':now(),
                   'rollback':'Use this run input snapshots; never overwrite subsequent foreign edits',
                   'deadline_unix':time.time()+config['unit_timeout_seconds']}
        operations.setdefault('active',[]).append(operation);atomic(MISSION/'operations.json',operations)
        protected={str(p):sha(p) for p in ROOT.rglob('*.md') if p.name.lower()=='agents.md'}
        outcome=execute_unit(unit,run,config,env)
        if outcome['status']=='PASS':
            validations=unit.get('validation_commands',[])
            runtime_category=unit.get('category') in ('deployment','validation','assessment','reconciliation')
            if runtime_category:
                record=MISSION/'results'/(unit['id']+'.json')
                acceptance=read(record) if record.exists() else {}
                if not acceptance_record_valid(unit['category'],acceptance):
                    outcome.update(status='BLOCKED',validation='Missing owned runtime acceptance and saved command evidence; offline tests are insufficient')
            if not validations and not runtime_category:
                outcome.update(status='BLOCKED',validation='No independent validation command registered')
            for args in validations:
                # Only existing Python unittest invocations; never arbitrary shell text.
                python_test=len(args)==3 and args[:2]==['unittest','discover'] and re.fullmatch(r'test_[a-z0-9_]+\.py',args[2])
                ps_test=len(args)==2 and args[0]=='pwsh-test' and re.fullmatch(r'Test-[A-Za-z0-9]+\.ps1',args[1])
                if not python_test and not ps_test:
                    outcome.update(status='BLOCKED',validation='Unsafe validation specification');break
                argv=[sys.executable,'-B','-m','unittest','discover','-s','tests','-p',args[2]] if python_test else ['pwsh.exe','-NoProfile','-NonInteractive','-File',str(ROOT/'tests'/args[1])]
                checked=subprocess.run(argv,cwd=ROOT,capture_output=True,text=True,timeout=90)
                atomic(run/unit['id']/('validation-'+args[-1]+'.json'),{'exit':checked.returncode,'stdout':checked.stdout,'stderr':checked.stderr})
                if checked.returncode:outcome.update(status='FAIL');break
        if any(not Path(p).exists() or sha(Path(p))!=h for p,h in protected.items()):
            outcome.update(status='BLOCKED_PROTECTED_FILE_CHANGED')
        # Unknown/active turn retains its operation: recovery always precedes new work.
        atomic(run/unit['id']/'checkpoint.json',outcome)
        if outcome['status'].startswith('BLOCKED_'):return outcome
        operations=read(MISSION/'operations.json')
        operations['active']=[o for o in operations.get('active',[]) if not(o.get('id')==unit['id'] and o.get('owner')==run.name)]
        operations.setdefault('completed',[]).append(dict(operation,status=outcome['status'],finished=now(),evidence=str(run/unit['id'])))
        atomic(MISSION/'operations.json',operations)
        backlog=read(MISSION/'results/resume-backlog.json')
        for entry in backlog['work_units']:
            if entry['id']==unit['id']:
                entry.update(status='NOT_STARTED' if outcome['status']=='DEFERRED_QUOTA' else outcome['status'] if outcome['status'] in ('PASS','FAIL','BLOCKED') else 'FAIL',evidence_paths=[str(run/unit['id']/'checkpoint.json')],finished=now())
        atomic(MISSION/'results/resume-backlog.json',backlog)
        changes=read(MISSION/'changes.json');changes.setdefault('entries',[]).append({'id':unit['id'],'owner':run.name,'result':outcome['status'],'resources':unit['resources'],'evidence':str(run/unit['id']),'rollback':'Inspect original input snapshots and current hashes before restoring owned files'})
        atomic(MISSION/'changes.json',changes)
        state=read(MISSION/'state.json');state.update(step=unit['id'],current_stage=unit.get('stage'),updated=now(),next_action='Select next eligible independent ledger item; inspect active operations first')
        atomic(MISSION/'state.json',state)
        cp=MISSION/'CHECKPOINT.md'
        text=cp.read_text(encoding='utf-8')+'\n\nScheduled implementation checkpoint '+now()+': '+unit['id']+' '+outcome['status']+'; evidence '+str(run/unit['id'])+'. Read current ledger/state/operations for next action.\n'
        temporary=cp.with_name(cp.name+'.'+uuid.uuid4().hex+'.tmp')
        with temporary.open('w',encoding='utf-8') as stream:stream.write(text);stream.flush();os.fsync(stream.fileno())
        os.replace(temporary,cp)
        return outcome
    finally:lease.close()


def run_worker(dry_run=False, manual=False, home=None):
    global HOME
    if home is not None: HOME=Path(home)
    run=HOME/'runs'/(datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%S%fZ')+'-'+uuid.uuid4().hex[:8])
    run.mkdir(parents=True)
    result={'run_id':run.name,'owner_pid':os.getpid(),'started':now(),'status':'STARTED','dry_run':dry_run,'manual':manual,'units':[],
            'worker_context':{'sid':os.environ.get('VIBE_SCHEDULER_USER_SID'),'elevated':os.environ.get('VIBE_SCHEDULER_ADMIN')}}
    def finish(status, code=0):
        result.update(status=status,finished=now(),exit_code=code)
        atomic(run/'summary.json',result);atomic(run/'CHECKPOINT.json',dict(result,next_action='Read this run and owned-child journal; skip completed units; no shared mission JSON was modified'))
        print(json.dumps({'run_id':run.name,'status':status,'exit':code}));return code
    lock=Lease(HOME/'worker.lock')
    if not lock.acquire():return finish('SKIP_SCHEDULED_WORKER_ACTIVE')
    try:
        blocked=reconcile_owned_child(HOME)
        if blocked:return finish(blocked,2 if blocked.startswith('BLOCKED') else 0)
        config=read(HOME/'config.json')
        if not dry_run and result['worker_context'] != {'sid':config['expected_user_sid'],'elevated':'False'}:
            raise RuntimeError('Non-elevated existing-user worker context not verified')
        slot=slot_for(config,time.time())
        result['slot']=slot
        # Dry run never consumes a scheduled occurrence and never launches exec.
        if not dry_run and not manual:
            if before_activation(config,time.time()):return finish('WAIT_FUTURE_ANCHORED_OCCURRENCE')
            if slot is None:return finish('NOT_DUE')
            slot_file=HOME/'slots'/(str(slot)+'.json')
            if slot_file.exists():return finish('SKIP_OCCURRENCE_ALREADY_RECORDED')
            atomic(slot_file,{'owner':run.name,'status':'STARTED','at':now()})
        env=billing_environment()
        result['execution_policy']=execution_policy()
        backlog=read(MISSION/'results/resume-backlog.json')
        # Recover completed unit checkpoints if the parent died between durable
        # per-unit completion and updating its scheduler-only completion index.
        for previous in sorted((HOME/'runs').glob('*/*/checkpoint.json')):
            done=read(previous)
            if done.get('status') in ('PROPOSED','BLOCKED','FAILED','PASS','FAIL'):
                index=HOME/'completions'/(done['unit']+'.json')
                if not index.exists():atomic(index,dict(done,reconciled_from=str(previous)))
        # Read every source-of-truth journal; never take an operation from its owner.
        for name in ('state.json','operations.json','changes.json','baseline.json'):read(MISSION/name)
        if not (MISSION/'CHECKPOINT.md').is_file():raise RuntimeError('Missing authoritative checkpoint')
        eligible=[u for u in ordered_units(backlog) if not completion_blocks(u,HOME/'completions'/(u['id']+'.json'))]
        if not dry_run and not eligible:
            result.update(stop_reason='No eligible canonical work; no auth or inference launched',inference_requests=0)
            if not manual:atomic(slot_file,{'owner':run.name,'status':'COMPLETE','at':now()})
            return finish('NO_ELIGIBLE_WORK')
        result['auth']=auth_check(config['codex_executable'],env)
        deadline=time.monotonic()+config['run_timeout_seconds']
        processed=0
        seen=set()
        while True:
            # A newly satisfied dependency is eligible in this same run.
            backlog=read(MISSION/'results/resume-backlog.json')
            eligible=[u for u in ordered_units(backlog) if u['id'] not in seen and not completion_blocks(u,HOME/'completions'/(u['id']+'.json'))]
            if not eligible:break
            unit=eligible[0];seen.add(unit['id'])
            execution_policy()  # Revalidate between work items without touching another owner.
            # A checkpoint/work-unit completion is never itself a stop condition.
            # Reserve enough time for another bounded unit instead of a one-item cap.
            if not dry_run and deadline-time.monotonic()<config.get('minimum_unit_budget_seconds',60):
                return finish('BUDGET_CHECKPOINTED')
            if time.monotonic()>=deadline:return finish('BOUNDED_RUN_COMPLETE')
            completion=HOME/'completions'/(unit['id']+'.json')
            if completion_blocks(unit,completion):continue
            if conflicts(unit,read(MISSION/'operations.json')):
                result['units'].append({'unit':unit['id'],'status':'SKIP_CONFLICT'});continue
            with ExitStack() as leases:
                acquired=True
                for resource in sorted(unit['resources']):
                    lease=Lease(HOME/'leases'/(hashlib.sha256(resource.encode()).hexdigest()+'.lock'))
                    if not lease.acquire():acquired=False;break
                    leases.callback(lease.close)
                if not acquired:
                    result['units'].append({'unit':unit['id'],'status':'SKIP_CONFLICT'});continue
                if dry_run:
                    result['units'].append({'unit':unit['id'],'status':'DRY_RUN_ELIGIBLE'});processed+=1;continue
                budget=child_budget(unit,config,deadline-time.monotonic())
                if not budget:return finish('BUDGET_CHECKPOINTED')
                bounded=dict(config,unit_timeout_seconds=budget)
                outcome=implement_owned_unit(unit,run,bounded,env);result['units'].append(outcome)
                processed+=1
                atomic(run/'CHECKPOINT.json',dict(result,next_action='Last implementation durable; reconcile owned child before advancing'))
                if outcome['status'] in ('PASS','FAIL','BLOCKED','FAILED'):
                    atomic(completion,dict(outcome,owner=run.name))
                if outcome['status'].startswith('BLOCKED_'):return finish(outcome['status'],2)
                if outcome['status']=='DEFERRED_QUOTA':return finish('QUOTA_DEFERRED')
        if not dry_run and not manual:atomic(slot_file,{'owner':run.name,'status':'COMPLETE','at':now()})
        if not dry_run and not result['units']:
            result['stop_reason']='No NOT_STARTED work with all canonical dependencies PASS; no Codex inference launched'
            result['inference_requests']=0
            return finish('NO_ELIGIBLE_WORK')
        return finish('DRY_RUN_PASS' if dry_run else 'COMPLETE')
    except Exception as error:
        result['error_type']=type(error).__name__;result['error']=str(error)
        return finish('FAILED_FAST',1)
    finally:lock.close()


if __name__=='__main__':
    parser=argparse.ArgumentParser();parser.add_argument('--dry-run',action='store_true');parser.add_argument('--manual',action='store_true')
    args=parser.parse_args();raise SystemExit(run_worker(args.dry_run,args.manual))
