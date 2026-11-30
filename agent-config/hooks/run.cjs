const fs = require('node:fs');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const { checkCommand } = require('./block-dangerous-commands.cjs');
const { checkBashCommand, checkFilePath } = require('./protect-secrets.cjs');

const root = path.resolve(__dirname, '../..');
const editTools = new Set(['Edit', 'Write', 'MultiEdit', 'apply_patch']);
const patchPath = /^\*\*\* (?:Add File|Update File|Delete File|Move to): ([^\r\n]+)$/gm;
const commitCommand = /\bgit(?:\s+-[cC]\s+(?:"[^"]+"|'[^']+'|\S+))*\s+commit(?:\s|$|[;&|])/;

function affectedFiles({ cwd = root, tool_name, tool_input = {} }) {
  const { command, file_path } = tool_input;
  if (tool_name === 'apply_patch' && typeof command === 'string') {
    return [...command.matchAll(patchPath)].map(match => path.resolve(cwd, match[1]));
  }

  return typeof file_path === 'string' && file_path
    ? [path.resolve(cwd, file_path)]
    : [];
}

function fileProtection(files, isEdit) {
  for (const file of files) {
    if (isEdit && (file.includes('.env') || file.includes('package-lock.json') ||
        file.split(path.sep).includes('.git'))) {
      return 'The edit touches a protected environment file, package lockfile, or Git path.';
    }

    const { pattern } = checkFilePath(file);
    if (pattern) return `[${pattern.id}] ${pattern.reason}`;
  }

  return null;
}

function runCheck(command, args, cwd, label) {
  const result = spawnSync(command, args, {
    cwd,
    encoding: 'utf8',
    maxBuffer: 8 * 1024 * 1024,
  });
  if (result.status === 0) return null;

  const details = [result.error?.message, result.stderr, result.stdout]
    .filter(Boolean)
    .join('\n')
    .trim()
    .slice(-3500);
  const outcome = result.signal || `exit ${result.status ?? 'unknown'}`;
  return `${label} (${outcome})\n${details}`.trimEnd();
}

function verifyCommit() {
  const checks = [
    ['dart', ['analyze'], root, 'Workspace analysis'],
    ['dart', ['test', '--reporter', 'expanded'], path.join(root, 'packages/core'), 'Core tests'],
    ['dart', ['test', '--reporter', 'expanded'], path.join(root, 'packages/cli'), 'CLI tests'],
    ['flutter', ['test', '--no-pub', '--reporter', 'expanded'], path.join(root, 'packages/app'), 'App tests'],
  ];
  const failures = checks.map(check => runCheck(...check)).filter(Boolean);
  return failures.length ? `Bonk pre-commit verification failed.\n\n${failures.join('\n\n')}` : null;
}

function beforeTool(input) {
  const { tool_name, tool_input = {} } = input;
  if (tool_name === 'Bash') {
    const command = tool_input.command;
    if (typeof command !== 'string') return null;

    const pattern = checkCommand(command).pattern || checkBashCommand(command).pattern;
    if (pattern) return `[${pattern.id}] ${pattern.reason}`;
    return commitCommand.test(command) ? verifyCommit() : null;
  }

  return fileProtection(affectedFiles(input), editTools.has(tool_name));
}

function formatAndAnalyze(files) {
  const dartFiles = new Set();
  for (const file of files) {
    if (!file.endsWith('.dart') || !fs.existsSync(file)) continue;

    const resolvedFile = fs.realpathSync(file);
    const relativeFile = path.relative(root, resolvedFile);
    if (relativeFile.startsWith(`..${path.sep}`) || path.isAbsolute(relativeFile)) continue;
    if (fs.statSync(resolvedFile).isFile()) dartFiles.add(relativeFile);
  }

  const failures = [];
  if (dartFiles.size) {
    const formatting = runCheck('dart', ['format', '--', ...dartFiles], root, 'Dart format');
    if (formatting) failures.push(formatting);
  }
  const analysis = runCheck('dart', ['analyze'], root, 'Workspace analysis');
  if (analysis) failures.push(analysis);
  return failures.join('\n\n');
}

function hookOutput(input) {
  const { hook_event_name, tool_name } = input;
  if (hook_event_name === 'PreToolUse') {
    const reason = beforeTool(input);
    if (reason) {
      return {
        hookEventName: hook_event_name,
        permissionDecision: 'deny',
        permissionDecisionReason: reason,
      };
    }
  }

  if (hook_event_name === 'PostToolUse' && editTools.has(tool_name)) {
    const feedback = formatAndAnalyze(affectedFiles(input));
    if (feedback) return { hookEventName: hook_event_name, additionalContext: feedback };
  }

  return null;
}

let input;
try {
  input = JSON.parse(fs.readFileSync(0, 'utf8'));
} catch {
  console.error('Bonk hooks expected a JSON tool event on stdin.');
  process.exit(1);
}

const output = hookOutput(input);
if (output) console.log(JSON.stringify({ hookSpecificOutput: output }));
