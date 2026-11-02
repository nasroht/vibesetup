"""Production dispatcher readiness functions with a fully mocked LM Studio CLI."""
import ast
import asyncio
import json
from pathlib import Path
import unittest
from unittest.mock import Mock

ROOT=Path(__file__).resolve().parents[1]


def model(identifier='deep',**fields):
    return dict(type='llm',identifier=identifier,status='idle',queued=0,contextLength=24576,parallel=1,**fields)


class ResidencyFaultTests(unittest.IsolatedAsyncioTestCase):
    def setUp(self):
        self.models=[model()];self.calls=[];self.unload_code=0;self.load_code=0
        self.ghost=False;self.loaded_override=None;self.block_unload=False
        self.entered=asyncio.Event();self.unblock=asyncio.Event()
        async def run_lms(*args,**kwargs):
            self.calls.append(args)
            if args[0]=='ps':return 0,json.dumps(self.models).encode(),b''
            if args[0]=='unload':
                if self.block_unload:self.entered.set();await self.unblock.wait()
                if not self.unload_code and not self.ghost:self.models=[]
                return self.unload_code,b'',b''
            if args[0]=='load':
                if not self.load_code:self.models=[self.loaded_override or model(args[1])]
                return self.load_code,b'',b''
            raise AssertionError('Unexpected CLI mutation')
        self.ns=dict(asyncio=asyncio,json=json,logger=Mock(),run_lms=run_lms,
                     swap_lock=asyncio.Lock(),LMS_BIN='mock-lms',DEEP_MODEL_ID='deep',RESEARCH_MODEL_ID='research',
                     DEEP_CONTEXT_LENGTH=24576,RESEARCH_CONTEXT_LENGTH=24576,
                     current_model_info=None,current_loaded_model=None)
        tree=ast.parse((ROOT/'templates/services/mac-model-dispatcher.py').read_text())
        nodes=[n for n in tree.body if isinstance(n,(ast.FunctionDef,ast.AsyncFunctionDef)) and n.name in ('check_active_model','build_load_args','ensure_model_loaded')]
        exec(compile(ast.Module(body=nodes,type_ignores=[]),'real-dispatcher-readiness','exec'),self.ns)
    async def ensure(self,target='research'):return await self.ns['ensure_model_loaded'](target)
    def no_mutation(self):self.assertFalse([c for c in self.calls if c[0]!='ps'])
    async def test_unknown_resident_never_evicted(self):
        self.models=[model('foreign')];self.assertFalse(await self.ensure());self.no_mutation()
    async def test_busy_or_queued_resident_never_evicted(self):
        for field,value in [('status','busy'),('queued',1)]:
            self.models=[model()];self.models[0][field]=value;self.calls=[]
            self.assertFalse(await self.ensure());self.no_mutation()
    async def test_unknown_queue_is_not_idle_proof(self):
        self.models[0].pop('queued')
        self.assertFalse(await self.ensure());self.no_mutation()
    async def test_multiple_llms_never_evicted(self):
        self.models=[model(),model('research')];self.assertFalse(await self.ensure());self.no_mutation()
    async def test_failed_unload_never_loads_replacement(self):
        self.unload_code=1;self.assertFalse(await self.ensure());self.assertFalse(any(c[0]=='load' for c in self.calls))
    async def test_unverified_unload_never_loads_replacement(self):
        self.ghost=True;self.assertFalse(await self.ensure());self.assertFalse(any(c[0]=='load' for c in self.calls))
    async def test_failed_replacement_does_not_retry_or_evict_unknown_state(self):
        self.load_code=1;self.assertFalse(await self.ensure());self.assertEqual(sum(c[0]=='load' for c in self.calls),1)
    async def test_wrong_post_load_context_is_not_ready(self):
        self.loaded_override=model('research');self.loaded_override['contextLength']=32768
        self.assertFalse(await self.ensure())
    async def test_missing_post_load_queue_is_not_ready(self):
        self.loaded_override=model('research');self.loaded_override.pop('queued')
        self.assertFalse(await self.ensure())
    async def test_verified_mock_swap_and_incumbent_context_stay_exact(self):
        self.assertTrue(await self.ensure());self.assertEqual(self.models[0]['contextLength'],24576)
        loads=[c for c in self.calls if c[0]=='load'];self.assertEqual(loads[0][-3:],('--parallel','1','-y'))
    async def test_cancellation_during_unload_does_not_load_and_releases_swap_lock(self):
        self.block_unload=True;task=asyncio.create_task(self.ensure());await asyncio.wait_for(self.entered.wait(),1)
        task.cancel()
        with self.assertRaises(asyncio.CancelledError):await task
        self.assertFalse(self.ns['swap_lock'].locked());self.assertFalse(any(c[0]=='load' for c in self.calls))


if __name__=='__main__':unittest.main()
