"""Run from plugin root: python3 tests/interop/replay.py GF_HOST PI_PACKAGE.
Uses both clients, an isolated HOME and a scripted loopback chat endpoint.
"""
import json
import os
from pathlib import Path
import queue
import subprocess
import sys
import tempfile
import threading
from collections.abc import Callable, Iterable
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from typing import Any

Row = dict[str, Any]

ROOT = Path(__file__).resolve().parents[2]
PLAN = 'Plan:\n1. Inspect sample\n2. Compare sample\n3. Report findings'
REFINE = 'Use the smaller sample.'


def write(path: Path, data: object) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data))


class ProbeServer(ThreadingHTTPServer):
    def __init__(self) -> None:
        super().__init__(('127.0.0.1', 0), Model)
        self.requests: list[Row] = []
        self.replies: queue.Queue[str | Row] = queue.Queue()


class Model(BaseHTTPRequestHandler):
    server: ProbeServer

    def log_message(self, fmt: str, *args: object) -> None:
        pass  # No access log: assertions inspect the captured requests.

    def do_POST(self) -> None:
        if self.path != '/v1/chat/completions':
            self.send_error(404)
            return
        try:
            length = int(self.headers.get('Content-Length', '0'))
            if not 0 < length <= 2**20:
                raise ValueError('invalid request length')
            request = json.loads(self.rfile.read(length))
            if not isinstance(request, dict) or not isinstance(request.get('messages'), list):
                raise ValueError('missing messages')
        except ValueError:
            self.send_error(400, 'Invalid chat request')
            return
        self.server.requests.append(request)
        try:
            reply = self.server.replies.get_nowait()
        except queue.Empty:
            self.send_error(400, 'Unexpected extra model turn')
            return
        self.send_response(200)
        self.send_header('Content-Type', 'text/event-stream')
        self.end_headers()
        if isinstance(reply, dict):
            delta = {'role': 'assistant', 'tool_calls': [reply]}
            finish = 'tool_calls'
        else:
            delta, finish = {'role': 'assistant', 'content': reply}, 'stop'
        for delta, stop in [(delta, None), ({}, finish)]:
            chunk = dict(id='sample', object='chat.completion.chunk', created=1, model='probe',
                         choices=[dict(index=0, delta=delta, finish_reason=stop)])
            self.wfile.write(('data: ' + json.dumps(chunk) + '\n\n').encode())
        self.wfile.write(b'data: [DONE]\n\n')


def session(directory: Path) -> tuple[Path, list[Row]]:
    file, = directory.rglob('*.jsonl')
    return file, [json.loads(line) for line in file.read_text().splitlines()]


def state(rows: list[Row]) -> Row:
    return next(r['data'] for r in reversed(rows) if r.get('customType') == 'plan-mode')


def progress(rows: list[Row]) -> list[bool]:
    return [t['completed'] for t in state(rows)['todos']]


def descendant(before: list[Row], after: list[Row]) -> None:
    assert after[:len(before)] == before
    for a, b in zip(after[len(before)-1:], after[len(before):]):
        assert b['parentId'] == a['id'], b


def rpc(cmd: list[str], env: dict[str, str], cwd: Path, *, status: str,
        prompt: str | None = None, choices: Iterable[str] = (),
        done: Callable[[], bool] | None = None) -> None:
    """Observe actual status on startup. For prompts, wait for persisted target state."""
    with subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True,
                          env=env, cwd=cwd) as proc:
        assert proc.stdin is not None and proc.stdout is not None
        events: queue.Queue[str] = queue.Queue()

        def read() -> None:
            for line in proc.stdout:
                events.put(line)
            events.put('')

        reader = threading.Thread(target=read, daemon=True)
        reader.start()

        def send(**obj: str) -> None:
            proc.stdin.write(json.dumps(obj) + '\n')
            proc.stdin.flush()
        choices = iter(choices)
        try:
            while True:
                try:
                    line = events.get(timeout=30)
                except queue.Empty as exc:
                    raise TimeoutError(f'Pi RPC stalled waiting for {status!r} or agent_end') from exc
                assert line, 'Pi RPC exited before expected status'
                event = json.loads(line)
                method = event.get('method')
                if method == 'setStatus' and status in event.get('statusText', ''):
                    if prompt is None:
                        break
                    send(type='prompt', message=prompt)
                    prompt, status = None, '__unreachable__'
                elif method in ('select', 'editor'):
                    send(type='extension_ui_response', id=event['id'], value=next(choices))
                elif event['type'] == 'agent_end' and done and done():
                    break
        finally:
            proc.terminate()
            try:
                proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait()
            reader.join()


