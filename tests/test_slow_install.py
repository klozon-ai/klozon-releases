"""Exercise the POSIX installer with real curl, tar and loopback HTTP only."""
import hashlib
import io
import os
from pathlib import Path
import platform
import subprocess
import tarfile
import tempfile
import threading
import time
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


SCRIPT = Path(__file__).resolve().parents[1] / "install.sh"
ARCH = {"x86_64": "amd64", "aarch64": "arm64"}.get(platform.machine(), platform.machine())
ASSET = f"klz-{platform.system().lower()}-{ARCH}"
TAG = "v1.3.4"
ARCHIVE = f"{ASSET}-{TAG}.tar.gz"


def sha(data):
    return hashlib.sha256(data).hexdigest()


def package(binary):
    buffer = io.BytesIO()
    with tarfile.open(fileobj=buffer, mode="w:gz") as tar:
        member = tarfile.TarInfo("klz")
        member.size = len(binary)
        tar.addfile(member, io.BytesIO(binary))
    return buffer.getvalue()


@unittest.skipUnless(platform.system() in ("Linux", "Darwin"), "POSIX installer")
class SlowInstall(unittest.TestCase):
    def run_case(self, mode, success):
        binary = b"""#!/bin/sh
echo '{"data":{"version": "v1.3.4"}}'
exit 0
""" + os.urandom(360000)
        archive = package(binary)
        sums = f"{sha(binary)}  {ASSET}\n"
        if mode != "raw":
            sums += f"{sha(archive)}  {ARCHIVE}\n"
        if mode == "bad-executable":
            sums = sums.replace(sha(binary), "0" * 64)
        if mode == "bad-archive":
            sums = sums.replace(sha(archive), "0" * 64)
        requests = []
        metadata = []

        class Handler(BaseHTTPRequestHandler):
            def log_message(self, *args):
                pass

            def do_HEAD(self):
                if self.path.endswith("/releases/latest"):
                    self.send_response(302)
                    self.send_header("Location", "/#landing" if mode == "mirror-api" else "/releases/tag/" + TAG)
                else:
                    self.send_response(200)
                self.end_headers()

            def do_GET(self):
                name = self.path.split("/")[-1]
                requested = self.headers.get("Range")
                if mode == "mirror-api" and self.path == "/https://api.github.com/repos/klozon-ai/klozon-releases/releases/latest":
                    data = b'{"tag_name":"v1.3.4"}'
                elif name == "checksums.txt":
                    metadata.append(name)
                    if mode == "metadata" and len(metadata) == 1:
                        self.close_connection = True
                        return
                    data = sums.encode()
                elif name in (ASSET, ARCHIVE):
                    requests.append((name, requested))
                    if mode == "busy" and len(requests) == 1:
                        self.send_error(503)
                        return
                    data = binary if name == ASSET else archive
                else:
                    self.send_error(404)
                    return
                offset = 0
                if mode == "resume" and requested:
                    offset = int(requested[6:-1])
                self.send_response(206 if offset else 200)
                if offset:
                    self.send_header("Content-Range", f"bytes {offset}-{len(data)-1}/{len(data)}")
                self.send_header("Content-Length", str(len(data)-offset))
                self.end_headers()
                try:
                    if name == ARCHIVE and mode in ("resume", "ignore-range") and len(requests) == 1:
                        self.wfile.write(data[:64000])
                        return
                    if name == ARCHIVE and mode in ("slow", "deadline"):
                        # Below the old 50 KiB/s threshold for more than 10 seconds.
                        for pos in range(0, len(data), 6000):
                            self.wfile.write(data[pos:pos+6000])
                            time.sleep(0.2)
                        return
                    self.wfile.write(data[offset:])
                except (BrokenPipeError, ConnectionResetError):
                    pass

        with tempfile.TemporaryDirectory() as tmp, ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
            root = Path(tmp)
            target = root / "bin with spaces" / "klz"
            target.parent.mkdir()
            target.write_bytes(b"original")
            threading.Thread(target=server.serve_forever, daemon=True).start()
            # Any fallback to the public origin must fail locally.
            env = dict(PATH=os.environ["PATH"], HOME=tmp, TMPDIR=tmp,
                       KLZ_GITHUB_PROXY=f"http://127.0.0.1:{server.server_port}/",
                       https_proxy="http://127.0.0.1:1", no_proxy="127.0.0.1",
                       KLZ_DOWNLOAD_TIMEOUT="2" if mode == "deadline" else "35")
            try:
                version = [] if mode in ("metadata", "mirror-api") else ["--version", TAG]
                result = subprocess.run(["sh", SCRIPT, *version, "--dir", target.parent],
                                        env=env, cwd=root, capture_output=True, text=True, timeout=45)
            finally:
                server.shutdown()
            self.assertEqual(result.returncode == 0, success, result.stderr[-500:])
            self.assertEqual(target.read_bytes(), binary if success else b"original")
            self.assertEqual(list(root.iterdir()), [target.parent])
            self.assertTrue(requests)
            self.assertEqual({r[0] for r in requests}, {ASSET if mode == "raw" else ARCHIVE})
            if mode == "metadata":
                self.assertEqual(len(metadata), 2)
            if mode == "busy":
                self.assertEqual(len(requests), 2)
            if mode == "resume":
                self.assertEqual([r[1] for r in requests], [None, "bytes=64000-"])
            if mode == "ignore-range":
                self.assertEqual([r[1] for r in requests], [None, "bytes=64000-", None])
            if mode == "slow":
                self.assertEqual(len(requests), 1)
            if mode == "deadline":
                self.assertIn("time limit", result.stderr)

    def test_download(self):
        for mode in ("resume", "ignore-range", "metadata", "mirror-api", "busy", "raw", "slow"):
            with self.subTest(mode=mode):
                self.run_case(mode, True)

    def test_reject(self):
        for mode in ("bad-archive", "bad-executable", "deadline"):
            with self.subTest(mode=mode):
                self.run_case(mode, False)


if __name__ == "__main__":
    unittest.main()
