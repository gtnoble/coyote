#!/usr/bin/env python3
"""Offline steering regression for the headless subagent RPC channel.

Drives the real ``bin/coyote --subagent --no-tools --prompt ...`` lifecycle
against a local fake SSE model server while the first model request is held
open.  Two distinct ``steer`` commands with unique request ids are injected
while that first request is active; the test collects every model HTTP request
body and every RPC frame and checks the planned steering wire contract:

* ``steerResult`` is a sequenced RPC event whose payload is
  ``{requestId,status}`` with an optional ``reason``; statuses are ``queued``,
  ``applied``, or ``rejected``;
* an applied steer also emits ``requestStart`` with ``kind: steer`` and the
  exact steer text;
* steering text appears in the next model request body and never earlier;
* exactly one terminal frame, then natural EOF, and exactly two stdout JSON
  records: a ``session`` identity object carrying ``type``, ``session_id``,
  and ``session_path`` (string-or-null), followed by exactly one outcome
  object carrying ``output`` and no ``error``.  The reported session path
  must still exist and match the session header id.  Ordinary ``--one-shot``
  runs keep their single result record unchanged.

All timeouts are wall-clock bounds only; the fixture is loopback-only and
deterministic (the first SSE response is gated until steer intake is
observed).  Shared helpers are reused from check-http-timeout-lifecycle.py
via runpy; no production code is exercised beyond the repository binary.
"""

from __future__ import annotations

import argparse
import json
import os
import runpy
import socket
import subprocess
import sys
import tempfile
import threading
import time
from http.server import ThreadingHTTPServer
from pathlib import Path

HELPERS = runpy.run_path(
    str(Path(__file__).resolve().parent / "check-http-timeout-lifecycle.py"))

ROOT = HELPERS["ROOT"]
DEFAULT_BINARY = HELPERS["DEFAULT_BINARY"]
MODEL = HELPERS["MODEL"]
OUTER_TIMEOUT = HELPERS["OUTER_TIMEOUT"]
StallServer = HELPERS["StallServer"]
StallHandler = HELPERS["StallHandler"]
require = HELPERS["require"]
make_home = HELPERS["make_home"]
child_environment = HELPERS["child_environment"]
start_child = HELPERS["start_child"]
terminate_reap = HELPERS["terminate_reap"]
collect_on_failure = HELPERS["collect_on_failure"]
recv_frame = HELPERS["recv_frame"]

INITIAL_PROMPT = "INITIAL-0c5e report the first turn plainly."
STEER_TEXTS = (
    "STEER-ALPHA-42d1 weave the alpha steering token into the reply.",
    "STEER-BRAVO-93f7 weave the bravo steering token into the reply.",
)
FIRST_TEXT = "first turn model output"
SECOND_TEXT = "second turn model output"

POLL_SLICE = 0.25
PHASE_BUDGET = 20.0
STEER_BUDGET = 20.0
GATE_TIMEOUT = 40.0
STEER_STATUSES = ("queued", "applied", "rejected")


def build_sse_success(text: str) -> bytes:
    """One completed OpenAI-responses SSE turn carrying exactly ``text``."""
    delta = {
        "type": "response.output_text.delta", "item_id": "msg_test",
        "output_index": 0, "content_index": 0, "delta": text,
    }
    completed = {
        "type": "response.completed",
        "response": {
            "id": "resp_test", "object": "response",
            "status": "completed",
            "output": [{
                "id": "msg_test", "type": "message",
                "role": "assistant", "status": "completed",
                "content": [{"type": "output_text", "text": text}],
            }],
            "usage": {"input_tokens": 8, "output_tokens": 3,
                      "total_tokens": 11},
        },
    }
    return (
        f"event: response.output_text.delta\ndata: {json.dumps(delta)}\n\n"
        f"event: response.completed\ndata: {json.dumps(completed)}\n\n"
    ).encode()


class SteeringHandler(StallHandler):
    """Records model request bodies and gates the first SSE success."""

    def do_POST(self):
        length = int(self.headers.get("Content-Length", "0"))
        body = self.rfile.read(length).decode("utf-8", "replace")
        with self.server.lock:
            self.server.request_count += 1
            index = self.server.request_count
            self.server.bodies.append(body)
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.send_header("Cache-Control", "no-cache")
        self.send_header("Connection", "close")
        self.end_headers()
        self.wfile.flush()
        if index == 1:
            # Hold the first model response until the test has observed steer
            # intake; the outer gate deadline keeps failure paths bounded.
            gate_deadline = time.monotonic() + GATE_TIMEOUT
            while (not self.server.gate.is_set()
                   and time.monotonic() < gate_deadline):
                self.server.gate.wait(0.1)
        text = self.server.response_texts.get(index, f"model response {index}")
        try:
            self.wfile.write(build_sse_success(text))
            self.wfile.flush()
        except OSError:
            pass

    def log_message(self, *_args):
        pass


