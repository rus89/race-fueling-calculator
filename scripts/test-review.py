#!/usr/bin/env python3
# ABOUTME: Exercises commit-bound review previews with disposable Git repositories.
# ABOUTME: Checks live serving, smoke gating, provenance, and failure handling.
from contextlib import contextmanager
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import select
import shutil
import socket
import subprocess
import sys
import tempfile
from threading import Thread
import unittest
from urllib.request import urlopen


ROOT = Path(__file__).resolve().parent.parent
STUB = r'''
import json
import os
from pathlib import Path
import sys
from urllib.request import urlopen

command = Path(sys.argv[0]).name
args = sys.argv[1:]
with open(os.environ['REVIEW_CALLS'], 'a') as log:
    log.write(json.dumps([command, args, str(Path.cwd())]) + '\n')
if command == 'flutter':
    if args[:2] != ['build', 'web']:
        sys.exit(98)
    if os.environ.get('BUILD_EXIT'):
        sys.exit(int(os.environ['BUILD_EXIT']))
    output = Path(args[args.index('--output') + 1])
    output.mkdir(parents=True, exist_ok=True)
    if not os.environ.get('NO_INDEX'):
        (output / 'index.html').write_text('fresh review build')
    print('build output')
    sys.exit(0)
if command == 'node':
    assert Path(args[0]).name == 'smoke-web.mjs', args
    with urlopen(args[1], timeout=3) as response:
        assert response.read() == b'fresh review build'
    if os.environ.get('SMOKE_EXIT'):
        sys.exit(int(os.environ['SMOKE_EXIT']))
    Path(os.environ['REVIEW_SMOKED']).touch()
    print('smoke output')
    sys.exit(0)
sys.exit(99)
'''


class QuietHandler(SimpleHTTPRequestHandler):
    def log_message(self, *_args):
        pass


class ReviewTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='review-regression-')
        self.addCleanup(temporary.cleanup)
        self.directory = Path(temporary.name)
        self.repo = self.directory / 'repo'
        scripts = self.repo / 'scripts'
        scripts.mkdir(parents=True)
        (self.repo / 'packages' / 'app').mkdir(parents=True)
        for name in ('preview-web.py', 'check-review.py', 'smoke-web.mjs'):
            source = ROOT / 'scripts' / name
            if source.exists():
                shutil.copy2(source, scripts / name)
        self.input = self.repo / 'packages' / 'app' / 'input.txt'
        self.input.write_text('committed input')
        self.git('init', '--quiet', '--initial-branch=main')
        self.git('config', 'user.name', 'Review regression')
        self.git('config', 'user.email', 'review@example.invalid')
        self.git('add', '.')
        self.git('commit', '--quiet', '-m', 'fixture')
        self.commit = self.git('rev-parse', 'HEAD').strip()
        self.git('branch', 'candidate')
        bin_directory = self.directory / 'bin'
        bin_directory.mkdir()
        for name in ('flutter', 'node'):
            executable = bin_directory / name
            executable.write_text(f'#!{sys.executable}\n' + STUB)
            executable.chmod(0o755)
        self.calls_path = self.directory / 'calls.jsonl'
        self.smoked = self.directory / 'smoked'
        self.environment = {
            **os.environ,
            'PATH': str(bin_directory) + os.pathsep + '/usr/bin:/bin:/usr/sbin:/sbin',
            'REVIEW_CALLS': str(self.calls_path),
            'REVIEW_SMOKED': str(self.smoked),
            'PYTHONDONTWRITEBYTECODE': '1',
        }

    def git(self, *arguments):
        return subprocess.check_output(['git', *arguments], cwd=self.repo, text=True)

    def run_script(self, name, *arguments, **environment):
        return subprocess.run(
            [sys.executable, str(self.repo / 'scripts' / name), *arguments],
            cwd=self.repo, env={**self.environment, **environment},
            capture_output=True, text=True, timeout=10, check=False,
        )

    def calls(self):
        if not self.calls_path.exists():
            return []
        return [json.loads(line) for line in self.calls_path.read_text().splitlines()]

    @contextmanager
    def preview(self, *arguments):
        with tempfile.TemporaryFile(mode='w+') as errors:
            process = subprocess.Popen(
                [sys.executable, str(self.repo / 'scripts' / 'preview-web.py'), *arguments],
                cwd=self.repo, env=self.environment,
                stdout=subprocess.PIPE, stderr=errors, text=True,
            )
            try:
                ready, _, _ = select.select([process.stdout], [], [], 10)
                if not ready:
                    self.fail('Preview did not publish a URL within 10 seconds')
                url = process.stdout.readline().strip()
                errors.seek(0)
                self.assertRegex(url, r'^http://127\.0\.0\.1:\d+/$', errors.read())
                self.assertIsNone(process.poll(), 'Preview exited after publishing its URL')
                yield url
            finally:
                if process.poll() is None:
                    process.terminate()
                process.communicate(timeout=10)

    @contextmanager
    def server(self, marker=None):
        output = self.directory / 'served'
        output.mkdir(exist_ok=True)
        (output / 'index.html').write_text('ordinary preview')
        if marker is not None:
            (output / '.bonk-review-commit').write_text(marker)
        with ThreadingHTTPServer(
            ('127.0.0.1', 0), partial(QuietHandler, directory=output)
        ) as server:
            thread = Thread(target=server.serve_forever)
            thread.start()
            try:
                yield f'http://127.0.0.1:{server.server_port}/'
            finally:
                server.shutdown()
                thread.join()

    def assert_no_url(self, result):
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotRegex(result.stdout, r'http://127\.0\.0\.1:\d+/')

    def test_review_smokes_live_build_before_publishing_and_keeps_serving(self):
        with self.preview('--review') as url:
            self.assertTrue(self.smoked.exists(), 'URL was published before smoke passed')
            with urlopen(url, timeout=3) as response:
                self.assertEqual(response.read(), b'fresh review build')
            with urlopen(url + '.bonk-review-commit', timeout=3) as response:
                marker = response.read().decode()
            self.assertIn(marker, (self.commit, self.commit + '\n'))
            calls = self.calls()
            self.assertEqual([call[0] for call in calls], ['flutter', 'node'])
            self.assertEqual(Path(calls[0][2]).parts[-2:], ('packages', 'app'))
            result = self.run_script('check-review.py', url, 'candidate')
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn(self.commit, result.stdout)

    def test_smoke_failure_does_not_publish_review(self):
        result = self.run_script('preview-web.py', '--review', SMOKE_EXIT='7')
        self.assert_no_url(result)
        self.assertEqual([call[0] for call in self.calls()], ['flutter', 'node'])
        self.assertFalse(self.smoked.exists())

    def test_build_failure_and_missing_index_do_not_publish_review(self):
        for environment in ({'BUILD_EXIT': '8'}, {'NO_INDEX': '1'}):
            with self.subTest(environment=environment):
                self.calls_path.unlink(missing_ok=True)
                result = self.run_script('preview-web.py', '--review', **environment)
                self.assert_no_url(result)
                self.assertEqual([call[0] for call in self.calls()], ['flutter'])

    def test_review_rejects_uncommitted_inputs(self):
        for state in ('modified', 'staged', 'untracked'):
            with self.subTest(state=state):
                if state == 'untracked':
                    self.input.write_text('committed input')
                    self.git('reset', '--quiet')
                    (self.repo / 'untracked.txt').write_text('new input')
                else:
                    self.input.write_text('uncommitted input')
                    if state == 'staged':
                        self.git('add', str(self.input))
                result = self.run_script('preview-web.py', '--review')
                self.assert_no_url(result)

    def test_check_accepts_full_commit_marker_with_optional_newline(self):
        for suffix in ('', '\n'):
            with self.subTest(suffix=suffix), self.server(self.commit + suffix) as url:
                result = self.run_script('check-review.py', url, 'candidate')
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIn(self.commit, result.stdout)

    def test_check_rejects_stale_malformed_and_ordinary_previews(self):
        for marker in (None, '0' * 40, self.commit[:12], self.commit + '\nextra'):
            with self.subTest(marker=marker), self.server(marker) as url:
                result = self.run_script('check-review.py', url, 'candidate')
                self.assertNotEqual(result.returncode, 0, result.stdout)
                self.assertNotIn(self.commit, result.stdout)
                (self.directory / 'served' / '.bonk-review-commit').unlink(missing_ok=True)

    def test_check_rejects_preview_after_candidate_advances(self):
        self.input.write_text('next committed input')
        self.git('add', '.')
        self.git('commit', '--quiet', '-m', 'next fixture')
        self.git('branch', '--force', 'candidate', 'HEAD')
        with self.server(self.commit) as url:
            result = self.run_script('check-review.py', url, 'candidate')
            self.assertNotEqual(result.returncode, 0, result.stdout)
            self.assertNotIn(self.commit, result.stdout)

    def test_check_rejects_dead_preview_and_unknown_candidate(self):
        with socket.socket() as reserved:
            reserved.bind(('127.0.0.1', 0))
            url = f'http://127.0.0.1:{reserved.getsockname()[1]}/'
        result = self.run_script('check-review.py', url, 'candidate')
        self.assertNotEqual(result.returncode, 0, result.stdout)
        with self.server(self.commit) as url:
            result = self.run_script('check-review.py', url, 'missing-ref')
            self.assertNotEqual(result.returncode, 0, result.stdout)

    def advance_candidate(self):
        self.git('checkout', '--quiet', 'candidate')
        self.input.write_text('reviewed candidate input')
        self.git('add', '.')
        self.git('commit', '--quiet', '-m', 'candidate change')
        candidate = self.git('rev-parse', 'HEAD').strip()
        self.git('checkout', '--quiet', 'main')
        return candidate

    def test_merge_fast_forwards_main_to_live_verified_candidate(self):
        candidate = self.advance_candidate()
        with self.server(candidate) as url:
            result = self.run_script('check-review.py', '--merge', url, 'candidate')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn(candidate, result.stdout)
        self.assertEqual(self.git('rev-parse', 'main').strip(), candidate)
        self.assertEqual(self.git('branch', '--show-current').strip(), 'main')
        self.assertEqual(self.input.read_text(), 'reviewed candidate input')
        self.assertEqual(self.git('status', '--porcelain'), '')

    def test_merge_rejects_stale_preview_without_moving_main(self):
        self.advance_candidate()
        with self.server(self.commit) as url:
            result = self.run_script('check-review.py', '--merge', url, 'candidate')
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertEqual(self.git('rev-parse', 'main').strip(), self.commit)
        self.assertEqual(self.input.read_text(), 'committed input')
        self.assertEqual(self.git('status', '--porcelain'), '')

    def test_merge_rejects_other_checked_out_branch(self):
        candidate = self.advance_candidate()
        self.git('checkout', '--quiet', 'candidate')
        with self.server(candidate) as url:
            result = self.run_script('check-review.py', '--merge', url, 'candidate')
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertEqual(self.git('rev-parse', 'main').strip(), self.commit)
        self.assertEqual(self.git('branch', '--show-current').strip(), 'candidate')

    def test_merge_rejects_divergent_main_without_changing_history(self):
        candidate = self.advance_candidate()
        (self.repo / 'destination.txt').write_text('destination change')
        self.git('add', '.')
        self.git('commit', '--quiet', '-m', 'destination change')
        destination = self.git('rev-parse', 'HEAD').strip()
        with self.server(candidate) as url:
            result = self.run_script('check-review.py', '--merge', url, 'candidate')
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertEqual(self.git('rev-parse', 'main').strip(), destination)
        self.assertEqual(self.git('status', '--porcelain'), '')

    def test_existing_smoke_mode_still_exits(self):
        output = self.directory / 'existing-build'
        output.mkdir()
        (output / 'index.html').write_text('fresh review build')
        result = self.run_script('preview-web.py', '--smoke', str(output))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual([call[0] for call in self.calls()], ['node'])
        self.assertTrue(self.smoked.exists())
        self.assertNotRegex(result.stdout, r'http://127\.0\.0\.1:\d+/')


if __name__ == '__main__':
    unittest.main()
