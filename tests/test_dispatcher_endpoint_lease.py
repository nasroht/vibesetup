"""New extracted-handler regression; no dispatcher import, network or model calls."""
import ast
import asyncio
import json
from types import SimpleNamespace
from pathlib import Path
import unittest
from unittest.mock import Mock

ROOT=Path(__file__).resolve().parents[1]


class EndpointLeaseTests(unittest.IsolatedAsyncioTestCase):
    def setup_handler(self, callback):
        tree=ast.parse((ROOT/'templates/services/mac-model-dispatcher.py').read_text())
        fn=next(n for n in tree.body if isinstance(n,ast.AsyncFunctionDef) and n.name=='proxy_handler')
        self.lock=asyncio.Lock()
        ns={'asyncio':asyncio,'inference_lease':self.lock,'_proxy_under_lease':callback,
            'LEASE_ACQUIRE_TIMEOUT':15,
            'INFERENCE_PATHS':frozenset(('v1/chat/completions','chat/completions','v1/completions','completions','v1/responses','responses'))}
        exec(compile(ast.Module(body=[fn],type_ignores=[]),'handler','exec'),ns)
        return ns['proxy_handler']
    async def test_all_inference_paths_hold_lease_and_release_on_error(self):
        async def callback(request):
            self.assertTrue(self.lock.locked(),request.match_info['tail'])
            raise ValueError('synthetic upstream failure')
        handler=self.setup_handler(callback)
        for path in ('v1/chat/completions','v1/completions','completions','v1/responses','responses'):
            request=type('Request',(),{'match_info':{'tail':path}})()
            with self.assertRaises(ValueError):await handler(request)
            self.assertFalse(self.lock.locked())
    async def test_legacy_response_waits_until_active_stream_releases(self):
        entered=asyncio.Event();release=asyncio.Event();seen=[]
        async def callback(request):
            seen.append(request.match_info['tail'])
            if len(seen)==1:entered.set();await release.wait()
        handler=self.setup_handler(callback)
        req=lambda p:type('Request',(),{'match_info':{'tail':p}})()
        first=asyncio.create_task(handler(req('v1/chat/completions')));await entered.wait()
        second=asyncio.create_task(handler(req('v1/responses')))
        try:
            await asyncio.sleep(0);self.assertEqual(seen,['v1/chat/completions'])
        finally:release.set();await asyncio.gather(first,second)
        self.assertEqual(seen,['v1/chat/completions','v1/responses'])
    async def test_metadata_path_does_not_take_inference_lease(self):
        async def callback(request):self.assertFalse(self.lock.locked())
        handler=self.setup_handler(callback)
        await handler(type('Request',(),{'match_info':{'tail':'v1/models'}})())


