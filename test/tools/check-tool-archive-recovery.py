#!/usr/bin/env python3
"""Recover a worker path after a noisy shell capture, compaction, and restart."""

import argparse
import json
from pathlib import Path
import runpy
import shlex
import subprocess
import tempfile
import threading

HERE = Path(__file__).resolve().parent
H = runpy.run_path(str(HERE / 'check-http-timeout-lifecycle.py'))
SUCCESS = runpy.run_path(str(HERE / 'check-subagent-steering.py'))['build_sse_success']
WORKER = 'worker reply: ' + 'z' * 220_000
NOISE = b'\xff' + b'e' * 180_000


def event(kind, **fields):
    return f'event: {kind}\ndata: {json.dumps(dict(type=kind, **fields))}\n\n'.encode()


def complete(items, input_tokens=8):
    return event('response.completed', response={
        'id': 'resp_archive', 'status': 'completed', 'output': items,
        'usage': {'input_tokens': input_tokens, 'output_tokens': 3,
                  'total_tokens': input_tokens + 3},
    })


def shell(command, call_id, input_tokens=8):
    tool = {'type': 'function_call', 'id': f'fc_{call_id}',
            'call_id': call_id, 'name': 'shell',
            'arguments': json.dumps({'command': command})}
    return event('response.output_item.done', item=tool) + complete([tool], input_tokens)


class Handler(H['StallHandler']):
    def do_POST(self):
        req = json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        instructions = req.get('instructions', '')
        items = req.get('input', [])
        wire = next((json.dumps(item) for item in reversed(items) if item.get("role") == "user"), "")
        if 'context summarization assistant' in instructions:
            self.server.summarized += 1
            payload = SUCCESS('Checkpoint, without archive references.')
        elif 'WORKER-PROBE-089' in wire:
            payload = b''.join(event('response.output_text.delta', item_id='msg_worker',
                                     output_index=0, content_index=0,
                                     delta=WORKER[i:i + 8000])
                               for i in range(0, len(WORKER), 8000)) + complete([])
        elif 'RESTART-PROBE-819' in wire:
            self.server.resumed = req
            payload = SUCCESS('Resumed')
        elif any(x.get('call_id') == 'call_second' and
                 x.get('type') == 'function_call_output' for x in items):
            payload = SUCCESS('Second complete')
        elif 'SECOND-PROBE-386' in wire:
            payload = shell('printf second', 'call_second', 32_000)
        elif any(x.get('call_id') == 'call_worker' and
                 x.get('type') == 'function_call_output' for x in items):
            self.server.preview = req
            payload = SUCCESS('First complete')
        else:
            payload = shell(self.server.worker, 'call_worker')
        self.send_response(200)
        self.send_header('Content-Type', 'text/event-stream')
        self.send_header('Connection', 'close')
        self.end_headers()
        self.wfile.write(payload)


