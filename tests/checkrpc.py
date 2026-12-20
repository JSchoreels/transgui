"""Run with python3 tests/checkrpc.py /path/to/checkrpc. All requests use loopback."""
import gzip
import json
from pathlib import Path
import select
import socket
import socketserver
import struct
import subprocess
import sys
import tempfile
import threading
import time

BINARY = Path(sys.argv[1]).resolve()
READS = ('session-get', 'torrent-get', 'session-stats', 'free-space')
COMMANDS = ('torrent-add', 'torrent-remove', 'torrent-set', 'session-set',
            'torrent-start', 'torrent-rename-path', 'queue-move-up', 'mock-unknown')
OK = b'{"result":"success","arguments":{}}'


def run(method, case):
    connections, attempts, executions, errors, probes = [], [], [], [], []
    ready, closed = threading.Event(), threading.Event()

    class Server(socketserver.ThreadingTCPServer):
        daemon_threads = True

        def shutdown_request(self, request):
            if case == 'race' and not closed.is_set():
                request.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack('ii', 1, 0))
                request.close()
                closed.set()
            else:
                super().shutdown_request(request)

    class Handler(socketserver.StreamRequestHandler):
        def reply(self, body=OK, code=b'200 OK', headers=b'', cut=False):
            header = (b'HTTP/1.1 ' + code + b'\r\n' + headers +
                      b'Content-Length: %d\r\n\r\n' % len(body))
            self.wfile.write(header + (body[:8] if cut else body))

        def handle(self):
            connections.append(1)
            conn = len(connections)
            self.connection.settimeout(6)
            try:
                while True:
                    line = self.rfile.readline()
                    if not line:
                        return
                    assert line.startswith(b'POST /') and line.endswith(b' HTTP/1.1\r\n')
                    headers = {}
                    while True:
                        raw = self.rfile.readline()
                        if raw == b'\r\n':
                            break
                        key, val = raw.strip().split(b':', 1)
                        headers[key.lower()] = val.strip()
                    size = int(headers[b'content-length'])
                    assert headers[b'connection'] == b'keep-alive'
                    if size > 65536:
                        assert case == 'upload'
                        attempts.append(conn)
                        self.rfile.read(1024)
                        return
                    msg = json.loads(self.rfile.read(size))
                    if msg['tag'] != 2:
                        probes.append((msg['tag'], conn))
                        self.reply(headers=b'Connection: close\r\n' if case == 'close' else b'')
                        if case == 'close':
                            return
                        if msg['tag'] == 1 and case == 'race':
                            assert ready.wait(4)
                            return
                        continue

                    assert msg['method'] == method
                    attempts.append(conn)
                    n = len(attempts)
                    if (case in ('challenge', 'challenge-drop', 'same-token') and n == 1 or
                            case == 'budget' and n == 2 or case == 'same-token' and n == 2):
                        self.reply(b'', b'409 Conflict', b'X-Transmission-Session-Id: test\r\n')
                        continue
                    if case == 'bad409':
                        self.reply(b'', b'409 Conflict', b'X-Other: X-Transmission-Session-Id: test\r\n')
                        continue
                    if case == 'redirect' and n == 1:
                        self.reply(b'', b'301 Moved', b'Location: /mock/web/\r\n')
                        continue
                    if case.startswith('challenge') or case == 'budget' and n > 2:
                        assert headers.get(b'x-transmission-session-id') == b'test'
                    if case == 'http':
                        self.reply(b'failed', b'503 Unavailable')
                        continue
                    if case == 'rpc':
                        self.reply(b'{"result":"failed"}')
                        continue
                    # Each accepted call counts, without deduplication by tag or method.
                    executions.append(conn)
                    if case in ('persistent', 'budget') or case == 'drop' and n == 1:
                        return
                    if case == 'challenge-drop' and n == 2:
                        return
                    if case == 'cut' and n == 1:
                        self.reply(cut=True)
                        return
                    if case == 'timeout':
                        time.sleep(.35)
                        return
                    if case == 'disconnect':
                        return
                    if case == 'gzip':
                        self.reply(gzip.compress(OK), headers=b'Content-Encoding: gzip\r\n')
                    else:
                        self.reply()
            except (BrokenPipeError, ConnectionResetError):
                return
            except Exception as exc:
                errors.append(repr(exc))

    with tempfile.TemporaryDirectory() as home, Server(('127.0.0.1', 0), Handler) as srv:
        srv_thread = threading.Thread(target=srv.serve_forever, args=(.005,), daemon=True)
        srv_thread.start()
        env = dict(HOME=home, TMPDIR=home, CFFIXED_USER_HOME=home, PATH='/usr/bin:/bin')
        p = subprocess.Popen([BINARY, str(srv.server_address[1]), method, case],
                             cwd=home, env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                             stderr=subprocess.PIPE, text=True, bufsize=1)
        try:
            if case == 'race':
                assert select.select([p.stdout], [], [], 5)[0]
                first = p.stdout.readline()
                assert p.stdout.readline().strip() == 'ready', first
                ready.set()
                assert closed.wait(4)
                time.sleep(.025)
                out, err = p.communicate('\n', timeout=6)
                out = first + out
            else:
                out, err = p.communicate(timeout=6)
        finally:
            ready.set()
            if p.poll() is None:
                p.kill()
                p.wait()
            srv.shutdown()
        assert p.returncode == 0 and not errors, (p.returncode, errors, err[-300:])
        rows = [list(map(int, row.split())) for row in out.splitlines()]
        assert rows[0] == [1, 1, 0, 0, 30000, 0] and rows[2] == [3, 1, 0, 0, 30000, 0], rows
        _, success, error, uncertain, timeout, pipe = rows[1]
        read = method in READS
        expect_ok = case in ('ok', 'close', 'challenge', 'gzip') or (
            read and case in ('race', 'drop', 'cut', 'challenge-drop', 'redirect'))
        assert success == expect_ok and error != success and timeout == 30000, rows
        transport = ('race', 'upload', 'drop', 'cut', 'persistent', 'timeout', 'challenge-drop')
        assert uncertain == (not read and case in transport), rows
        if case == 'race' and not read:
            assert pipe, rows
        expected = 1
        if case in ('race', 'upload', 'http', 'rpc', 'bad409', 'same-token', 'redirect'):
            expected = int(read and case in ('race', 'redirect'))
        if read and case in ('drop', 'cut', 'persistent', 'challenge-drop', 'budget'):
            expected = 2
        assert len(executions) == expected, executions
        rejected = {'challenge': 1, 'challenge-drop': 1, 'same-token': 2, 'bad409': 1,
                    'redirect': 1, 'upload': 1, 'http': 1, 'rpc': 1, 'budget': 1}
        assert len(attempts) == expected + rejected.get(case, 0), attempts
        if len(executions) == 2:
            assert executions == [1, 2], executions
        if case in transport or case in ('budget', 'disconnect', 'close'):
            assert probes[-1][1] > 1, probes
        if case == 'ok':
            assert len(connections) == 1
        return len(attempts), len(executions)


if __name__ == '__main__':
    total = 0
    for method in READS + COMMANDS:
        cases = ['ok', 'race', 'drop', 'cut', 'challenge', 'challenge-drop', 'same-token',
                 'bad409', 'redirect', 'http', 'rpc', 'timeout', 'close', 'gzip']
        if method in READS:
            cases += ['persistent', 'budget', 'disconnect']
        else:
            cases += ['upload']
        for case in cases:
            try:
                received, executed = run(method, case)
            except Exception:
                print('FAIL', method, case, flush=True)
                raise
            print('PASS', method, case, received, executed, flush=True)
            total += 1
    print('PASS total', total)
