"""Offline contract tests. HTTP and credential lookup are never invoked."""
import importlib.util
import copy
import json
from pathlib import Path
import unittest
from unittest.mock import patch
import urllib.error

ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('bridge_fixture',ROOT/'templates/services/litellm-mcp.py')
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)


class Reply:
    def __enter__(self):return self
    def __exit__(self,*args):pass
    def read(self):return json.dumps({'model':'mock-local-model','choices':[{'message':{'content':'answer'}}]}).encode()


class BridgeContract(unittest.TestCase):
    def call(self,arguments):
        return m.handle_request({'id':1,'method':'tools/call','params':{'name':'litellm_ask','arguments':arguments}})['result']
    def test_history_and_tools_are_explicitly_rejected_not_silently_lost(self):
        for field,value in [('messages',[{'role':'tool','content':'feedback'}]),('tools',[{'type':'function'}]),('tool_choice','auto')]:
            with patch.object(m.urllib.request,'urlopen',return_value=Reply()) as request:
                result=self.call({'prompt':'fixture',field:value})
                self.assertTrue(result.get('isError'));self.assertIn('Stateless',result['content'][0]['text']);request.assert_not_called()
    def test_unsupported_model_never_reaches_network(self):
        with patch.object(m.urllib.request,'urlopen',return_value=Reply()) as request:
            result=self.call({'prompt':'fixture','model':'unapproved-model'})
            self.assertTrue(result.get('isError'));request.assert_not_called()
    def test_local_text_payload_and_output_bound_preserved(self):
        with patch.object(m.urllib.request,'urlopen',return_value=Reply()) as request:
            result=self.call({'prompt':'fixture','model':'vibe-fast','system':'fixture system'})
            self.assertFalse(result.get('isError',False))
            payload=json.loads(request.call_args.args[0].data)
            self.assertEqual(payload['messages'],[{'role':'system','content':'fixture system'},{'role':'user','content':'fixture'}])
            self.assertEqual(payload['max_tokens'],4096)
    def test_schema_advertises_supported_models(self):
        tool=next(t for t in m.TOOLS if t['name']=='litellm_ask')
        self.assertIn('stateless',tool['description'].lower())
        self.assertIn('cloud-gemini-flash',tool['inputSchema']['properties']['model']['enum'])
        self.assertIn('cloud-gemini-argon',tool['inputSchema']['properties']['model']['enum'])
        self.assertFalse(tool['inputSchema']['additionalProperties'])


class HistoryReply:
    def __init__(self, data):
        self.data = data

    def __enter__(self):
        return self

    def __exit__(self, *args):
        pass

    def read(self):
        return json.dumps(self.data).encode('utf-8')