class SteeringServer(StallServer):
    """The reused stall fixture with body capture and a first-response gate."""

    def __init__(self, address):
        super().__init__(address)
        self.RequestHandlerClass = SteeringHandler
        self.bodies: list[str] = []
        self.gate = threading.Event()
        self.response_texts = {1: FIRST_TEXT, 2: SECOND_TEXT}


def send_command(conn: socket.socket, agent_id: str, request_id: str,
                 command: str, payload: dict) -> None:
    frame = {
        "protocol": "coyote-agent-rpc",
        "version": 2,
        "type": "command",
        "agentId": agent_id,
        "requestId": request_id,
        "command": command,
        "payload": payload,
    }
    conn.sendall((json.dumps(frame) + "\n").encode("utf-8"))


def try_recv(conn: socket.socket, buffer: bytearray, deadline: float):
    """recv_frame wrapper returning None on a poll slice timeout.

    The reused recv_frame signals its own deadline as an AssertionError with a
    fixed message while socket recv timeouts surface as TimeoutError; a slice
    timeout must not abort the pump, but every other assertion must.
    """
    try:
        return recv_frame(conn, buffer, deadline)
    except TimeoutError:
        return None
    except AssertionError as exc:
        if "expired awaiting newline frame" in str(exc):
            return None
        raise


