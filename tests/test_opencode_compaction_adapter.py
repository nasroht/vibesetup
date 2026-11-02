"""New adapter boundary controls. No CLI, model, network or historical reruns."""
import copy
import importlib.util
import json
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location('compaction_adapter', ROOT / 'archive/overnight/architecture-confidence/evidence/s2-compaction-adapter-offline-008/adapter.py')
a = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = a
SPEC.loader.exec_module(a)


class MockAPI:
    offline_only = True

    def __init__(self):
        self.calls = []
        self.session = {'data': {'id': 'ses_owned', 'projectID': 'project_owned',
                                'time': {'created': 100}, 'model': dict(a.LOCAL_MODEL)}}
        self.admission = {'data': {'id': 'msg_new', 'sessionID': 'ses_owned',
                                  'type': 'compaction', 'delivery': 'queue',
                                  'time': {'created': 101}, 'payload': {}}}
        self.event = {'session_id': 'ses_owned', 'raw_evidence': 'MOCK/event',
                      'message': {'id': 'msg_new', 'type': 'compaction', 'status': 'completed',
                                  'reason': 'manual', 'model': dict(a.LOCAL_MODEL),
                                  'time': {'created': 102}, 'summary': 'Remember SYNTHETIC_ONLY'}}
        self.after = recall()

    def request(self, method, path, body):
        self.calls.append((method, path, body))
        return copy.deepcopy(self.session if method == 'GET' else self.admission)

    def completion(self, session_id, message_id):
        self.calls.append(('observe', session_id, message_id))
        return copy.deepcopy(self.event)

    def recall(self, session_id):
        self.calls.append(('recall', session_id))
        return self.after


def recall(**fields):
    values = dict(session_id='ses_owned', text='SYNTHETIC_ONLY', model=dict(a.LOCAL_MODEL),
                  tools=(), finished=True, raw_evidence='MOCK/recall')
    values.update(fields)
    return a.Recall(**values)


def adapter(owner='interactive'):
    return a.CompactionAdapter(a.Ownership('interactive', 'ses_owned', 'project_owned', 100), owner, 'msg_new')


class CompactionAdapterTests(unittest.TestCase):
    def run_mock(self, api):
        return adapter().run_mocked(api, recall(), 'SYNTHETIC_ONLY')

    def test_schema_supported_request_and_correlated_completion(self):
        api = MockAPI()
        result = self.run_mock(api)
        self.assertEqual(result['scope'], 'MOCKED_ONLY')
        self.assertFalse(result['runtime_verified'])
        self.assertEqual(api.calls, [
            ('GET', '/api/session/ses_owned', None),
            ('POST', '/api/session/ses_owned/compact', {'id': 'msg_new', 'delivery': 'queue'}),
            ('observe', 'ses_owned', 'msg_new'), ('GET', '/api/session/ses_owned', None),
            ('recall', 'ses_owned')])
        schema = json.loads((ROOT / 'archive/overnight/architecture-confidence/evidence/opencode-openapi.json').read_text())
        op = schema['paths']['/api/session/{sessionID}/compact']['post']
        self.assertEqual(op['operationId'], 'session.compact')
        body = op['requestBody']['content']['application/json']['schema']
        self.assertFalse(body['additionalProperties'])
        self.assertEqual(set(body['properties']), {'id', 'delivery'})

    def test_live_is_disabled_even_with_flags(self):
        with self.assertRaisesRegex(a.Rejected, 'Live compaction disabled'):
            adapter().run_live(enabled=True, transport=MockAPI())

    def test_foreign_owner_and_path_injection_rejected(self):
        with self.assertRaises(a.Rejected):
            adapter('another')
        with self.assertRaises(a.Rejected):
            a.CompactionAdapter(a.Ownership('a', '../shared', 'p', 100), 'a', 'msg')

    def test_identity_and_alias_checked_before_any_mutation(self):
        for field, value in [('id', 'foreign'), ('projectID', 'foreign'), ('time', {'created': 999}),
                             ('parentID', 'parent'), ('fork', {'sessionID': 'parent'}),
                             ('model', {'providerID': 'cloud', 'id': 'vibe-fast'})]:
            with self.subTest(field=field):
                api = MockAPI()
                api.session['data'][field] = value
                with self.assertRaises(a.Rejected):
                    self.run_mock(api)
                self.assertFalse(any(c[0] == 'POST' for c in api.calls))

    def test_wrong_admission_never_reaches_observation(self):
        for field, value in [('sessionID', 'foreign'), ('id', 'old'), ('type', 'user'), ('delivery', 'steer')]:
            api = MockAPI()
            api.admission['data'][field] = value
            with self.assertRaises(a.Rejected):
                self.run_mock(api)
            self.assertEqual(len(api.calls), 2)

    def test_admission_is_not_completion(self):
        for field, value in [('status', 'running'), ('status', 'failed'), ('id', 'old'),
                             ('type', 'assistant'), ('reason', 'auto'), ('summary', 'lost'),
                             ('model', None), ('model', {'providerID': 'cloud', 'id': 'vibe-fast'})]:
            with self.subTest(field=field, value=value):
                api = MockAPI()
                api.event['message'][field] = value
                with self.assertRaises(a.Rejected):
                    self.run_mock(api)
                self.assertFalse(any(c[0] == 'recall' for c in api.calls))

    def test_foreign_or_unbacked_completion_rejected(self):
        for field, value in [('session_id', 'foreign'), ('raw_evidence', '')]:
            api = MockAPI()
            api.event[field] = value
            with self.assertRaises(a.Rejected):
                self.run_mock(api)

    def test_pre_and_post_recall_require_same_history_without_tools(self):
        for fields in [dict(session_id='foreign'), dict(text='lost'), dict(tools=('read',)),
                       dict(finished=False), dict(raw_evidence=''), dict(model={})]:
            for before in (True, False):
                with self.subTest(fields=fields, before=before):
                    api = MockAPI()
                    if not before:
                        api.after = recall(**fields)
                    with self.assertRaises(a.Rejected):
                        adapter().run_mocked(api, recall(**fields) if before else recall(), 'SYNTHETIC_ONLY')
                    if before:
                        self.assertEqual(api.calls, [])

    def test_post_compaction_model_drift_prevents_recall(self):
        api = MockAPI()
        original = api.completion
        def drift(*args):
            event = original(*args)
            api.session['data']['model'] = {'providerID': 'cloud', 'id': 'other'}
            return event
        api.completion = drift
        with self.assertRaises(a.Rejected):
            self.run_mock(api)
        self.assertFalse(any(c[0] == 'recall' for c in api.calls))

    def test_ambiguous_timeout_is_not_replayed_or_cleaned_up(self):
        api = MockAPI()
        def timeout(*args):
            raise TimeoutError('fixture timeout')
        api.completion = timeout
        instance = adapter()
        with self.assertRaises(TimeoutError):
            instance.run_mocked(api, recall(), 'SYNTHETIC_ONLY')
        with self.assertRaises(a.Rejected):
            instance.run_mocked(api, recall(), 'SYNTHETIC_ONLY')
        self.assertEqual(len(api.calls), 2)

    def test_nonoffline_transport_never_called(self):
        api = MockAPI()
        api.offline_only = False
        with self.assertRaises(a.Rejected):
            self.run_mock(api)
        self.assertEqual(api.calls, [])


if __name__ == '__main__':
    unittest.main()
