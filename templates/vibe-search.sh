#!/usr/bin/env bash
# Sovereign AI Mesh - CLI Web Research Tool (Tavily AI Search)
# Usage: vibe-search <query>

set -e

QUERY="$*"

if [ -z "$QUERY" ]; then
    echo "Usage: vibe-search <query>"
    echo "Example: vibe-search 'Fastest LLM inference engine RTX 5080 vs M2 Pro'"
    exit 1
fi

# Load TAVILY_API_KEY securely from secrets.env or Keychain
if [ -z "$TAVILY_API_KEY" ]; then
    if [ -f "$HOME/.config/vibesetup/secrets.env" ]; then
        source "$HOME/.config/vibesetup/secrets.env"
    fi
fi

if [ -z "$TAVILY_API_KEY" ]; then
    TAVILY_API_KEY="$(security find-generic-password -s "TAVILY_API_KEY" -w 2>/dev/null || true)"
fi

if [ -z "$TAVILY_API_KEY" ]; then
    echo "Error: TAVILY_API_KEY not found in ~/.config/vibesetup/secrets.env or macOS Keychain." >&2
    exit 1
fi

echo -e "\033[36mSearching: '$QUERY'...\033[0m"

python3 -c "
import urllib.request, json, sys

query = sys.argv[1]
api_key = sys.argv[2]

payload = json.dumps({
    'api_key': api_key,
    'query': query,
    'search_depth': 'advanced',
    'include_answer': True,
    'max_results': 3
}).encode('utf-8')

req = urllib.request.Request(
    'https://api.tavily.com/search',
    data=payload,
    headers={'Content-Type': 'application/json'},
    method='POST'
)

try:
    with urllib.request.urlopen(req, timeout=30) as resp:
        data = json.loads(resp.read().decode('utf-8'))
        answer = data.get('answer', '')
        if answer:
            print('\n\033[36m=== Tavily Research Summary ===\033[0m')
            print(f'\033[32m{answer}\033[0m')
        
        results = data.get('results', [])
        if results:
            print('\n\033[36m=== Sources & Snippets ===\033[0m')
            for r in results:
                title = r.get('title', 'Untitled')
                url = r.get('url', '')
                content = r.get('content', '').strip()
                if len(content) > 250:
                    content = content[:247] + '...'
                print(f'\033[33m- {title}\033[0m')
                print(f'\033[90m  URL: {url}\033[0m')
                if content:
                    print(f'  {content}\n')
except Exception as e:
    print(f'Error: {e}', file=sys.stderr)
    sys.exit(1)
" "$QUERY" "$TAVILY_API_KEY"
