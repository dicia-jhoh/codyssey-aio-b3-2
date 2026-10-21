"""테스트 공용 — 스크립트 실행, 가짜 oci 로그 읽기, '+ oci' 줄 파싱."""

import json
import os
import shlex
import subprocess
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
SCRIPTS = REPO / "scripts"
FAKE_BIN = REPO / "tests" / "fake_bin"


def run_script(name, *args, env=None, fake_oci=False, cwd=None):
    """scripts/<name> 을 bash 로 돌린다. fake_oci=True 면 가짜 oci 를 PATH 맨 앞에 둔다."""
    full_env = dict(os.environ)
    full_env.pop("OCI_TENANCY", None)  # 테스트가 사는 셸 환경에 기대지 않는다
    if fake_oci:
        full_env["PATH"] = f"{FAKE_BIN}{os.pathsep}{full_env['PATH']}"
    full_env.update(env or {})
    return subprocess.run(
        ["bash", str(SCRIPTS / name), *args],
        capture_output=True,
        text=True,
        env=full_env,
        cwd=cwd or REPO,
        timeout=60,
    )


def oci_lines(stdout):
    """미리보기 출력의 '+ oci …' 줄을 셸 규칙대로 쪼갠 인자 목록으로."""
    out = []
    for line in stdout.splitlines():
        if line.startswith("+ oci "):
            out.append(shlex.split(line[len("+ oci ") :]))
    return out


def arg(argv, flag):
    return argv[argv.index(flag) + 1]


def verb(argv):
    """['--region','ap-seoul-1','network','vcn','create',…] → 'network vcn create'."""
    words = []
    for a in argv[2:]:
        if a.startswith("--"):
            break
        words.append(a)
    return " ".join(words)


def read_log(path):
    p = Path(path)
    if not p.exists():
        return []
    return [json.loads(x) for x in p.read_text(encoding="utf-8").splitlines() if x]


class TempDirMixin:
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.tmp = Path(self._tmp.name)
        self.log = self.tmp / "oci.log"
        self.state = self.tmp / "state.env"
        self.key = self.tmp / "b31.pub"
        self.key.write_text("ssh-ed25519 AAAAtest b31\n", encoding="utf-8")

    def tearDown(self):
        self._tmp.cleanup()

    def fake_env(self, **extra):
        env = {"FAKE_OCI_LOG": str(self.log), "STATE_FILE": str(self.state)}
        env.update(extra)
        return env

    def state_dict(self):
        if not self.state.exists():
            return {}
        return dict(
            line.split("=", 1) for line in self.state.read_text(encoding="utf-8").splitlines()
        )