def run(binary):
    with tempfile.TemporaryDirectory(prefix='coyote-tool-archive-') as scratch:
        temporary = Path(scratch)
        home = temporary / 'home with space é'
        noise = temporary / 'noise'
        noise.write_bytes(NOISE)
        H['make_home'](home, 0)
        settings = home / '.coyote' / 'settings.json'
        settings.write_text(json.dumps(dict(json.loads(settings.read_text()),
                                            compactionThresholdPercent=10)))
        server = H['StallServer'](('127.0.0.1', 0))
        server.RequestHandlerClass = Handler
        server.summarized = 0
        server.resumed = server.preview = None
        server.worker = ('cat ' + shlex.quote(str(noise)) + ' >&2; exec '
                         + shlex.join([str(binary), '--subagent', '--frontend',
                                       'plain', '--no-tools', '--prompt', 'WORKER-PROBE-089']))
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        env = H['child_environment'](home, f'http://127.0.0.1:{server.server_port}/api/v1', rpc=False)

        def prompt(text, *args, environment=env):
            child = H['start_child'](binary, ['--one-shot', '--frontend', 'plain',
                                             *args, '--prompt', text], environment)
            try:
                stdout, stderr = child.communicate(timeout=35)
                assert child.returncode == 0 and stdout, stderr[-1000:]
                result = json.loads(stdout)
                assert 'output' in result, (result, stderr[-1000:])
                return result
            finally:
                H['terminate_reap'](child)

        try:
            first = prompt('FIRST-PROBE-277')
            sid = first['session_id']
            log, = (home / '.coyote' / 'sessions').rglob(f'{sid}.jsonl')
            # This user turn alone exceeds the keep-recent target, so the
            # earlier tool result is genuinely removed from active history.
            text = 'SECOND-PROBE-386 ' + 'y' * 100_000
            compactor = H['start_child'](binary, ['--frontend', 'plain',
                                                  '--session', sid, '--prompt', text], env)
            try:
                output, errors = compactor.communicate(timeout=35)
                assert compactor.returncode == 0 and 'Second complete' in output, errors[-1000:]
            finally:
                H['terminate_reap'](compactor)
            assert server.summarized >= 1
            assert prompt('RESTART-PROBE-819', '--session', sid)['output'] == 'Resumed'
            records = [json.loads(line) for line in log.read_text().splitlines()]
            assert any(r['type'] == 'compaction' and r['firstKeptMessageIndex'] > 0
                       for r in records)
            resumed = server.resumed
            locator = resumed['instructions'].split('Current session JSONL path (JSON string): ', 1)[1].splitlines()[0]
            assert json.loads(locator) == str(log), (locator, str(log))
            assert not any(x.get('call_id') == 'call_worker' for x in resumed['input'])
            message, = (r['message'] for r in records if r.get('message', {}).get('role') == 'toolResult'
                        and r['message']['toolCallId'] == 'call_worker')
            metadata = message['toolCapture']
            root = log.parent / f'{sid}.tool-results'
            stdout = root / metadata['stdout']['artifact']
            stderr = root / metadata['stderr']['artifact']
            assert metadata['previewTruncated'] and len(message['content'][0]['text']) < 70_000
            for name, file in [('stdout', stdout), ('stderr', stderr)]:
                assert metadata[name]['status'] == 'complete'
                assert metadata[name]['encoding'] == 'raw'
                assert metadata[name]['bytes'] == file.stat().st_size
                assert not file.stat().st_mode & 0o077
            preview, = (x['output'] for x in server.preview['input']
                        if x.get('type') == 'function_call_output')
            if isinstance(preview, list):
                preview = '\n'.join(part['text'] for part in preview if 'text' in part)
            prefix = '[Coyote tool capture: '
            assert preview.startswith(prefix)
            header_fields = json.loads(preview.splitlines()[0][len(prefix):-1])
            assert header_fields['stdout']['artifact'] == str(stdout)
            assert header_fields['stderr']['artifact'] == str(stderr)
            archived = stdout.read_bytes()
            header, reply = map(json.loads, archived.splitlines())
            child = Path(header['session_path'])
            assert header['type'] == 'session' and child.is_absolute()
            with child.open() as session:
                assert json.loads(session.readline())['id'] == header['session_id']
            assert reply == {'output': WORKER}
            assert stderr.read_bytes().startswith(NOISE)
            # A memory-only run still executes tools without writing artifacts.
            old_roots = set(home.rglob('*.tool-results'))
            assert prompt('SECOND-PROBE-386', '--no-session')['output'] == 'Second complete'
            assert set(home.rglob('*.tool-results')) == old_roots
            fault = temporary / 'archive-fault.so'
            source = HERE.parent / 'native' / 'tool_archive_write_fault.c'
            subprocess.run(['cc', '-shared', '-fPIC', '-Wall', '-Wextra',
                            '-o', str(fault), str(source)], check=True, timeout=15)
            failed = prompt('FIRST-PROBE-277', environment=dict(env, LD_PRELOAD=str(fault)))
            assert failed['output'] == 'First complete'
            failed_log, = home.rglob(f'{failed["session_id"]}.jsonl')
            failed_result, = (r['message'] for line in failed_log.read_text().splitlines()
                              if (r := json.loads(line)).get('message', {}).get('role')
                              == 'toolResult')
            failed_capture = failed_result['toolCapture']
            assert failed_result['status'] == 'success'
            assert failed_capture['previewTruncated']
            for stream in ('stdout', 'stderr'):
                assert failed_capture[stream]['status'] == 'unavailable'
                assert 'artifact' not in failed_capture[stream]
            assert failed_capture['stderr']['bytes'] >= len(NOISE)
            assert failed_capture['stdout']['bytes'] > len(WORKER)
            failed_root = failed_log.parent / f'{failed["session_id"]}.tool-results'
            assert not any(p.is_file() for p in failed_root.rglob('*'))
            print('PASS: exact worker path after compaction and restart; split archives, '
                  'bounded previews, no-session opt-out, and ENOSPC draining')
        finally:
            server.shutdown()
            server.server_close()
            thread.join(timeout=2)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--binary', type=Path, default=H['DEFAULT_BINARY'])
    run(parser.parse_args().binary.resolve())
