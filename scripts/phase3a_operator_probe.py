"""Bounded operator-only Phase 3A metadata/perimeter checks; no inference."""
import argparse
import errno
import json
import socket
import sys
import urllib.error
import urllib.request


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--mode', choices=('pre', 'post'), required=True)
    p.add_argument('--image-url', action='append', required=True)
    p.add_argument('--blocked-host')
    p.add_argument('--port', type=int, default=8801)
    p.add_argument('--model-url', default='http://127.0.0.1:1234/api/v0/models')
    p.add_argument('--control-url', required=True)
    p.add_argument('--metadata-only', action='store_true',
                   help='Precheck unrelated model/health controls while image service is deliberately gated')
    args = p.parse_args()
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())
    checks = []

    def require(condition, message):
        if not condition:
            raise RuntimeError(message)

    def get(url):
        with opener.open(url, timeout=5) as response:
            require(response.status == 200, 'Unexpected HTTP status: ' + url)
            return json.loads(response.read(1048576))

    # Metadata only. Never load, unload or infer with a coding model.
    inventory = get(args.model_url)
    require(isinstance(inventory.get('data'), list), 'Unsupported LM Studio metadata schema')
    require(all(isinstance(row, dict) and 'state' in row for row in inventory['data']),
            'LM Studio metadata lacks residency state')
    models = sorted([
        {key: row.get(key) for key in ('id', 'loaded_context_length', 'max_context_length')}
        for row in inventory['data'] if row['state'] == 'loaded'
    ], key=lambda row: str(row['id']))
    with opener.open(args.control_url, timeout=5) as response:
        require(response.status == 200, 'Unrelated health control failed')
        response.read(1)
    checks.append('LM Studio metadata and unrelated health control')
    for base in ([] if args.metadata_only else args.image_url):
        health = get(base + '/health')
        require(health.get('node') == 'miniwin' and health.get('status') in ('available', 'ready'),
                'Unexpected image health response')
        checks.append(base + '/health HTTP 200')
        if args.mode == 'post':
            require(health.get('image_generation') == 'disabled_pending_security_and_ownership_acceptance',
                    'New image admission state absent; no POST probe sent')
            require(get(base + '/v1/models').get('data') == [], 'Image models must remain unadvertised')
            # Sent only after the new disabled health state is confirmed. No prompt/model.
            request = urllib.request.Request(base + '/v1/images/generations', data=b'{}',
                                             headers={'Content-Type': 'application/json'}, method='POST')
            try:
                with opener.open(request, timeout=5):
                    raise RuntimeError('Closed image admission unexpectedly accepted POST')
            except urllib.error.HTTPError as error:
                text = error.read(8192).decode('utf-8', errors='replace')
                require(error.code == 503 and 'live image admission is closed' in text,
                        'POST did not return the expected admission denial')
            checks.append(base + ': disabled health, empty models, admission POST HTTP 503')
    if args.blocked_host:
        require(args.mode == 'post', 'LAN rejection is a postdeployment check')
        try:
            with socket.create_connection((args.blocked_host, args.port), timeout=4):
                pass
        except OSError as error:
            rejected = isinstance(error, (ConnectionRefusedError, TimeoutError, socket.timeout)) or error.errno in (
                errno.ECONNREFUSED, errno.ETIMEDOUT, 10060, 10061)
            require(rejected, 'LAN result indeterminate: ' + str(error))
            checks.append('LAN TCP refused/timed out from this host while allowed image/control paths healthy')
        else:
            raise RuntimeError('LAN TCP still accepts image connections')
    print(json.dumps({'passed': True, 'mode': args.mode, 'loaded_models': models, 'checks': checks}))


if __name__ == '__main__':
    try:
        main()
    except Exception as error:
        print(json.dumps({'passed': False, 'error': str(error)}))
        sys.exit(1)