class LegacyForwardingLeaseTests(unittest.IsolatedAsyncioTestCase):
    """New failure boundaries using actual handlers and an entirely fake backend."""

    PATHS = ('chat/completions', 'v1/completions', 'completions',
             'v1/responses', 'responses')

    def setup_forwarder(self, path, stage, error=None):
        self.events = []
        self.entered = asyncio.Event()
        self.continue_stage = asyncio.Event()
        self.queued = asyncio.Event()
        test = self

        class Lease(asyncio.Lock):
            async def acquire(self):
                if self.locked():
                    test.queued.set()
                return await super().acquire()

            def release(self):
                test.events.append('lease.release')
                super().release()

        self.lock = Lease()

        async def boundary(name):
            self.assertTrue(self.lock.locked(), name)
            self.events.append(name)
            if stage == name:
                self.entered.set()
                await self.continue_stage.wait()
                if error is not None:
                    raise error

        class Context:
            def __init__(self, name, value):
                self.name, self.value = name, value

            async def __aenter__(self):
                await boundary(self.name + '.enter')
                return self.value

            async def __aexit__(self, *exc):
                await boundary(self.name + '.exit')
                return False

        class Content:
            async def iter_any(self):
                await boundary('upstream.read')
                yield b'data: offline\n\n'

        class Response:
            def __init__(self, status=200, **kwargs):
                self.status = status
                self.prepared = False

            async def prepare(self, request):
                await boundary('downstream.prepare')
                self.prepared = True

            async def write(self, chunk):
                await boundary('downstream.write')

            async def write_eof(self):
                await boundary('downstream.eof')

        async def read_body():
            await boundary('request.read')
            return b'{"model":"vibe-deep","stream":true}'

        async def ensure_model(model):
            self.assertEqual(model, 'offline-deep')
            await boundary('model.ready')
            return True

        upstream = SimpleNamespace(status=200, reason='OK', headers={}, content=Content())

        def backend_request(**kwargs):
            self.assertEqual(kwargs['url'], 'http://offline.invalid/' + path)
            self.assertEqual(json.loads(kwargs['data'])['model'], 'offline-deep')
            self.assertEqual(int(kwargs['headers']['Content-Length']), len(kwargs['data']))
            self.assertNotIn('Host', kwargs['headers'])
            return Context('upstream', upstream)

        session = SimpleNamespace(request=backend_request)
        self.recovery = Mock(side_effect=AssertionError('No recovery allowed in offline fixture'))
        ns = {
            'asyncio': asyncio, 'json': json, 'inference_lease': self.lock,
            'web': SimpleNamespace(Request=object, Response=Response, StreamResponse=Response),
            'logger': Mock(), 'LM_STUDIO_URL': 'http://offline.invalid',
            'DEEP_MODEL_ID': 'offline-deep', 'RESEARCH_MODEL_ID': 'offline-research',
            'ensure_model_loaded': ensure_model, 'UPSTREAM_SOCK_READ_TIMEOUT': 170,
            'ClientTimeout': lambda **kwargs: kwargs,
            'ClientSession': lambda **kwargs: Context('session', session),
            'OOM_SIGNATURES': (b'offline-oom',), 'schedule_oom_recovery': self.recovery,
            'LEASE_ACQUIRE_TIMEOUT': 15,
        }
        tree = ast.parse((ROOT / 'templates/services/mac-model-dispatcher.py').read_text())
        nodes = [node for node in tree.body if
                 (isinstance(node, ast.AsyncFunctionDef) and
                  node.name in ('proxy_handler', '_proxy_under_lease')) or
                 (isinstance(node, ast.Assign) and any(
                     isinstance(target, ast.Name) and target.id == 'INFERENCE_PATHS'
                     for target in node.targets))]
        exec(compile(ast.Module(body=nodes, type_ignores=[]), 'offline-forwarder', 'exec'), ns)
        self.handler = ns['proxy_handler']
        self.request = SimpleNamespace(match_info={'tail': path}, read=read_body,
                                       headers={'Host': 'dispatcher.invalid'}, method='POST')

    async def asyncTearDown(self):
        # Even an assertion failure must not leave a blocked task behind.
        for task in getattr(self, 'tasks', []):
            if not task.done():
                task.cancel()
        if getattr(self, 'tasks', []):
            await asyncio.wait_for(asyncio.gather(*self.tasks, return_exceptions=True), 2)

    async def start_at_boundary(self):
        task = asyncio.create_task(self.handler(self.request))
        self.tasks = getattr(self, 'tasks', []) + [task]
        await asyncio.wait_for(self.entered.wait(), 2)
        return task

    def assert_cleanup(self, stage):
        # A context whose __aenter__ failed was never entered and needs no exit.
        stages = ('request.read', 'model.ready', 'session.enter', 'upstream.enter',
                  'downstream.prepare', 'upstream.read', 'downstream.write', 'downstream.eof')
        index = stages.index(stage)
        expected = []
        if index > stages.index('upstream.enter'):
            expected.append('upstream.exit')
        if index > stages.index('session.enter'):
            expected.append('session.exit')
        expected.append('lease.release')
        self.assertEqual([event for event in self.events if event.endswith(('.exit', '.release'))], expected)
        self.assertFalse(self.lock.locked())
        self.recovery.assert_not_called()

    async def test_legacy_active_cancellation_unwinds_backend_before_release(self):
        for path in self.PATHS:
            for stage in ('request.read', 'model.ready', 'session.enter', 'upstream.enter',
                          'downstream.prepare', 'upstream.read', 'downstream.write', 'downstream.eof'):
                with self.subTest(path=path, stage=stage):
                    self.setup_forwarder(path, stage)
                    task = await self.start_at_boundary()
                    task.cancel()
                    with self.assertRaises(asyncio.CancelledError):
                        await asyncio.wait_for(task, 2)
                    self.assert_cleanup(stage)
                    # A fresh request must be able to acquire and finish after cancellation.
                    self.continue_stage.set()
                    self.assertEqual((await asyncio.wait_for(self.handler(self.request), 2)).status, 200)
                    self.assertFalse(self.lock.locked())

    async def test_legacy_transport_exceptions_unwind_backend_before_release(self):
        for path in self.PATHS:
            for stage in ('request.read', 'model.ready', 'session.enter', 'upstream.enter',
                          'downstream.prepare', 'upstream.read', 'downstream.write', 'downstream.eof'):
                with self.subTest(path=path, stage=stage):
                    failure = ConnectionError('synthetic offline transport failure')
                    self.setup_forwarder(path, stage, failure)
                    task = await self.start_at_boundary()
                    self.continue_stage.set()
                    if stage in ('request.read', 'model.ready', 'session.enter'):
                        with self.assertRaises(ConnectionError) as caught:
                            await asyncio.wait_for(task, 2)
                        self.assertIs(caught.exception, failure)
                    else:
                        response = await asyncio.wait_for(task, 2)
                        self.assertEqual(response.status, 502 if stage in (
                            'upstream.enter', 'downstream.prepare') else 200)
                    self.assert_cleanup(stage)
                    # Assert availability independently of the forwarding implementation.
                    await asyncio.wait_for(self.lock.acquire(), 2)
                    self.lock.release()

    async def test_legacy_queued_cancellation_preserves_active_owner(self):
        for path in self.PATHS:
            with self.subTest(path=path):
                self.setup_forwarder(path, 'upstream.read')
                active = await self.start_at_boundary()
                queued = asyncio.create_task(self.handler(self.request))
                self.tasks.append(queued)
                await asyncio.wait_for(self.queued.wait(), 2)
                queued.cancel()
                with self.assertRaises(asyncio.CancelledError):
                    await asyncio.wait_for(queued, 2)
                self.assertTrue(self.lock.locked())
                self.assertNotIn('lease.release', self.events)
                self.assertEqual(self.events.count('request.read'), 1)
                self.continue_stage.set()
                self.assertEqual((await asyncio.wait_for(active, 2)).status, 200)
                self.assert_cleanup('upstream.read')
                self.assertEqual((await asyncio.wait_for(self.handler(self.request), 2)).status, 200)
                self.assertFalse(self.lock.locked())


if __name__=='__main__':unittest.main()
