"""Run the no-GUI RPC test against synthetic local servers only."""
import gzip
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import os
from pathlib import Path
import subprocess
import sys
import tempfile
from threading import Thread
import time


class Mock(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def do_POST(self):
        data = json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        if self.headers.get('X-Transmission-Session-Id') != 'fixture':
            self.send_response(409)
            self.send_header('X-Transmission-Session-Id', 'fixture')
            self.end_headers()
            return
        method = data['method']
        args = data.get('arguments', {})
        result = 'success'
        if method == 'session-get':
            response = {'rpc-version': self.server.version, 'download-dir': '/synthetic'}
        elif method == 'free-space':
            response = {'size-bytes': 10000000}
        elif method == 'torrent-set':
            number = args['counter']
            assert args['ids'] == [7, 845]
            self.server.order.append(number)
            if number == 6:
                (self.server.home / 'command-6').touch()
            if number in (1, 6):
                time.sleep(.35)
            if number == 2:
                result = 'synthetic failure'
            if number == 4:
                self.send_response(503)
                self.send_header('Content-Length', '4')
                self.end_headers()
                self.wfile.write(b'busy')
                return
            response = {'counter': number}
        elif method == 'torrent-get':
            fields = args['fields']
            table = self.server.version >= 16
            assert table == (args.get('format') == 'table')
            if 'peers' not in fields:
                assert fields.count('downloadDir') == 1
            if 'ids' not in args:
                assert fields.count('labels') == int(table)
                self.server.list_count += 1
            else:
                self.server.details.extend(args['ids'])
                if 'files' in fields and (args['ids'] in ([1], [3]) or
                                          self.server.details.count(4) == 1 and args['ids'] == [4]):
                    (self.server.home / f"files-{args['ids'][0]}").touch()
                    time.sleep(.3)
            folder = 'a' if self.server.list_count == 1 else 'b'
            rows = [fields] if table else []
            for index in args.get('ids', range(1, 846)):
                row = dict.fromkeys(fields, 0)
                row.update(id=index, name=f'Synthetic {index}', errorString='',
                           announceResponse='', trackerStats=[], files=[], wanted=[], peers=[], labels=[],
                           priorities=[], downloadDir='/synthetic/' + folder)
                rows.append([row[k] for k in fields] if table else row)
            response = {'torrents': rows}
        else:
            raise AssertionError(method)
        payload = json.dumps({'result': result, 'arguments': response}).encode()
        compressed = self.server.list_count % 2 == 1
        if compressed:
            payload = gzip.compress(payload)
        try:
            self.send_response(200)
            if compressed:
                self.send_header('Content-Encoding', 'gzip')
            self.send_header('Content-Length', str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)
        except (BrokenPipeError, ConnectionResetError):
            pass  # Deliberate disconnect during command 6.


def run(binary, version):
    with ThreadingHTTPServer(('127.0.0.1', 0), Mock) as server, tempfile.TemporaryDirectory() as home:
        server.home = Path(home)
        server.version = version
        server.list_count = 0
        server.order = []
        server.details = []
        worker = Thread(target=server.serve_forever, daemon=True)
        worker.start()
        try:
            subprocess.run([binary, str(server.server_port), str(version)], check=True,
                           cwd=home, timeout=25,
                           env=dict(HOME=home, CFFIXED_USER_HOME=home, TMPDIR=home, PATH=os.defpath))
            assert server.order == [1, 2, 3, 4, 5, 6], server.order
            assert server.details == [1, 2, 3, 3, 4, 4], server.details
        finally:
            server.shutdown()
            worker.join()


if __name__ == '__main__':
    for rpc_version in (15, 17):
        run(Path(sys.argv[1]).resolve(), rpc_version)
