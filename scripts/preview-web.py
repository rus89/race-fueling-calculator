#!/usr/bin/env python3
"""Build and serve a fresh Bonk web release on loopback."""

import argparse
from contextlib import closing
from functools import partial
from http.client import HTTPConnection, HTTPException
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import signal
import subprocess
import sys
from tempfile import TemporaryDirectory
from threading import Thread


def serve(output, smoke=False):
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
        url = f"http://{host}:{port}/"
        if not smoke:
            print(url, flush=True)
            server.serve_forever()
            return 0

        smoke_script = Path(__file__).with_name("smoke-web.mjs").resolve()
        server_thread = Thread(target=server.serve_forever)
        server_thread.start()
        try:
            return subprocess.run(["node", smoke_script, url]).returncode
        finally:
            server.shutdown()
            server_thread.join()


def stop_on_terminate(signum, _frame):
    raise SystemExit(128 + signum)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--smoke", type=Path, metavar="BUILD_DIR",
                        help="Serve an existing build and run the Chrome smoke check.")
    args = parser.parse_args()
    signal.signal(signal.SIGTERM, stop_on_terminate)
    app = Path(__file__).resolve().parents[1] / "packages" / "app"
    try:
        if args.smoke is not None:
            return serve(args.smoke, smoke=True)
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
            return serve(output)
    except KeyboardInterrupt:
        return 130
    except subprocess.CalledProcessError as error:
        print(f"Flutter web release build failed ({error.returncode}).", file=sys.stderr)
        return 1
    except (OSError, HTTPException) as error:
        print(f"Web preview failed: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
