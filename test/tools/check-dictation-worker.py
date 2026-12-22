#!/usr/bin/env python3
"""Verify real-worker dictation with fake SDL and a loopback HTTP server."""

import base64
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
import os
from pathlib import Path
import struct
import subprocess
import tempfile
from threading import Thread


ROOT = Path(__file__).resolve().parents[2]
WORKER = ROOT / 'test/bin/dictation_worker_test'
TRANSCRIPTIONS = '/api/v1/audio/transcriptions'
MODEL = 'safe/model'
CHUNK = 3 * 4096
HEADER = 44
SAMPLE_PATTERN = bytes(range(251))


class Fixture(BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'

    def log_message(self, _format, *_args):
        pass

    def send_json(self, value, status=200):
        body = json.dumps(value).encode()
        self.send_response(status)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(body)))
        self.send_header('Connection', 'close')
        self.end_headers()
        self.wfile.write(body)
        self.close_connection = True

    def do_GET(self):
        if self.path == TRANSCRIPTIONS + '/models':
            self.send_json({'data': [{'id': MODEL, 'name': 'Fixture speech',
                                     'endpoints': [{
                                         'provider_slug': 'strict',
                                         'provider_name': 'Fixture provider',
                                         'output_modalities': [{'type': 'transcription',
                                             'supported_parameters': {
                                                 'response_format': {'values': ['json']}}}],
                                     }]}]})
        elif self.path == '/api/v1/endpoints/zdr':
            self.send_json({'data': [{'model_id': MODEL, 'tag': 'strict',
                                     'provider_name': 'Fixture provider',
                                     'safety_retention': False,
                                     'pricing': {'prompt': '0.01', 'completion': '0'}}]})
        elif self.path == '/api/v1/models/' + MODEL + '/endpoints':
            self.send_json({'data': {'endpoints': []}})
        else:
            self.send_json({}, 404)

    def do_POST(self):
        if self.path != TRANSCRIPTIONS:
            self.send_json({}, 404)
            return
        if self.headers.get('Authorization') != 'Bearer fixture-key':
            self.send_json({}, 401)
            return
        length = int(self.headers['Content-Length'])
        self.server.posts.append(length)
        if self.server.scenario == 'refuse':
            self.send_json({'private_detail': 'must not display'}, 413)
            return
        self.connection.settimeout(10)
        self.server.uploads.append(json.loads(self.rfile.read(length)))
        self.send_json({'text': 'fixture transcript'})


def expected_wav(pcm_size):
    repeats, tail = divmod(pcm_size, len(SAMPLE_PATTERN))
    samples = SAMPLE_PATTERN * repeats + SAMPLE_PATTERN[:tail]
    header = struct.pack('<4sI8sIHHIIHH4sI', b'RIFF', pcm_size + 36,
                         b'WAVEfmt ', 16, 1, 1, 16_000, 32_000, 2, 16,
                         b'data', pcm_size)
    return header + samples


def main():
    if not WORKER.is_file():
        raise SystemExit('Build the development test project first.')
    with tempfile.TemporaryDirectory(prefix='coyote-dictation-') as temp:
        shim = Path(temp) / 'fake-sdl.so'
        subprocess.run([os.environ.get('CC', 'cc'), '-std=c11', '-Wall',
                        '-Wextra', '-Wpedantic', '-Werror', '-shared', '-fPIC',
                        '-DDICTATION_WORKER_TEST', '-o', str(shim),
                        str(ROOT / 'test/native/dictation_capture_fake_sdl.c')],
                       check=True, timeout=15)
        with HTTPServer(('127.0.0.1', 0), Fixture) as server:
            server.uploads = []
            server.posts = []
            thread = Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                cases = [('accept', n) for n in (
                    CHUNK - HEADER, CHUNK - HEADER + 2, CHUNK - HEADER + 4,
                    2_000_000, 25_000_002)]
                cases += [('refuse', 25_000_002), ('cancel', 12_288)]
                for index, (scenario, size) in enumerate(cases):
                    run_dir = Path(temp) / str(index)
                    run_dir.mkdir()
                    (run_dir / 'existing.wav').write_bytes(b'do not overwrite')
                    server.scenario = scenario
                    env = dict(HOME=temp, PATH=os.defpath, LC_ALL='C',
                               NO_PROXY='127.0.0.1', LD_PRELOAD=str(shim),
                               COYOTE_TEST_PCM_BYTES=str(size))
                    subprocess.run([str(WORKER), str(server.server_port),
                                    scenario], check=True, env=env, timeout=24,
                                   cwd=run_dir, stdin=subprocess.DEVNULL)
                    assert len(server.posts) == (scenario != 'cancel'), scenario
                    server.posts.clear()
                    assert (run_dir / 'existing.wav').read_bytes() == b'do not overwrite'
                    if scenario == 'refuse':
                        assert not server.uploads
                        assert (run_dir / 'saved.wav').read_bytes() == expected_wav(size)
                    elif scenario == 'accept':
                        assert len(server.uploads) == 1
                        request = server.uploads.pop()
                        assert request['model'] == MODEL
                        assert request['provider'] == {
                            'zdr': True, 'data_collection': 'deny', 'only': ['strict'],
                        }
                        audio = request['input_audio']
                        assert audio['format'] == 'wav'
                        wav = expected_wav(size)
                        assert base64.b64decode(audio['data'], validate=True) == wav
                        assert audio['data'] == base64.b64encode(wav).decode('ascii')
                    else:
                        assert not server.uploads
                    print(f'Dictation worker passed: {scenario}, {size + HEADER:,} WAV bytes')
            finally:
                server.shutdown()
                thread.join()


if __name__ == '__main__':
    main()
