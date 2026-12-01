#!/usr/bin/env python3
"""Verify that a live loopback review preview serves the candidate commit."""

import argparse
from contextlib import closing
from http.client import HTTPConnection, HTTPException
import re
import subprocess
import sys


TIMEOUT_SECONDS = 5


def candidate_commit(candidate_ref):
    result = subprocess.run(
        ["git", "rev-parse", "--verify", "--end-of-options", f"{candidate_ref}^{{commit}}"],
        capture_output=True,
        text=True,
        timeout=TIMEOUT_SECONDS,
    )
    commit = result.stdout.strip()
    if result.returncode or not re.fullmatch(r"(?:[0-9a-f]{40}|[0-9a-f]{64})", commit):
        raise ValueError("Candidate ref does not resolve to a commit.")
    return commit


def require_main():
    result = subprocess.run(
        ["git", "symbolic-ref", "--quiet", "--short", "HEAD"],
        capture_output=True,
        text=True,
        timeout=TIMEOUT_SECONDS,
    )
    if result.returncode or result.stdout.strip() != "main":
        raise ValueError("--merge requires the caller's checkout to be on main.")


def merge_verified(commit):
    require_main()
    # A merge of an older ancestor otherwise succeeds with "Already up to date".
    if subprocess.run(["git", "merge-base", "--is-ancestor", "HEAD", commit]).returncode:
        raise ValueError("Main has advanced. Update the task branch and rebuild its preview.")
    result = subprocess.run(
        ["git", "merge", "--ff-only", commit],
        capture_output=True,
        text=True,
    )
    if result.returncode:
        detail = result.stderr.strip() or result.stdout.strip()
        raise ValueError(f"Fast-forward merge failed: {detail}")


def preview_port(url):
    # Match the entire input: credentials, paths, queries, fragments, redirects,
    # alternate loopback names, and non-HTTP schemes are not review URLs.
    match = re.fullmatch(r"http://127\.0\.0\.1:([0-9]{1,5})/?", url)
    if not match or not 1 <= int(match[1]) <= 65535:
        raise ValueError("Preview URL must be http://127.0.0.1:<port>/.")
    return int(match[1])


def read_preview(port, path, read_marker=False):
    # HTTPConnection connects directly and never consults proxy environment
    # variables or follows redirects.
    with closing(HTTPConnection("127.0.0.1", port, timeout=TIMEOUT_SECONDS)) as connection:
        connection.request("GET" if read_marker else "HEAD", path)
        with connection.getresponse() as response:
            if response.status != 200:
                raise ValueError(f"Preview {path} returned HTTP {response.status}; expected 200.")
            return response.read(66) if read_marker else None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--merge", action="store_true",
                        help="After verification, fast-forward the caller's main checkout.")
    parser.add_argument("preview_url")
    parser.add_argument("candidate_ref")
    args = parser.parse_args()
    try:
        port = preview_port(args.preview_url)
        if args.merge:
            require_main()
        expected = candidate_commit(args.candidate_ref)
        read_preview(port, "/index.html")
        marker = read_preview(port, "/.bonk-review-commit", read_marker=True)
        if not re.fullmatch(rb"(?:[0-9a-f]{40}|[0-9a-f]{64})\n?", marker):
            raise ValueError("Preview revision marker is malformed.")
        actual = marker.decode("ascii").removesuffix("\n")
        if actual != expected:
            raise ValueError(f"Stale preview: serves {actual}, candidate is {expected}.")
        if args.merge:
            merge_verified(expected)
        print(expected)
        return 0
    except (ValueError, OSError, HTTPException, subprocess.TimeoutExpired) as error:
        print(f"Review check failed: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
