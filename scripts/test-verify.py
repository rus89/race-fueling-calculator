#!/usr/bin/env python3
# ABOUTME: Exercises shared verification and commit hooks with isolated command stubs.
# ABOUTME: Checks diagnostics, journal counts, process failures, and interruption.
import errno
import json
import os
from pathlib import Path
import pty
import select
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest


ROOT = Path(__file__).resolve().parent.parent
VERIFY = ROOT / 'scripts' / 'verify.sh'
NODE = shutil.which('node')
STUB = r'''
import json
import os
from pathlib import Path
import signal
import sys

command = Path(sys.argv[0]).name
args = sys.argv[1:]
with open(os.environ['VERIFY_CALLS'], 'a') as log:
    log.write(json.dumps([command, args, str(Path.cwd())]) + '\n')
if command == 'dart' and args[0] == 'analyze':
    print(os.environ.get('ANALYSIS_OUTPUT', 'No issues found!'))
    sys.exit(int(os.environ.get('ANALYSIS_EXIT', '0')))
if args[0] == 'test':
    if command == 'flutter':
        print('00:00 +7: still running', flush=True)
        if os.environ.get('FLUTTER_INTERRUPT'):
            signal.signal(signal.SIGINT, signal.SIG_DFL)
            Path(os.environ['VERIFY_READY']).touch()
            while True:
                signal.pause()
        if os.environ.get('FLUTTER_PARTIAL'):
            sys.exit(9)
        if os.environ.get('FLUTTER_VERBOSE'):
            print('verbose passing app output\n' * int(os.environ['FLUTTER_VERBOSE']))
        print(os.environ.get('FLUTTER_FINAL', '00:01 +23: All tests passed!'))
        sys.exit(int(os.environ.get('FLUTTER_EXIT', '0')))
    count = 11 if Path.cwd().name == 'core' else 17
    print(f'00:00 +1: progress before final result')
    print(f'00:01 +{count}: All tests passed!')
    sys.exit(0)
if command == 'flutter' and args[:2] == ['build', 'web']:
    sys.exit(int(os.environ.get('BUILD_EXIT', '0')))
print('Unexpected stub invocation', command, args, file=sys.stderr)
sys.exit(98)
'''


class VerifyJournalTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='verify-regression-')
        self.addCleanup(temporary.cleanup)
        self.directory = Path(temporary.name)
        bin_directory = self.directory / 'bin'
        bin_directory.mkdir()
        for name in ('dart', 'flutter'):
            executable = bin_directory / name
            executable.write_text(f'#!{sys.executable}\n' + STUB)
            executable.chmod(0o755)
        self.calls_path = self.directory / 'calls.jsonl'
        self.ready_path = self.directory / 'ready'
        self.environment = {
            **os.environ,
            'PATH': str(bin_directory) + os.pathsep + '/usr/bin:/bin:/usr/sbin:/sbin',
            'VERIFY_CALLS': str(self.calls_path),
            'VERIFY_READY': str(self.ready_path),
            'NO_COLOR': '1',
        }

    def run_verify(self, *arguments, **environment):
        return subprocess.run(
            ['/bin/bash', str(VERIFY), *arguments],
            cwd=self.directory,
            env={**self.environment, **environment},
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            timeout=15,
            check=False,
        )

    def run_commit_hook(self, script=None, **environment):
        # A copied checkout also proves the hook resolves its own shared script.
        checkout = self.directory / 'checkout'
        shutil.copytree(ROOT / 'agent-config' / 'hooks', checkout / 'agent-config' / 'hooks')
        (checkout / 'scripts').mkdir()
        if script is None:
            shutil.copyfile(VERIFY, checkout / 'scripts' / 'verify.sh')
            for package in ('core', 'cli', 'app'):
                (checkout / 'packages' / package).mkdir(parents=True)
        else:
            (checkout / 'scripts' / 'verify.sh').write_text(script)
        result = subprocess.run(
            [NODE, str(checkout / 'agent-config' / 'hooks' / 'run.cjs')],
            input=json.dumps({
                'hook_event_name': 'PreToolUse',
                'tool_name': 'Bash',
                'tool_input': {'command': 'git commit -m "test"'},
            }),
            cwd=self.directory,
            env={**self.environment, **environment},
            capture_output=True, text=True, timeout=15, check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, '')
        return json.loads(result.stdout)['hookSpecificOutput'] if result.stdout else None

    @unittest.skipUnless(NODE, 'requires Node for the existing agent hook')
    def test_commit_hook_delegates_to_shared_script(self):
        marker = self.directory / 'shared-script-ran'
        result = self.run_commit_hook(f'touch "{marker}"\nexit 0\n')
        self.assertTrue(marker.exists())
        self.assertIsNone(result)
        self.assertFalse(self.calls_path.exists())

    @unittest.skipUnless(NODE, 'requires Node for the existing agent hook')
    def test_commit_hook_denies_shared_script_failure(self):
        result = self.run_commit_hook('echo "shared verification failure" >&2\nexit 7\n')
        self.assertEqual(result['permissionDecision'], 'deny')
        self.assertIn('shared verification failure', result['permissionDecisionReason'])

    @unittest.skipUnless(NODE, 'requires Node for the existing agent hook')
    def test_commit_hook_allows_output_larger_than_child_process_buffer(self):
        result = self.run_commit_hook(FLUTTER_VERBOSE='400000')
        self.assertIsNone(result)
        self.assertEqual(len(self.calls()), 4)

    @unittest.skipUnless(NODE, 'requires Node for the existing agent hook')
    def test_commit_hook_retains_early_failure_after_verbose_suite(self):
        result = self.run_commit_hook(
            ANALYSIS_EXIT='2', ANALYSIS_OUTPUT='lib/example.dart:42: fix this analyzer issue',
            FLUTTER_VERBOSE='1000',
        )
        self.assertEqual(result['permissionDecision'], 'deny')
        self.assertIn('Workspace analysis', result['permissionDecisionReason'])
        self.assertIn('lib/example.dart:42: fix this analyzer issue', result['permissionDecisionReason'])
        self.assertEqual(len(self.calls()), 4)

    def journal(self, output):
        self.assertEqual(output.count('== Journal draft =='), 1, output)
        draft = output.split('== Journal draft ==', 1)[1].strip()
        self.assertEqual(len(draft.splitlines()), 1, draft)
        self.assertNotIn('```', draft)
        return draft

    def calls(self):
        return [json.loads(line) for line in self.calls_path.read_text().splitlines()]

    def assert_web_skipped(self, draft):
        self.assertIn('Web build **skipped**.', draft)
        self.assertIn('Chrome smoke check **skipped**.', draft)

    def test_success_has_head_and_only_final_counts(self):
        result = self.run_verify('--journal')
        self.assertEqual(result.returncode, 0, result.stdout)
        draft = self.journal(result.stdout)
        head = subprocess.check_output(
            ['git', '-C', str(ROOT), 'rev-parse', '--short', 'HEAD'], text=True
        ).strip()
        self.assertIn(head, draft)
        self.assertIn('Workspace analysis **passed**.', draft)
        for label, count in [('Core', 11), ('CLI', 17), ('Flutter', 23)]:
            self.assertIn(
                f'{label} tests **passed** ({count} passed, 0 failed, 0 skipped).', draft
            )
        self.assert_web_skipped(draft)
        calls = self.calls()
        self.assertEqual(len(calls), 4)
        self.assertEqual(calls[0][:2], ['dart', ['analyze']])
        for call, package in zip(calls[1:], ('core', 'cli', 'app')):
            self.assertEqual(Path(call[2]), ROOT / 'packages' / package)
            self.assertIn('expanded', call[1])

    def test_partial_flutter_failure_does_not_claim_progress_as_result(self):
        result = self.run_verify('--journal', FLUTTER_PARTIAL='1')
        self.assertNotEqual(result.returncode, 0, result.stdout)
        draft = self.journal(result.stdout)
        self.assertIn('Flutter tests **failed** (exit 9)', draft)
        self.assertNotRegex(draft.split('Flutter tests', 1)[1].split('Web build', 1)[0], r'\d+ passed')
        self.assert_web_skipped(draft)

    def test_final_failure_includes_all_reported_counts(self):
        result = self.run_verify(
            '--journal',
            FLUTTER_FINAL='00:01 +123 ~1 -2: Some tests failed.',
            FLUTTER_EXIT='1',
        )
        self.assertNotEqual(result.returncode, 0, result.stdout)
        draft = self.journal(result.stdout)
        self.assertRegex(
            draft,
            r'Flutter tests \*\*failed\*\* \(exit 1\) \(123 passed, 2 failed, 1 skipped\)\.',
        )

    def test_all_skipped_and_no_tests_are_final_results(self):
        for final, skipped in [('00:01 +0 ~3: All tests skipped.', 3), ('No tests ran.', 0)]:
            with self.subTest(final=final):
                result = self.run_verify('--journal', FLUTTER_FINAL=final)
                self.assertEqual(result.returncode, 0, result.stdout)
                self.assertIn(
                    f'Flutter tests **passed** (0 passed, 0 failed, {skipped} skipped).',
                    self.journal(result.stdout),
                )

    def test_web_build_failure_skips_smoke(self):
        result = self.run_verify('--journal', '--web', BUILD_EXIT='8')
        self.assertNotEqual(result.returncode, 0, result.stdout)
        draft = self.journal(result.stdout)
        self.assertIn('Web build **failed** (exit 8).', draft)
        self.assertIn('Chrome smoke check **skipped**.', draft)
        self.assertEqual(self.calls()[-1][1][:2], ['build', 'web'])

    def test_default_mode_keeps_exit_statuses_without_journal(self):
        result = self.run_verify()
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertNotIn('== Journal draft ==', result.stdout)
        for label in ('Workspace analysis', 'Core tests', 'CLI tests', 'App tests'):
            self.assertIn(f'{label}: exit 0', result.stdout)
        self.assertEqual(len(self.calls()), 4)

    @unittest.skipUnless(os.name == 'posix', 'requires a foreground terminal')
    def test_terminal_ctrl_c_interrupts_flutter_without_final_counts(self):
        child, terminal = pty.fork()
        if child == 0:
            os.chdir(self.directory)
            os.execve(
                '/bin/bash', ['/bin/bash', str(VERIFY), '--journal', '--web'],
                {**self.environment, 'FLUTTER_INTERRUPT': '1'},
            )
        output = bytearray()
        status = None
        reaped = False
        interrupted = False
        deadline = time.monotonic() + 15
        try:
            while time.monotonic() < deadline:
                if self.ready_path.exists() and not interrupted:
                    self.assertEqual(os.tcgetpgrp(terminal), child)
                    os.write(terminal, b'\x03')
                    interrupted = True
                readable, _, _ = select.select([terminal], [], [], 0.05)
                if readable:
                    try:
                        chunk = os.read(terminal, 65536)
                    except OSError as error:
                        if error.errno != errno.EIO:
                            raise
                        chunk = b''
                    output.extend(chunk)
                    if not chunk:
                        break
            while time.monotonic() < deadline:
                waited, status = os.waitpid(child, os.WNOHANG)
                if waited:
                    reaped = True
                    break
                time.sleep(0.01)
            if not reaped:
                self.fail('Verification did not exit after terminal Ctrl+C:\n' + output.decode(errors='replace'))
        finally:
            if not reaped:
                try:
                    os.killpg(child, signal.SIGKILL)
                except ProcessLookupError:
                    pass
                try:
                    os.waitpid(child, 0)
                except ChildProcessError:
                    pass
            os.close(terminal)
        text = output.decode(errors='replace').replace('\r\n', '\n')
        self.assertTrue(interrupted, text)
        self.assertEqual(os.waitstatus_to_exitcode(status), 130, text)
        draft = self.journal(text)
        self.assertIn('Flutter tests **interrupted** (exit 130)', draft)
        self.assertNotRegex(draft.split('Flutter tests', 1)[1].split('Web build', 1)[0], r'\d+ passed')
        self.assert_web_skipped(draft)
        self.assertEqual(len(self.calls()), 4)


if __name__ == '__main__':
    unittest.main()