def run_steering(binary: Path, home: Path, base_url: str,
                 server: SteeringServer, temp: Path) -> None:
    steers = [
        (f"steer-{os.getpid()}-a", STEER_TEXTS[0]),
        (f"steer-{os.getpid()}-b", STEER_TEXTS[1]),
    ]
    require(len({rid for rid, _ in steers}) == len(steers)
            and len({text for _, text in steers}) == len(steers),
            "steer fixtures must use unique request ids and distinct texts")

    endpoint = temp / "agent-steering.sock"
    listener = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    listener.bind(str(endpoint))
    listener.listen(1)
    listener.settimeout(OUTER_TIMEOUT)
    env = child_environment(home, base_url, rpc=True)
    env["COYOTE_RPC_ENDPOINT"] = str(endpoint)
    parent_id = env["COYOTE_RUNTIME_AGENT_ID"]
    child = start_child(
        binary,
        ["--subagent", "--no-tools", "--model", MODEL, "--prompt",
         INITIAL_PROMPT],
        env,
    )
    runtime_id = f"subagent-{child.pid}"
    deadline = time.monotonic() + OUTER_TIMEOUT
    conn = None
    buffer = bytearray()
    frames: list[dict] = []
    last_sequence = 0
    terminal_frames: list[dict] = []
    request_starts: list[tuple] = []
    steer_results: dict[str, list[str]] = {rid: [] for rid, _ in steers}

    try:
        left = deadline - time.monotonic()
        require(left > 0, "steering outer deadline expired awaiting connect")
        listener.settimeout(left)
        conn, _ = listener.accept()

        def handle(frame) -> None:
            nonlocal last_sequence
            require(isinstance(frame, dict),
                    f"non-object RPC frame: {frame!r}")
            require(frame.get("protocol") == "coyote-agent-rpc"
                    and frame.get("version") == 2,
                    f"invalid RPC frame envelope: {frame!r}")
            if frame.get("agentId") is not None:
                require(frame.get("agentId") == runtime_id,
                        f"RPC frame used wrong runtime identity, "
                        f"expected {runtime_id!r}: {frame!r}")
            frames.append(frame)
            kind = frame.get("type")
            if kind == "event":
                seq = frame.get("sequence")
                require(isinstance(seq, int) and not isinstance(seq, bool)
                        and seq > last_sequence,
                        f"RPC event sequence is not strictly increasing: "
                        f"{frame!r}")
                last_sequence = seq
                event = frame.get("event")
                payload = frame.get("payload")
                require(isinstance(payload, dict),
                        f"RPC event payload must be an object: {frame!r}")
                if event == "steerResult":
                    require(set(payload) <= {"requestId", "status", "reason"}
                            and "requestId" in payload and "status" in payload,
                            f"steerResult payload must be {{requestId,status}}"
                            f" with optional reason: {frame!r}")
                    rid = payload.get("requestId")
                    status = payload.get("status")
                    require(rid in steer_results,
                            f"steerResult for unknown requestId: {frame!r}")
                    require(status in STEER_STATUSES,
                            f"steerResult status outside planned domain "
                            f"{STEER_STATUSES}: {frame!r}")
                    require(status != "rejected",
                            f"steer command {rid} was rejected "
                            f"(reason={payload.get('reason')!r}): {frame!r}")
                    steer_results[rid].append(status)
                elif event == "requestStart":
                    require(set(payload) <= {"text", "kind"}
                            and payload.get("kind") in ("prompt", "steer")
                            and isinstance(payload.get("text"), str),
                            f"requestStart payload must be "
                            f"{{kind,text}}: {frame!r}")
                    request_starts.append((payload.get("kind"),
                                           payload.get("text")))
            elif kind == "terminal":
                terminal_frames.append(frame)

        def pump(predicate, label: str, budget: float) -> None:
            end = min(deadline, time.monotonic() + budget)
            while not predicate():
                left = end - time.monotonic()
                require(left > 0, f"timed out waiting for {label}")
                frame = try_recv(conn, buffer,
                                 time.monotonic() + min(POLL_SLICE, left))
                if frame is not None:
                    handle(frame)

        pump(lambda: frames, "RPC handshake frame", PHASE_BUDGET)
        handshake = frames[0]
        require(handshake.get("type") == "handshake"
                and handshake.get("agentId") == runtime_id
                and handshake.get("parentAgentId") == parent_id
                and isinstance(handshake.get("label"), str)
                and len(handshake["label"]) > 0,
                f"unexpected RPC handshake; expected agentId={runtime_id!r}, "
                f"parentAgentId={parent_id!r}: {handshake!r}")

        # Gate point: the first model request must be on the wire before any
        # steering is injected.
        pump(lambda: len(server.bodies) >= 1, "first model request",
             PHASE_BUDGET)
        for rid, text in steers:
            send_command(conn, runtime_id, rid, "steer", {"text": text})
        pump(lambda: all(steer_results[rid] for rid, _ in steers),
             "steerResult events for both steer commands", STEER_BUDGET)
        server.gate.set()
        pump(lambda: terminal_frames, "terminal RPC frame", PHASE_BUDGET)

        require(len(terminal_frames) == 1,
                f"expected exactly one terminal frame: {terminal_frames!r}")
        terminal = terminal_frames[0]
        require(terminal.get("agentId") == runtime_id
                and terminal.get("status") == "completed",
                f"expected completed terminal frame for {runtime_id}: "
                f"{terminal!r}")
        require(terminal.get("lastSequence") == last_sequence,
                f"terminal lastSequence does not match final event sequence "
                f"{last_sequence}: {terminal!r}")

        # The terminal frame must be the final wire record; drain to EOF.
        while True:
            if b"\n" not in buffer:
                left = deadline - time.monotonic()
                require(left > 0,
                        "steering outer deadline expired awaiting socket EOF")
                conn.settimeout(left)
                data = conn.recv(4096)
                if not data:
                    require(not buffer,
                            f"incomplete trailing RPC frame at EOF: "
                            f"{bytes(buffer)!r}")
                    break
                buffer.extend(data)
            trailing = recv_frame(conn, buffer, deadline)
            raise AssertionError(
                f"RPC frame emitted after terminal frame: {trailing!r}")

        prompt_starts = [text for kind, text in request_starts
                         if kind == "prompt"]
        steer_starts = [text for kind, text in request_starts
                        if kind == "steer"]
        require(prompt_starts == [INITIAL_PROMPT],
                f"expected exactly one prompt requestStart with the initial "
                f"prompt: {request_starts!r}")
        require(steer_starts == [text for _, text in steers],
                f"applied steers must emit requestStart kind=steer with exact "
                f"text in injection order: {request_starts!r}")

        with server.lock:
            bodies = list(server.bodies)
        require(len(bodies) == 2,
                f"expected exactly two model requests (steer continuation is "
                f"the next request): {len(bodies)}")
        require(INITIAL_PROMPT in bodies[0],
                f"first model request lacks the initial prompt: {bodies[0]!r}")
        for _, text in steers:
            require(text not in bodies[0],
                    f"steering text leaked into the in-flight model request: "
                    f"{text!r}")
        second = bodies[1]
        require(INITIAL_PROMPT in second,
                f"next model request lacks the initial prompt: {second!r}")
        pos = second.find(steers[0][1])
        pos_next = second.find(steers[1][1])
        require(pos >= 0 and pos_next > pos,
                f"next model request must carry both steer texts in "
                f"injection order: {second!r}")

        left = deadline - time.monotonic()
        require(left > 0, "steering outer deadline expired before child exit")
        stdout, stderr = child.communicate(timeout=left)
        require(child.returncode == 0,
                f"steering child should cleanly exit 0, got "
                f"{child.returncode}; stderr={stderr!r}")
        lines = [line for line in stdout.splitlines() if line.strip()]
        require(len(lines) == 2,
                f"expected exactly two stdout JSON records, got {len(lines)}; "
                f"stdout={stdout!r}; stderr={stderr!r}")
        session = json.loads(lines[0])
        require(isinstance(session, dict)
                and session.get("type") == "session"
                and set(session) == {"type", "session_id", "session_path"},
                f"first record must be the session identity object: "
                f"{session!r}; stderr={stderr!r}")
        require(isinstance(session.get("session_id"), str)
                and len(session["session_id"]) == 36,
                f"session record lacks a 36-character session_id: "
                f"{session!r}; stderr={stderr!r}")
        session_path = session.get("session_path")
        require(isinstance(session_path, str)
                and os.path.isabs(session_path),
                f"session record must carry an absolute session_path after "
                f"the steered turn: {session!r}; stderr={stderr!r}")
        require(os.path.isfile(session_path),
                f"reported session_path does not exist: {session_path!r}")
        require(os.path.realpath(session_path).startswith(
                    os.path.realpath(str(home)) + os.sep),
                f"session_path must live under the child HOME {home}: "
                f"{session_path!r}")
        with open(session_path, encoding="utf-8") as handle:
            header = json.loads(handle.readline())
        require(header.get("type") == "session"
                and header.get("id") == session["session_id"],
                f"session header id/type must match the reported session "
                f"record: header={header!r}; record={session!r}")
        result = json.loads(lines[1])
        require(isinstance(result.get("output"), str)
                and SECOND_TEXT in result["output"]
                and "error" not in result,
                f"second record must carry the steered turn output: "
                f"{result!r}; stderr={stderr!r}")
    except (AssertionError, json.JSONDecodeError, OSError, TypeError,
            KeyError, ValueError, subprocess.SubprocessError) as exc:
        summary = collect_on_failure(child, str(exc))
        raise AssertionError(
            f"{summary}; rpc_frames={frames!r}; steer_results={steer_results!r}; "
            f"model_bodies={server.bodies!r}"
        ) from exc
    finally:
        server.gate.set()
        if conn is not None:
            conn.close()
        listener.close()
        terminate_reap(child)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--binary", type=Path, default=DEFAULT_BINARY,
                        help=f"repository coyote executable (default: {DEFAULT_BINARY})")
    args = parser.parse_args()
    binary = args.binary.resolve()
    if not binary.is_file() or not os.access(binary, os.X_OK):
        print(f"FAIL: executable coyote binary not found: {binary}",
              file=sys.stderr)
        return 2
    try:
        with tempfile.TemporaryDirectory(prefix="coyote-steering-") as scratch:
            temp = Path(scratch)
            home = temp / "home"
            # Zero disables the low-speed deadline so the gated first response
            # cannot time out mid-hold; all test waits are bounded elsewhere.
            make_home(home, 0)
            server = SteeringServer(("127.0.0.1", 0))
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            base_url = f"http://127.0.0.1:{server.server_port}/api/v1"
            try:
                run_steering(binary, home, base_url, server, temp)
                with server.lock:
                    request_total = len(server.bodies)
                print("PASS: subagent steering intake, steerResult wire, and "
                      f"gated next-request injection; {request_total} model "
                      "requests; offline fixture only")
            finally:
                server.gate.set()
                server.shutdown()
                server.server_close()
                thread.join(timeout=2)
        return 0
    except (AssertionError, OSError, TypeError, KeyError, ValueError,
            subprocess.SubprocessError, TimeoutError) as exc:
        print(f"FAIL: subagent steering: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
