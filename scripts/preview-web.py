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


def serve(output, smoke_script=None, review_commit=None):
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
        if smoke_script is not None:
            server_thread = Thread(target=server.serve_forever)
            server_thread.start()
            try:
                status = subprocess.run(
                    ["node", smoke_script, url],
                    stdout=sys.stderr if review_commit else None,
                ).returncode
            finally:
                server.shutdown()
                server_thread.join()
            if status or review_commit is None:
                return status
            (output / ".bonk-review-commit").write_text(review_commit + "\n", encoding="ascii")

        print(url, flush=True)
        server.serve_forever()
        return 0


def review_snapshot(repository, destination):
    if subprocess.check_output(["git", "status", "--porcelain", "--untracked-files=normal"],
                               cwd=repository):
        raise ValueError("Commit your changes before starting a review preview.")
    revision = subprocess.check_output(
        ["git", "rev-parse", "--verify", "HEAD"], cwd=repository, text=True,
    ).strip()
    # Build the pinned tree even if the agent edits or switches branches during review.
    subprocess.run(["git", "clone", "--quiet", "--local", "--no-checkout", repository,
                    destination], check=True)
    subprocess.run(["git", "checkout", "--quiet", "--detach", revision],
                   cwd=destination, check=True)
    return revision


def stop_on_terminate(signum, _frame):
    raise SystemExit(128 + signum)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--smoke", type=Path, metavar="BUILD_DIR",
                       help="Serve an existing build and run the Chrome smoke check.")
    modes.add_argument("--review", action="store_true",
                       help="Build the committed revision and keep its Chrome-checked preview running.")
    args = parser.parse_args()
    signal.signal(signal.SIGTERM, stop_on_terminate)
    repository = Path(__file__).resolve().parents[1]
    try:
        if args.smoke is not None:
            return serve(args.smoke, repository / "scripts/smoke-web.mjs")
        with TemporaryDirectory(prefix="bonk-web-") as temporary:
            output = Path(temporary) / "web"
            revision = None
            smoke_script = None
            if args.review:
                snapshot = Path(temporary) / "source"
                revision = review_snapshot(repository, snapshot)
                repository = snapshot
                smoke_script = snapshot / "scripts/smoke-web.mjs"
            subprocess.run(
                [
                    "flutter", "build", "web", "--release", "--no-web-resources-cdn",
                    "--output", output,
                ],
                cwd=repository / "packages/app",
                stdout=sys.stderr,
                check=True,
            )
            return serve(output, smoke_script, revision)
    except KeyboardInterrupt:
        return 130
    except subprocess.CalledProcessError as error:
        print(f"Web preview failed during {error.cmd[0]} ({error.returncode}).", file=sys.stderr)
        return 1
    except (ValueError, OSError, HTTPException) as error:
        print(f"Web preview failed: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
