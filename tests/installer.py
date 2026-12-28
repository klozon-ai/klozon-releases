"""Run this against a sealed release directory on each native release runner.

Use a fresh, disposable Windows profile. No privileged directory or public service is used.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess as sp
import tempfile


def test(root):
    manifest = json.loads((root / "release-manifest.json").read_bytes())
    system = platform.system().lower()
    arch = {"x86_64": "amd64", "amd64": "amd64", "aarch64": "arm64",
            "arm64": "arm64"}[platform.machine().lower()]
    label = system + "-" + arch
    assert label in manifest["plan"]["platforms"]
    filename = "klz.exe" if system == "windows" else "klz"
    asset = "klz-" + label + (".exe" if system == "windows" else "")
    version = "v" + manifest["plan"]["version"]
    if system == "windows":
        command = [shutil.which("pwsh") or "powershell", "-NoProfile", "-NonInteractive",
                   "-File", str(root / "installers/install.ps1")]
    else:
        command = ["sh", str(root / "installers/install.sh")]
    assert hashlib.sha256(Path(command[-1]).read_bytes()).hexdigest() == manifest["assets"]["installers/"+Path(command[-1]).name]
    with tempfile.TemporaryDirectory(prefix="klz-install-") as tmp:
        work = Path(tmp)
        target = work / "bin"
        target.mkdir()
        installed = target / filename
        installed.write_bytes(b"do not replace")
        (work / asset).write_bytes(b"broken")
        shutil.copyfile(root / "engine/checksums.txt", work / "checksums.txt")
        env = dict(os.environ, KLZ_INSTALL_DIR=str(target), KLZ_VERSION=version,
                   PATH=str(target)+os.pathsep+os.environ["PATH"])

        def install(source, tag):
            return sp.run(command, cwd=work,
                          env=dict(env, KLZ_OFFLINE_DIR=str(source), KLZ_VERSION=tag),
                          text=True, capture_output=True, timeout=90)

        for source, tag in ((work, version), (root / "engine", "v0.0.1")):
            assert install(source, tag).returncode != 0
            assert installed.read_bytes() == b"do not replace"
        result = install(root / "engine", version)
        assert result.returncode == 0 and "klz new" in result.stdout+result.stderr
        assert "klz init" not in result.stdout+result.stderr
        assert hashlib.sha256(installed.read_bytes()).hexdigest() == manifest["assets"]["engine/"+asset]
        info = json.loads(sp.check_output([installed, "version", "--format", "json"], env=env,
                                          cwd=work))["data"]
        assert info["version"] == version and info["runtimeIdentity"] == manifest["identity"]
        assert info["os"] == system and info["arch"] == arch
        print(json.dumps(dict(platform=label, runtime=manifest["identity"], ok=True)))


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Python assertions required")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("release", type=Path)
    test(parser.parse_args().release.resolve())
