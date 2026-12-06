#!/usr/bin/env python3
"""Offline regression for subagent thinking-level resolution and wire effect.

Runs the real ``bin/coyote --subagent --frontend plain --no-tools`` lifecycle
against a loopback OpenRouter/Responses fixture.  Each case uses an isolated
temporary HOME whose ``settings.json`` supplies saved defaults, and the child
environment supplies any inherited coordinator or explicit subagent override.
The test then checks all three observable outcomes:

* the outbound model request carries ``reasoning.effort`` for a non-Off level
  and omits ``reasoning`` entirely for Off;
* the new session header records the resolved ``thinkingLevel``;
* the process exits cleanly with one stdout JSON object and a session id.

Resolution contract under test:
``COYOTE_SUBAGENT_THINKING_LEVEL`` > ``defaultSubagentThinkingLevel`` >
inherited ``COYOTE_THINKING_LEVEL`` > ``defaultThinkingLevel`` > Off.
An ordinary default does not replace an inherited coordinator level.

The fixture is loopback-only, uses the repository model catalogue fixture, and
never reads or writes the caller's real ``~/.coyote`` settings.  Timeouts are
wall-clock bounds on a deterministic single-turn success response.
"""

from __future__ import annotations

import argparse
import json
import os
import runpy
import subprocess
import sys
import tempfile
import threading
from dataclasses import dataclass
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

HELPERS = runpy.run_path(
    str(Path(__file__).resolve().parent / "check-http-timeout-lifecycle.py"))

ROOT = HELPERS["ROOT"]
DEFAULT_BINARY = HELPERS["DEFAULT_BINARY"]
MODEL = HELPERS["MODEL"]
OUTER_TIMEOUT = HELPERS["OUTER_TIMEOUT"]
require = HELPERS["require"]
make_home = HELPERS["make_home"]
child_environment = HELPERS["child_environment"]
start_child = HELPERS["start_child"]
terminate_reap = HELPERS["terminate_reap"]
collect_on_failure = HELPERS["collect_on_failure"]

PROMPT = "THINKING-PROBE-4e1a report one short turn."
REPLY_TEXT = "thinking probe response"


@dataclass(frozen=True)
class Case:
    name: str
    settings: dict[str, str]
    env: dict[str, str]
    expected_level: str
    expected_effort: str | None


CASES = (
    # Explicit Off must beat a saved subagent default.
    Case(
        name="explicit-off-beats-saved",
        settings={"defaultThinkingLevel": "high",
                  "defaultSubagentThinkingLevel": "high"},
        env={"COYOTE_SUBAGENT_THINKING_LEVEL": "off"},
        expected_level="off",
        expected_effort=None,
    ),
    # A provided effort must beat a saved subagent default.
    Case(
        name="provided-effort-beats-saved",
        settings={"defaultThinkingLevel": "medium",
                  "defaultSubagentThinkingLevel": "low"},
        env={"COYOTE_SUBAGENT_THINKING_LEVEL": "xhigh"},
        expected_level="xhigh",
        expected_effort="xhigh",
    ),
    # A saved subagent default must beat the inherited coordinator level.
    Case(
        name="saved-subagent-beats-coordinator",
        settings={"defaultThinkingLevel": "medium",
                  "defaultSubagentThinkingLevel": "high"},
        env={"COYOTE_THINKING_LEVEL": "low"},
        expected_level="high",
        expected_effort="high",
    ),
    # With no subagent overrides, inherit the coordinator.  The ordinary
    # defaultThinkingLevel must not seed the subagent.
    Case(
        name="coordinator-fallback",
        settings={"defaultThinkingLevel": "high"},
        env={"COYOTE_THINKING_LEVEL": "medium"},
        expected_level="medium",
        expected_effort="medium",
    ),
)


def stale_binary_note(binary: Path) -> str:
    """Return a diagnostic when the executable predates this feature.

    The note is advisory: the behavioural cases below remain the authority.
    It helps distinguish an old development build from a test-harness fault,
    which matters because this regression is meant to run after a rebuild.
    """
    try:
        blob = binary.read_bytes()
    except OSError:
        return ""
    if (b"COYOTE_SUBAGENT_THINKING_LEVEL" in blob
            and b"defaultSubagentThinkingLevel" in blob):
        return ""
    return ("NOTE: the selected binary does not embed the subagent thinking "
            "settings/env keys; it appears to predate the feature and the "
            "precedence cases will fail until a development build is made.")


def build_sse_success(text: str) -> bytes:
    """One completed OpenAI Responses SSE turn carrying exactly ``text``."""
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


class ThinkingHandler(BaseHTTPRequestHandler):
    """Records the provider request body and returns one successful SSE turn."""

    protocol_version = "HTTP/1.1"

    def do_POST(self):
        length = int(self.headers.get("Content-Length", "0"))
        body = self.rfile.read(length).decode("utf-8", "replace")
        with self.server.lock:
            self.server.bodies.append(body)
            self.server.request_count += 1
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.send_header("Cache-Control", "no-cache")
        self.send_header("Connection", "close")
        self.end_headers()
        try:
            self.wfile.write(build_sse_success(REPLY_TEXT))
            self.wfile.flush()
        except OSError:
            pass

    def log_message(self, *_args):
        pass


