"""Open the compiled offline demo on this Windows computer."""
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from functools import partial
from pathlib import Path
import webbrowser
import sys
root = Path(__file__).resolve().parents[1] / 'build' / 'web'
if not (root / 'main.dart.js').is_file():
    sys.exit('Build the preview with tool/flutter.ps1 build web --release --no-web-resources-cdn --no-tree-shake-icons')
handler = partial(SimpleHTTPRequestHandler, directory=str(root))
try:
    preview_server = ThreadingHTTPServer(('127.0.0.1', 8741), handler)
except OSError:
    preview_server = ThreadingHTTPServer(('127.0.0.1', 0), handler)
with preview_server as server:
    url = 'http://127.0.0.1:%d/' % server.server_port
    print('KrisKontroller demo:', url, '\nClose this window when finished.', flush=True)
    if '--no-browser' not in sys.argv[1:]:
        webbrowser.open(url)
    server.serve_forever()