class HistoryContract(unittest.TestCase):
    def setUp(self):
        # Every test fails closed if it accidentally reaches an unmocked effect.
        self.network = patch.object(m.urllib.request, 'urlopen',
                                    side_effect=AssertionError('Unmocked HTTP'))
        self.request = self.network.start()
        self.addCleanup(self.network.stop)
        credentials = patch.object(m, 'get_tavily_api_key',
                                   side_effect=AssertionError('Credential lookup'))
        credentials.start()
        self.addCleanup(credentials.stop)
        processes = patch.object(m.subprocess, 'run',
                                 side_effect=AssertionError('Subprocess execution'))
        processes.start()
        self.addCleanup(processes.stop)
        self.tools = [{
            'type': 'function',
            'function': {
                'name': 'read_fixture', 'description': 'Read a mocked file',
                'parameters': {'type': 'object', 'properties': {'path': {'type': 'string'}},
                               'required': ['path'], 'additionalProperties': False},
                'strict': True
            }
        }]
        self.tool_call = {
            'id': 'call_fixture', 'type': 'function',
            'function': {'name': 'read_fixture', 'arguments': '{"path":"fixture.txt"}'}
        }
        self.history = [
            {'role': 'system', 'content': 'Use provided tools.'},
            {'role': 'user', 'content': 'Read fixture.txt: café'},
            {'role': 'assistant', 'content': None, 'tool_calls': [self.tool_call]},
            {'role': 'tool', 'tool_call_id': 'call_fixture', 'content': 'mock file contents'},
            {'role': 'user', 'content': 'Summarize the result.'}
        ]
        self.response = {
            'model': 'mock-local-backend',
            'choices': [{'message': {'role': 'assistant', 'content': 'summary'},
                         'finish_reason': 'stop'}],
            'usage': {'prompt_tokens': 70, 'completion_tokens': 3, 'total_tokens': 73}
        }

    def call(self, arguments):
        return m.handle_request({
            'jsonrpc': '2.0', 'id': 42, 'method': 'tools/call',
            'params': {'name': 'litellm_chat', 'arguments': arguments}
        })

    def reply_with(self, data):
        self.request.side_effect = None
        self.request.return_value = HistoryReply(data)

    def test_separate_schema_advertised_without_changing_stateless_schema(self):
        listing = m.handle_request({'id': 1, 'method': 'tools/list'})['result']['tools']
        names = [tool['name'] for tool in listing]
        self.assertEqual(len(names), len(set(names)))
        chat = next(tool for tool in listing if tool['name'] == 'litellm_chat')
        schema = chat['inputSchema']
        self.assertEqual(schema['required'], ['messages'])
        self.assertFalse(schema['additionalProperties'])
        self.assertEqual(set(schema['properties']), {'messages', 'model', 'tools', 'tool_choice'})
        self.assertEqual(schema['properties']['messages']['items']['properties']['role']['enum'],
                         ['system', 'user', 'assistant', 'tool'])
        ask = next(tool for tool in listing if tool['name'] == 'litellm_ask')
        self.assertEqual(set(ask['inputSchema']['properties']), {'prompt', 'model', 'system'})
        self.request.assert_not_called()

    def test_history_definitions_and_named_choice_forwarded_exactly(self):
        self.reply_with(self.response)
        arguments = {'messages': self.history, 'tools': self.tools, 'model': 'vibe-fast',
                     'tool_choice': {'type': 'function', 'function': {'name': 'read_fixture'}}}
        original = copy.deepcopy(arguments)
        reply = self.call(arguments)
        self.assertEqual(reply['id'], 42)
        self.assertNotIn('isError', reply['result'])
        self.request.assert_called_once()
        request = self.request.call_args.args[0]
        self.assertEqual(request.full_url, m.GATEWAY_URL + '/chat/completions')
        self.assertEqual(request.get_method(), 'POST')
        self.assertEqual(self.request.call_args.kwargs, {'timeout': 600})
        self.assertEqual(json.loads(request.data), dict(original, temperature=0.2, max_tokens=4096))
        self.assertEqual(arguments, original)
        result = json.loads(reply['result']['content'][0]['text'])
        self.assertEqual(result, {
            'requested_model': 'vibe-fast', 'response_model': 'mock-local-backend',
            'backend': 'unverified', 'message': self.response['choices'][0]['message'],
            'finish_reason': 'stop', 'usage': self.response['usage']
        })

    def test_tool_call_response_is_returned_without_execution(self):
        message = {'role': 'assistant', 'content': None, 'tool_calls': [self.tool_call],
                   'refusal': None}
        self.response['choices'][0] = {'message': message, 'finish_reason': 'tool_calls'}
        self.reply_with(self.response)
        reply = self.call({'messages': self.history[:2], 'tools': self.tools, 'tool_choice': 'auto'})
        self.assertNotIn('isError', reply['result'])
        result = json.loads(reply['result']['content'][0]['text'])
        self.assertEqual(result['message'], message)
        self.assertEqual(result['finish_reason'], 'tool_calls')
        self.request.assert_called_once()

    def test_defaults_optional_fields_and_no_cross_call_session(self):
        self.reply_with(self.response)
        self.call({'messages': self.history, 'tools': self.tools})
        for model in ('vibe-fast', 'vibe-deep', 'vibe-research', 'cloud-gemini-flash', 'cloud-gemini-argon'):
            with self.subTest(model=model):
                self.call({'messages': [{'role': 'user', 'content': 'fresh'}], 'model': model})
                self.assertEqual(json.loads(self.request.call_args.args[0].data), {
                    'messages': [{'role': 'user', 'content': 'fresh'}], 'model': model,
                    'temperature': 0.2, 'max_tokens': 4096
                })
        self.call({'messages': self.history[:2]})
        self.assertEqual(json.loads(self.request.call_args.args[0].data)['model'], 'vibe-deep')

    def test_invalid_inputs_fail_before_http(self):
        valid = {'messages': [{'role': 'user', 'content': 'fixture'}]}
        invalid = [None, [], {}, {'messages': []}, {'messages': 'history'},
                   dict(valid, model='unapproved-model'), dict(valid, model=None),
                   dict(valid, prompt='ambiguous'), dict(valid, stream=True),
                   dict(valid, max_tokens=999999), dict(valid, tools=[{'type': 'function'}]),
                   dict(valid, tool_choice='required'), dict(valid, tool_choice='auto'),
                   dict(valid, tool_choice={'type': 'function', 'function': {'name': 'missing'}}),
                   dict(valid, tools=self.tools * 2),
                   dict(valid, tools=[{'type': 'function', 'function': {
                       'name': 'bad', 'parameters': [], 'strict': 'yes'}}])]
        for message in [
            {'role': 'developer', 'content': 'unsupported'},
            {'role': 'user', 'content': [{'type': 'text', 'text': 'unsupported'}]},
            {'role': 'user', 'content': None}, {'role': 'assistant', 'content': None},
            {'role': 'tool', 'content': 'missing id'},
            {'role': 'user', 'content': 'fixture', 'tool_call_id': 'wrong role'},
            {'role': 'user', 'content': 'fixture', 'tool_calls': [self.tool_call]},
            {'role': 'assistant', 'tool_calls': [{'id': 'missing-function'}]},
            {'role': 'user', 'content': 'fixture', 'unknown': True}
        ]:
            invalid.append({'messages': [message]})
        for arguments in invalid:
            with self.subTest(arguments=arguments):
                reply = self.call(arguments)
                self.assertTrue(reply['result'].get('isError'))
                self.assertIn('no request sent', reply['result']['content'][0]['text'])
        self.request.assert_not_called()

    def test_transport_errors_return_mcp_error_without_retry_or_fallback(self):
        for error in (urllib.error.URLError('offline fixture'), TimeoutError('fixture timeout'),
                      urllib.error.HTTPError('http://fixture.invalid', 503, 'mock unavailable', {}, None)):
            with self.subTest(error=type(error).__name__):
                self.request.reset_mock()
                self.request.side_effect = error
                reply = self.call({'messages': self.history[:2]})
                self.assertTrue(reply['result'].get('isError'))
                self.assertEqual(reply['id'], 42)
                self.request.assert_called_once()

    def test_malformed_gateway_responses_return_mcp_error(self):
        for data in ({}, {'choices': []}, {'choices': [{'message': None}]},
                     {'choices': [{'message': {'role': 'assistant', 'content': None}}]},
                     {'choices': [{'message': {'role': 'user', 'content': 'wrong role'}}]},
                     {'choices': [{'message': {'role': 'assistant', 'tool_calls': []}}]}):
            with self.subTest(data=data):
                self.reply_with(data)
                self.assertTrue(self.call({'messages': self.history[:2]})['result'].get('isError'))
        self.request.return_value.read = lambda: b'invalid json'
        self.assertTrue(self.call({'messages': self.history[:2]})['result'].get('isError'))


if __name__=='__main__':unittest.main()