class ThinkingServer(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True

    def __init__(self, address):
        super().__init__(address, ThinkingHandler)
        self.request_count = 0
        self.lock = threading.Lock()
        self.bodies: list[str] = []


def configure_settings(home: Path, overrides: dict[str, str]) -> None:
    path = home / ".coyote" / "settings.json"
    data = json.loads(path.read_text(encoding="utf-8"))
    data.update(overrides)
    path.write_text(json.dumps(data), encoding="utf-8")


def check_request(body: str, case: Case) -> None:
    try:
        request = json.loads(body)
    except json.JSONDecodeError as exc:
        raise AssertionError(
            f"{case.name}: provider request is not JSON: {body!r}") from exc
    reasoning = request.get("reasoning")
    if case.expected_effort is None:
        require("reasoning" not in request,
                f"{case.name}: Off must omit reasoning, got {reasoning!r}")
    else:
        require(reasoning == {"effort": case.expected_effort},
                f"{case.name}: expected reasoning.effort="
                f"{case.expected_effort!r}, got {reasoning!r}")


def check_session_header(home: Path, session_id: str, case: Case) -> None:
    matches = list(home.glob(f".coyote/sessions/*/{session_id}.jsonl"))
    require(len(matches) == 1,
            f"{case.name}: expected one session file for {session_id}, "
            f"found {[str(p) for p in matches]}")
    first = matches[0].read_text(encoding="utf-8").splitlines()[0]
    header = json.loads(first)
    require(header.get("type") == "session"
            and header.get("id") == session_id,
            f"{case.name}: malformed session header: {header!r}")
    require(header.get("thinkingLevel") == case.expected_level,
            f"{case.name}: session header thinkingLevel should be "
            f"{case.expected_level!r}, got {header.get('thinkingLevel')!r}")


def run_case(binary: Path, home: Path, base_url: str, server: ThinkingServer,
             case: Case) -> None:
    configure_settings(home, case.settings)
    env = child_environment(home, base_url, rpc=False)
    env["COYOTE_FRONTEND"] = "plain"
    env.pop("DISPLAY", None)
    env.pop("WAYLAND_DISPLAY", None)
    env.update(case.env)

    with server.lock:
        before_requests = server.request_count
        before_bodies = len(server.bodies)

    child = start_child(
        binary,
        ["--subagent", "--frontend", "plain", "--no-tools",
         "--model", MODEL, "--prompt", PROMPT],
        env,
    )
    try:
        stdout, stderr = child.communicate(timeout=OUTER_TIMEOUT)
        require(child.returncode == 0,
                f"{case.name}: subagent exited {child.returncode}; "
                f"stderr={stderr!r}")
        lines = [line for line in stdout.splitlines() if line.strip()]
        require(len(lines) == 1,
                f"{case.name}: expected one stdout JSON object, "
                f"got {len(lines)}; stdout={stdout!r}; stderr={stderr!r}")
        result = json.loads(lines[0])
        require(isinstance(result.get("output"), str)
                and REPLY_TEXT in result["output"]
                and "error" not in result,
                f"{case.name}: unexpected final JSON: {result!r}; "
                f"stderr={stderr!r}")
        session_id = result.get("session_id")
        require(isinstance(session_id, str) and len(session_id) == 36,
                f"{case.name}: final JSON lacks session_id: {result!r}; "
                f"stderr={stderr!r}")

        with server.lock:
            request_count = server.request_count - before_requests
            bodies = server.bodies[before_bodies:]
        require(request_count == 1,
                f"{case.name}: expected exactly one provider request, "
                f"saw {request_count}")
        require(len(bodies) == 1,
                f"{case.name}: expected one captured request body, "
                f"saw {len(bodies)}")
        check_request(bodies[0], case)
        check_session_header(home, session_id, case)
    except (AssertionError, json.JSONDecodeError, OSError, TypeError,
            KeyError, ValueError, subprocess.SubprocessError) as exc:
        raise collect_on_failure(child, str(exc)) from exc
    finally:
        terminate_reap(child)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--binary", type=Path, default=DEFAULT_BINARY,
                        help="repository coyote executable "
                             f"(default: {DEFAULT_BINARY})")
    args = parser.parse_args()
    binary = args.binary.resolve()
    if not binary.is_file() or not os.access(binary, os.X_OK):
        print(f"FAIL: executable coyote binary not found: {binary}",
              file=sys.stderr)
        return 2
    note = stale_binary_note(binary)
    if note:
        print(note, file=sys.stderr)
    try:
        with tempfile.TemporaryDirectory(prefix="coyote-thinking-") as scratch:
            temp = Path(scratch)
            server = ThinkingServer(("127.0.0.1", 0))
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            base_url = f"http://127.0.0.1:{server.server_port}/api/v1"
            try:
                for case in CASES:
                    home = temp / case.name / "home"
                    make_home(home, 0)
                    run_case(binary, home, base_url, server, case)
                total = server.request_count
                print("PASS: subagent thinking precedence, request reasoning "
                      f"effect, and session metadata; {len(CASES)} cases, "
                      f"{total} local provider requests; offline fixture only")
            finally:
                server.shutdown()
                server.server_close()
                thread.join(timeout=2)
        return 0
    except (AssertionError, OSError, TypeError, KeyError, ValueError,
            subprocess.SubprocessError, TimeoutError) as exc:
        print(f"FAIL: subagent thinking: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
