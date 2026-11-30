#!/usr/bin/env python3
"""Build and serve a fresh Bonk web release on loopback."""

from contextlib import closing
from functools import partial
from http.client import HTTPConnection, HTTPException
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import signal
import subprocess
import sys
from tempfile import TemporaryDirectory


def serve(output):
    handler = partial(SimpleHTTPRequestHandler, directory=output)
    with ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
        host, port = server.server_address
        # Queue one request and handle it before announcing this listener.
        server.timeout = 5
        with closing(HTTPConnection(host, port, timeout=5)) as probe:
            probe.request("HEAD", "/index.html")
            server.handle_request()
            with probe.getresponse() as response:
                if response.status != 200:
                    raise OSError(f"Readiness probe returned HTTP {response.status}")
        print(f"http://{host}:{port}/", flush=True)
        server.serve_forever()


def stop_on_terminate(signum, _frame):
    raise SystemExit(128 + signum)


def main():
    signal.signal(signal.SIGTERM, stop_on_terminate)
    app = Path(__file__).resolve().parents[1] / "packages" / "app"
    try:
        with TemporaryDirectory(prefix="bonk-web-") as output:
            subprocess.run(
                [
                    "flutter", "build", "web", "--release", "--no-web-resources-cdn",
                    "--output", output,
                ],
                cwd=app,
                stdout=sys.stderr,
                check=True,
            )
            serve(output)
    except KeyboardInterrupt:
        return 130
    except subprocess.CalledProcessError as error:
        print(f"Flutter web release build failed ({error.returncode}).", file=sys.stderr)
        return 1
    except (OSError, HTTPException) as error:
        print(f"Web preview failed: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