def run(tmp: Path, host: Path, pkg: Path, server: ProbeServer, check_fork: bool) -> None:
    assert json.loads((pkg/'package.json').read_text())['version'] == '1.7.0'
    work = tmp/'work'
    work.mkdir()
    for name in ['home', 'empty']:
        (tmp/name).mkdir()
    env = {k: os.environ[k] for k in ('PATH', 'LANG', 'TMPDIR') if k in os.environ}
    env.update(HOME=str(tmp/'home'), PI_BUILTIN_EXTENSIONS_DIR=str(tmp/'empty'), PI_OFFLINE='1')
    base = f'http://127.0.0.1:{server.server_port}/v1'
    model = dict(id='probe', name='Probe', reasoning=False, input=['text'], contextWindow=65536, maxTokens=1024)
    provider = dict(api='openai-completions', baseUrl=base)
    write(tmp/'gf/models/providers.json', ['loop'])
    write(tmp/'gf/models/loop.json', dict(provider, models=['probe']))
    write(tmp/'gf/models/loop/probe.json', dict(model, **provider))
    write(tmp/'gf/auth.json', {'loop': dict(type='api_key', key='local-test')})
    write(tmp/'pi/models.json', {'providers': {'loop': dict(provider, apiKey='local-test', models=[model])}})
    entry = tmp/'entry.scm'
    entry.write_text('(import (scheme process-context) (liii pi app cli))\n(exit (run-pi (command-line)))\n')
    gf = ['gf']
    for domain in ['app', 'code', 'agent', 'ai', 'gfsh', 'bash', 'highlight']:
        gf += ['-I', str(host/domain)]
    gf += [str(entry), 'pi']
    def gold(*args: str) -> None:
        subprocess.run(gf + list(args), env=dict(env, PI_CODING_AGENT_DIR=str(tmp/'gf')), cwd=work,
                       check=True, timeout=45)
    gold('link', '--local', str(ROOT))
    common = ['--provider', 'loop', '--model', 'probe', '--no-skills']
    pi = ['node', str(pkg/'dist/bundle/cli.js'), '--mode', 'rpc', '--agent-dir', str(tmp/'pi'),
          '--no-extensions', '--no-mcp', '-e', str(pkg/'examples/extensions/plan-mode/index.ts'),
          '-e', str(pkg/'examples/extensions/questionnaire.ts'), *common]
    def replies(*items: str | Row) -> None:
        for item in items:
            server.replies.put(item)
    a = tmp/'a'
    ask = dict(index=0, id='probe-question', type='function', function=dict(name='questionnaire',
               arguments=json.dumps({'questions': [{'id': 'scope', 'prompt': 'Which sample?',
                                      'options': [{'label': 'Small', 'value': 'small'}]}]})))
    replies(ask, PLAN, 'Noted.', '[DONE:1]')
    rpc(pi + ['--plan', '--session-dir', str(a)], env, work, status='plan', prompt='Plan the sample.',
        choices=['Execute the plan (track progress)'], done=lambda: progress(session(a)[1]) == [True, False, False])
    f, first = session(a)
    result, = [r['message'] for r in first if r.get('message', {}).get('role') == 'toolResult']
    assert result['toolCallId'] == 'probe-question' and result['details']['cancelled'] is True
    assert progress(first) == [True, False, False]
    # Pause deliberately at 2/3 so Pi can reopen an in-progress gf execution.
    replies('[DONE:2]\n[WAIT] Confirm the findings before reporting.')
    gold(*common, '--session-dir', str(a), '-c', '-p', 'Continue the sample.')
    _, second = session(a)
    descendant(first, second)
    assert progress(second) == [True, True, False]
    req = server.requests[-1]
    tool, = [m for m in req['messages'] if m['role'] == 'tool']
    assert tool['tool_call_id'] == 'probe-question' and 'UI not available' in str(tool['content'])
    assert 'details' not in tool and 'cancelled' not in str(tool['content'])
    system = '\n'.join(str(m['content']) for m in req['messages'] if m['role'] == 'system')
    assert '1. ✓ Inspect sample' in system and '2. ☐ Compare sample' in system
    # Pi persists a hidden plan-mode context; gf projects it even in execution.
    assert any('PLAN MODE ACTIVE' in str(m['content']) for m in req['messages'])
    assert 'write' in [t['function']['name'] for t in req['tools']]
    rpc(pi + ['--session', str(f)], env, work, status='2/3')
    print('PASS Pi 1/3 → gf 2/3 → Pi status 2/3')

    b = tmp/'b'
    replies(PLAN)
    gold(*common, '--plan', '--session-dir', str(b), '-p', 'Plan another sample.')
    f, first = session(b)
    assert state(first)['enabled']
    replies(PLAN, 'Noted.', PLAN, 'Noted.', '[DONE:1] [DONE:2] [DONE:3]')
    rpc(pi + ['--session', str(f)], env, work, status='plan', prompt='Review the sample.',
        choices=['Refine the plan', REFINE, 'Execute the plan (track progress)'],
        done=lambda: state(session(b)[1])['todos'] == [] and not state(session(b)[1])['enabled'])
    _, second = session(b)
    descendant(first, second)
    assert any(r.get('message', {}).get('role') == 'user' and REFINE in str(r['message']['content']) for r in second)
    kinds = [r.get('customType') for r in second[len(first):]]
    cards = [k for k in kinds if k in ('plan-todo-list', 'plan-mode-execute')]
    assert cards == ['plan-todo-list', 'plan-todo-list', 'plan-mode-execute']
    assert not server.replies.qsize()
    assert any(REFINE in str(r['messages'][-1]['content']) for r in server.requests)
    replies('Finished.')
    gold(*common, '--session-dir', str(b), '-c', '-p', 'Confirm status.')
    _, last = session(b)
    descendant(second, last)
    assert not progress(last) and not state(last)['executing']
    assert 'write' in [t['function']['name'] for t in server.requests[-1]['tools']]
    print('PASS gf plan → Pi Refine/Execute → gf normal')

    # Reopen the checked-in Pi sample without Plan, then restore the same leaf.
    golden = tmp/'golden'
    golden.mkdir()
    file = golden/'sample.jsonl'
    fixture = (ROOT/'tests/interop/pi-1.7.0-one-of-three.jsonl').read_text().splitlines()
    # Pi requires the header cwd to exist; relocate only this field in the copy.
    header = dict(json.loads(fixture[0]), cwd=str(work.resolve()))
    file.write_text('\n'.join([json.dumps(header), *fixture[1:]]) + '\n')
    _, original = session(golden)
    assert progress(original) == [True, False, False]
    link = work/'.gf/gfcode/plan-mode'
    assert link.is_symlink()
    link.unlink()
    replies('History is readable.')
    gold(*common, '--session-dir', str(golden), '-c', '-p', 'Read the history.')
    _, without = session(golden)
    descendant(original, without)
    assert all(r.get('customType') != 'plan-mode' for r in without[len(original):])
    gold('link', '--local', str(ROOT))
    replies('[DONE:2]\n[WAIT] Confirm the findings before reporting.')
    gold(*common, '--session-dir', str(golden), '-c', '-p', 'Continue the plan.')
    _, restored = session(golden)
    descendant(without, restored)
    assert progress(restored) == [True, True, False]
    rpc(pi + ['--session', str(file)], env, work, status='2/3')
    print('PASS Pi golden → gf without Plan → relink → Pi status 2/3')

    if not check_fork:
        return
    fork_dir = tmp/'fork'
    fork_dir.mkdir()
    subprocess.run(['node', str(ROOT/'tests/interop/fork.mjs'), str(pkg), str(file), str(fork_dir)],
                   env=env, cwd=work, check=True, timeout=15)
    source = file.read_bytes()
    fork, before = session(fork_dir)
    replies('[DONE:3]')
    gold(*common, '--session-dir', str(fork_dir), '-c', '-p', 'Finish the plan.')
    _, after = session(fork_dir)
    descendant(before, after)
    assert not progress(after) and not state(after)['executing']
    assert file.read_bytes() == source
    messages = str(server.requests[-1]['messages'])
    assert 'The sample plan is executing.' in messages
    assert 'after amendment' in messages and 'before amendment' not in messages, (
        f'custom_message edit lost: original={"before amendment" in messages}, '
        f'replacement={"after amendment" in messages}')
    print('PASS Pi active-leaf fork + compaction/context_edit → gf completion; sibling unchanged')


if __name__ == '__main__':
    args = sys.argv[1:]
    check_fork = args[:1] == ['--check-fork']
    if check_fork:
        args = args[1:]
    if len(args) != 2 or not __debug__:
        sys.exit('Usage: python3 tests/interop/replay.py [--check-fork] GF_HOST PI_PACKAGE (without -O)')
    host, pkg = [Path(arg).resolve() for arg in args]
    with tempfile.TemporaryDirectory() as d, ProbeServer() as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            run(Path(d), host, pkg, server, check_fork)
        finally:
            server.shutdown()
