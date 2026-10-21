"""verify.sh 를 로컬 가짜 웹 서버로, cleanup.sh 를 가짜 oci 로 리허설한다(클라우드 0원)."""

import http.server
import os
import threading
import unittest

from tests.helpers import FAKE_BIN, TempDirMixin, oci_lines, read_log, run_script, verb
from tests.test_provision import INFRA_ORDER

CLEANUP_INFRA_ORDER = [
    "compute instance terminate",
    "bv boot-volume list",
    "network public-ip delete",
    "network nsg delete",
    "network subnet delete",
    "network security-list delete",
    "network route-table delete",
    "network internet-gateway delete",
    "network vcn delete",
    "search resource structured-search",
]
NO_PROXY_ENV = {"http_proxy": "", "HTTP_PROXY": "", "all_proxy": "", "ALL_PROXY": ""}


def make_handler(mode):
    class Handler(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            if mode == "down":
                self.send_response(503)
                body = b"down"
            elif self.path == "/health":
                self.send_response(200)
                body = b"OK\n" if mode == "ok" else b"NOT OK\n"
            elif self.path == "/":
                self.send_response(200)
                body = b"<html><head><title>Hello Cloud</title></head></html>"
            else:
                self.send_response(404)
                body = b"nope"
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def log_message(self, *args):
            pass

    return Handler


class VerifyLocalRehearsalTest(unittest.TestCase):
    """nginx 대신 표준 라이브러리 HTTP 서버를 빈 포트에 잠깐 띄워 verify.sh 의 판정을 본다."""

    def serve(self, mode):
        srv = http.server.HTTPServer(("127.0.0.1", 0), make_handler(mode))
        t = threading.Thread(target=srv.serve_forever, daemon=True)
        t.start()
        self.addCleanup(t.join, 5)
        self.addCleanup(srv.server_close)
        self.addCleanup(srv.shutdown)
        return f"127.0.0.1:{srv.server_address[1]}"

    def verify(self, *args, **env):
        return run_script("verify.sh", *args, env={**NO_PROXY_ENV, **env})

    def test_healthy_server_passes_both_checks(self):
        r = self.verify(self.serve("ok"))
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn('[PASS] (B) GET /health → 200, 본문 "OK"', r.stdout)
        self.assertIn("[PASS] (A) GET / → 200 <title>Hello Cloud</title>", r.stdout)
        self.assertIn("결과: 2/2 통과", r.stdout)

    def test_wrong_body_fails(self):
        r = self.verify(self.serve("wrong-body"))
        self.assertEqual(r.returncode, 1)
        self.assertIn('[FAIL] (B) GET /health → 200, 본문 "NOT OK"', r.stdout)

    def test_server_error_fails(self):
        r = self.verify(self.serve("down"))
        self.assertEqual(r.returncode, 1)
        self.assertIn("[FAIL] (B) GET /health → 503", r.stdout)
        self.assertIn("결과: 0/2 통과", r.stdout)

    def test_closed_port_is_connection_failure(self):
        addr = self.serve("ok")
        port = addr.rsplit(":", 1)[1]
        # 서버를 먼저 닫아 그 포트가 비게 만든다
        self.doCleanups()
        r = self.verify(f"127.0.0.1:{port}")
        self.assertEqual(r.returncode, 1)
        self.assertIn("연결 실패", r.stdout)

    def test_usage_errors(self):
        self.assertEqual(self.verify().returncode, 2)
        self.assertEqual(self.verify("1.2.3.4", "5.6.7.8").returncode, 2)
        self.assertEqual(self.verify("http://1.2.3.4").returncode, 2)
        self.assertEqual(self.verify("1.2.3.4", "--ssh", "/no/such/key").returncode, 2)

    def test_ssh_checks_parse_remote_output(self):
        addr = self.serve("ok")
        key = os.path.join(os.path.dirname(__file__), "helpers.py")  # 존재하는 아무 파일
        path = f"{FAKE_BIN}{os.pathsep}{os.environ['PATH']}"
        good = "nginx=active\nlocalhost=200\noutbound=200\niptables80=yes\n"
        r = self.verify(addr, "--ssh", key, PATH=path, FAKE_SSH_OUTPUT=good)
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertIn("결과: 7/7 통과", r.stdout)
        bad = "nginx=inactive\nlocalhost=000\noutbound=000\niptables80=no\n"
        r = self.verify(addr, "--ssh", key, PATH=path, FAKE_SSH_OUTPUT=bad)
        self.assertEqual(r.returncode, 1)
        self.assertIn("[FAIL] VM iptables 80 허용 규칙: no", r.stdout)
        self.assertIn("결과: 3/7 통과", r.stdout)
        r = self.verify(addr, "--ssh", key, PATH=path, FAKE_SSH_RC="255")
        self.assertIn("[FAIL] SSH 접속 실패(exit 255)", r.stdout)

    def test_ssh_nonzero_exit_fails_even_with_output(self):
        # OCR 지적 재현: 예전엔 ssh 가 255 로 끝나도 출력이 있으면 PASS 7/7 이었다
        addr = self.serve("ok")
        key = os.path.join(os.path.dirname(__file__), "helpers.py")
        path = f"{FAKE_BIN}{os.pathsep}{os.environ['PATH']}"
        good = "nginx=active\nlocalhost=200\noutbound=200\niptables80=yes\n"
        r = self.verify(addr, "--ssh", key, PATH=path, FAKE_SSH_OUTPUT=good, FAKE_SSH_RC="255")
        self.assertEqual(r.returncode, 1)
        self.assertIn("[FAIL] SSH 접속 실패(exit 255)", r.stdout)
        self.assertNotIn("[PASS] SSH", r.stdout)

    def test_ssh_flag_without_value_is_usage_error(self):
        # OCR 지적 재현: 예전엔 맨 끝 --ssh 가 조용히 무시돼 HTTP 2개만 보고 통과했다
        for args in (["1.2.3.4", "--ssh"], ["1.2.3.4", "--user"], ["1.2.3.4", "--ssh", "--user", "u"]):
            with self.subTest(args=args):
                r = self.verify(*args)
                self.assertEqual(r.returncode, 2)
                self.assertIn("뒤에 값이 필요하다", r.stderr)


class CleanupTest(TempDirMixin, unittest.TestCase):
    def provision(self):
        r = run_script(
            "provision.sh", "infra", "--apply", "--my-ip", "203.0.113.7",
            "--ssh-key", str(self.key), fake_oci=True,
            env=self.fake_env(COMPARTMENT_ID="ocid1.compartment.oc1.test"),
        )
        self.assertEqual(r.returncode, 0, r.stderr)
        self.log.unlink()
        return self.state_dict()

    def test_dry_run_order_is_reverse_of_dependencies(self):
        r = run_script("cleanup.sh", "infra", fake_oci=True, env=self.fake_env())
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual([verb(a) for a in oci_lines(r.stdout)], CLEANUP_INFRA_ORDER)
        self.assertEqual(read_log(self.log), [])

    def test_delete_order_mirrors_create_order(self):
        created = [v.split()[1] for v in INFRA_ORDER if v.endswith((" create", " launch"))]
        deleted = [v.split()[1] for v in CLEANUP_INFRA_ORDER if v.endswith((" delete", " terminate"))]
        # 예약 IP 는 provision infra 가 아니라 reserve-ip 단계에서 만들어 생성 목록에 없다
        deleted.remove("public-ip")
        self.assertEqual(deleted, list(reversed(created)))

    def test_apply_deletes_recorded_ids_and_empties_state(self):
        st = self.provision()
        r = run_script("cleanup.sh", "infra", "--apply", fake_oci=True, env=self.fake_env())
        self.assertEqual(r.returncode, 0, r.stderr)
        calls = read_log(self.log)
        # 예약 IP 를 만들지 않았으니 그 삭제는 건너뛴다
        expected = [v for v in CLEANUP_INFRA_ORDER if v != "network public-ip delete"]
        self.assertEqual([verb(a) for a in calls], expected)
        self.assertIn("건너뜀: RESERVED_IP_ID", r.stdout)
        self.assertIn(st["INSTANCE_ID"], calls[0])
        self.assertIn(st["VCN_ID"], calls[-2])
        self.assertEqual(set(self.state_dict()), {"COMPARTMENT_ID"})

    def test_reserve_ip_then_cleanup_releases_it_and_empties_state(self):
        self.provision()
        r = run_script("provision.sh", "reserve-ip", "--apply", fake_oci=True, env=self.fake_env())
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(
            [verb(a) for a in read_log(self.log)],
            ["compute instance list-vnics", "network private-ip list", "network public-ip get",
             "network public-ip delete", "network public-ip create", "network public-ip get"],
        )
        st = self.state_dict()
        self.assertIn("RESERVED_IP_ID", st)
        self.assertNotIn("EPHEMERAL_IP_ID", st)
        self.log.unlink()
        r = run_script("cleanup.sh", "infra", "--apply", fake_oci=True, env=self.fake_env())
        self.assertEqual(r.returncode, 0, r.stderr)
        released = [a for a in read_log(self.log) if verb(a) == "network public-ip delete"]
        self.assertEqual(len(released), 1)
        self.assertIn(st["RESERVED_IP_ID"], released[0])
        self.assertEqual(set(self.state_dict()), {"COMPARTMENT_ID"})

    def test_failure_keeps_undeleted_ids_and_rerun_resumes(self):
        st = self.provision()
        env = self.fake_env(FAKE_OCI_FAIL_ON="internet-gateway delete")
        r = run_script("cleanup.sh", "infra", "--apply", fake_oci=True, env=env)
        self.assertEqual(r.returncode, 1)
        left = self.state_dict()
        self.assertNotIn("SUBNET_ID", left)
        self.assertNotIn("RT_ID", left)
        self.assertEqual(left["IGW_ID"], st["IGW_ID"])
        self.assertEqual(left["VCN_ID"], st["VCN_ID"])
        self.log.unlink()
        r = run_script("cleanup.sh", "infra", "--apply", fake_oci=True, env=self.fake_env())
        self.assertEqual(r.returncode, 0, r.stderr)
        deleted = [verb(a) for a in read_log(self.log) if verb(a).endswith(("delete", "terminate"))]
        self.assertEqual(
            deleted,
            ["network internet-gateway delete", "network vcn delete"],
        )

    def test_iam_cleanup_looks_up_missing_ids(self):
        r = run_script("cleanup.sh", "iam", fake_oci=True, env=self.fake_env())
        self.assertEqual(
            [verb(a) for a in oci_lines(r.stdout)],
            ["iam policy list", "iam policy delete", "iam compartment list",
             "iam compartment delete"],
        )

    def test_state_file_cannot_override_shell_variables(self):
        # OCR 지적 재현: 예전엔 상태 파일의 REGION=·PATH= 줄이 그대로 변수를 덮었다
        self.state.write_text(
            "REGION=eu-frankfurt-1\nPATH=/nonexistent\nVCN_ID=ocid1.vcn.oc1.keep\n",
            encoding="utf-8",
        )
        r = run_script("cleanup.sh", "infra", fake_oci=True, env=self.fake_env())
        self.assertEqual(r.returncode, 0, r.stderr)
        for a in oci_lines(r.stdout):
            self.assertEqual(a[:2], ["--region", "ap-seoul-1"])
        self.assertIn("--vcn-id ocid1.vcn.oc1.keep", r.stdout)
        self.assertIn("모르는 이름 REGION", r.stderr)
        self.assertIn("모르는 이름 PATH", r.stderr)

    def test_missing_ad_stops_before_any_delete(self):
        # OCR 지적 재현: 예전엔 인스턴스를 지운 뒤 2단계에서 AD 가 없어 멈춰 나머지가 남았다
        self.state.write_text(
            "COMPARTMENT_ID=ocid1.compartment.t\nINSTANCE_ID=ocid1.instance.t\nVCN_ID=ocid1.vcn.t\n",
            encoding="utf-8",
        )
        r = run_script("cleanup.sh", "infra", "--apply", fake_oci=True, env=self.fake_env())
        self.assertEqual(r.returncode, 1)
        self.assertIn("AD 가 없다", r.stderr)
        self.assertEqual(read_log(self.log), [])
        self.assertIn("INSTANCE_ID", self.state_dict())

    def test_usage_errors_exit_2(self):
        self.assertEqual(run_script("cleanup.sh").returncode, 2)
        self.assertEqual(run_script("cleanup.sh", "everything").returncode, 2)


if __name__ == "__main__":
    unittest.main()
