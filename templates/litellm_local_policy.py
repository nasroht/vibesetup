"""Explicit local-only gateway profile and output caps; no network operations.

The mission profile retains authentication/database configuration, not cloud routes.
Original configuration must be backed up privately before activation.
"""
import copy
import hashlib
import json
import os
from pathlib import Path
import re
import time
import uuid
from fastapi import HTTPException
from litellm.integrations.custom_logger import CustomLogger

LOCAL_ALIASES = {'vibe-fast', 'vibe-deep', 'vibe-research', 'vibe-embed'}
OUTPUT_CAP = 4096
AUDIT_PATH = Path.home() / '.local/state/vibesetup-architecture-confidence/gateway-traces.jsonl'


def audit(event):
    """Metadata only: never write prompt/tool contents, credentials or headers."""
    AUDIT_PATH.parent.mkdir(parents=True, exist_ok=True)
    descriptor = os.open(AUDIT_PATH, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
    try:
        os.write(descriptor, (json.dumps(dict(at=time.time(), **event)) + '\n').encode())
    finally:
        os.close(descriptor)


def request_metadata(kwargs):
    return ((kwargs.get('litellm_params') or {}).get('metadata') or kwargs.get('metadata') or {})


def field(value, name, default=None):
    return value.get(name, default) if isinstance(value, dict) else getattr(value, name, default)


def build_local_profile(original):
    config = copy.deepcopy(original)
    routes = [route for route in config.get('model_list', [])
              if route.get('model_name') in LOCAL_ALIASES
              and route.get('litellm_params', {}).get('model', '').startswith('openai/')
              and route.get('litellm_params', {}).get('api_base', '').startswith(('http://miniwin:1234/', 'http://127.0.0.1:1234/', 'http://127.0.0.1:1235/'))]
    for alias in LOCAL_ALIASES:
        if sum(route.get('model_name') == alias for route in routes) != 1:
            raise ValueError('Local profile requires exactly one deployment per local alias')
    config['model_list'] = routes
    for group in ('router_settings', 'litellm_settings'):
        settings = config.setdefault(group, {})
        for key in ('fallbacks', 'context_window_fallbacks', 'content_policy_fallbacks'):
            settings[key] = []
        settings['num_retries'] = 0
    config['litellm_settings']['callbacks'] = ['litellm_local_policy.policy']
    for route in routes:
        route.setdefault('model_info', {})['base_model'] = route['litellm_params']['model']
        if route['model_name'] != 'vibe-embed':
            route['litellm_params']['max_tokens'] = OUTPUT_CAP
    return config


class LocalOnlyPolicy(CustomLogger):
    async def async_post_call_response_headers_hook(self, data, user_api_key_dict, response,
                                                    request_headers=None, litellm_call_info=None):
        # Routing metadata is supplied by LiteLLM, never inferred from an alias
        # or a caller-provided system_fingerprint/metadata field.
        info = litellm_call_info or {}
        model = (info.get('model_info') or {}).get('base_model')
        deployment = info.get('model_id')
        metadata = data.get('metadata') or {}
        audit({'event': 'route', 'request_id': metadata.get('archconf_request_id'),
               'model': model, 'deployment_id': deployment})
        if not model or not deployment:
            return {'x-vibesetup-provenance': 'unavailable'}
        return {'x-vibesetup-provenance': 'selected-deployment',
                'x-vibesetup-routed-model': str(model),
                'x-vibesetup-deployment-id': str(deployment)}

    async def async_pre_call_hook(self, user_api_key_dict, cache, data, call_type):
        alias = data.get('model')
        if alias not in LOCAL_ALIASES:
            raise HTTPException(status_code=403, detail='Local-only gateway profile: explicit cloud escalation is disabled')
        if alias == 'vibe-embed':
            return data
        client_limits = {key: data[key] for key in ('max_tokens', 'max_completion_tokens', 'max_output_tokens') if key in data}
        limits = [OUTPUT_CAP]
        for key in ('max_tokens', 'max_completion_tokens', 'max_output_tokens'):
            value = data.get(key)
            if value is not None:
                if isinstance(value, bool) or not isinstance(value, int) or value <= 0:
                    raise HTTPException(status_code=400, detail='Output limit must be a positive integer')
                limits.append(value)
        data['max_tokens'] = min(limits)
        data.pop('max_completion_tokens', None)
        data.pop('max_output_tokens', None)
        if data.get('metadata') is None:
            data['metadata'] = {}
        metadata = data['metadata']
        if not isinstance(metadata, dict):
            raise HTTPException(status_code=400, detail='Metadata must be an object')
        metadata['archconf_request_id'] = uuid.uuid4().hex
        messages = data.get('messages') or []
        encoded = json.dumps(messages).encode()
        audit({'event': 'request', 'request_id': metadata['archconf_request_id'],
               'alias': alias, 'client_output_limits': client_limits, 'output_cap': data['max_tokens'], 'stream': data.get('stream', False),
               'message_roles': [m.get('role') for m in messages],
               'tool_result_ids': [m.get('tool_call_id') for m in messages if m.get('role') == 'tool'],
               'assistant_tool_ids': [t.get('id') for m in messages for t in m.get('tool_calls', [])],
               'tool_names': [t.get('function', {}).get('name') for t in data.get('tools', [])],
               'message_bytes': len(encoded), 'message_sha256': hashlib.sha256(encoded).hexdigest(),
               'case_markers': sorted(set(re.findall(r'ARCHCONF_CASE_[a-zA-Z0-9_-]+', encoded.decode())))})
        return data

    async def async_log_success_event(self, kwargs, response_obj, start_time, end_time):
        metadata = request_metadata(kwargs)
        usage = field(response_obj, 'usage')
        choices = field(response_obj, 'choices') or []
        audit({'event': 'success', 'request_id': metadata.get('archconf_request_id'),
               'reported_model': field(response_obj, 'model'),
               'prompt_tokens': field(usage, 'prompt_tokens'),
               'completion_tokens': field(usage, 'completion_tokens'),
               'reasoning_tokens': field(field(usage, 'completion_tokens_details'), 'reasoning_tokens'),
               'finish_reasons': [field(c, 'finish_reason') for c in choices]})

    async def async_log_failure_event(self, kwargs, response_obj, start_time, end_time):
        audit({'event': 'failure', 'request_id': request_metadata(kwargs).get('archconf_request_id'),
               'exception_type': type(kwargs.get('exception')).__name__})


policy = LocalOnlyPolicy()
