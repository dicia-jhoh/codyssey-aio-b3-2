"""cloud-init.yaml·iam/policy.txt 정적 검사 — 클라우드 없이 확인할 수 있는 범위."""

import json
import re
import shutil
import subprocess
import unittest

from tests.helpers import REPO

CLOUD_INIT = REPO / "scripts" / "cloud-init.yaml"
POLICY = REPO / "iam" / "policy.txt"
IPTABLES_RULE = "-p tcp --dport 80 -m conntrack --ctstate NEW -j ACCEPT"


def policy_statements():
    return [
        ln.strip()
        for ln in POLICY.read_text(encoding="utf-8").splitlines()
        if ln.strip() and not ln.lstrip().startswith("#")
    ]


class CloudInitTextTest(unittest.TestCase):
    text = CLOUD_INIT.read_text(encoding="utf-8")

    def test_header_and_no_tabs(self):
        # cloud-init 은 첫 줄이 정확히 #cloud-config 여야 설정으로 읽는다. YAML 은 탭 들여쓰기 금지
        self.assertEqual(self.text.splitlines()[0], "#cloud-config")
        self.assertNotIn("\t", self.text)

    def test_health_returns_fixed_ok(self):
        self.assertRegex(self.text, r"location = /health \{")
        self.assertIn('return 200 "OK\\n";', self.text)
        self.assertIn("default_type text/plain;", self.text)

    def test_iptables_opened_idempotently_at_top(self):
        self.assertIn(f"iptables -C INPUT {IPTABLES_RULE}", self.text)
        self.assertIn(f"|| iptables -I INPUT 1 {IPTABLES_RULE}", self.text)


@unittest.skipUnless(shutil.which("ruby"), "ruby(표준 YAML 파서 Psych) 가 없다")
class CloudInitYamlTest(unittest.TestCase):
    """PyYAML 없이 ruby 의 표준 YAML 파서로 실제 구조를 읽는다."""

    @classmethod
    def setUpClass(cls):
        r = subprocess.run(
            ["ruby", "-ryaml", "-rjson", "-e", "puts JSON.generate(YAML.load_file(ARGV[0]))",
             str(CLOUD_INIT)],
            capture_output=True, text=True, check=True,
        )
        cls.doc = json.loads(r.stdout)

    def test_installs_nginx_and_persistence(self):
        self.assertIn("nginx", self.doc["packages"])
        self.assertIn("iptables-persistent", self.doc["packages"])

    def test_site_files(self):
        paths = {f["path"]: f["content"] for f in self.doc["write_files"]}
        self.assertIn("/etc/nginx/sites-available/b31-web", paths)
        self.assertIn("Hello Cloud", paths["/var/www/b31/index.html"])
        self.assertIn("root /var/www/b31;", paths["/etc/nginx/sites-available/b31-web"])

    def test_runcmd_order(self):
        flat = [" ".join(c) if isinstance(c, list) else c for c in self.doc["runcmd"]]

        def pos(needle):
            return next(i for i, c in enumerate(flat) if needle in c)

        # 80 허용 → 저장 → 기본 사이트 끄기 → 켜기 → nginx 재시작 → 자기 점검 기록
        order = [pos("iptables -I INPUT 1"), pos("netfilter-persistent save"),
                 pos("sites-enabled/default"), pos("sites-enabled/b31-web"),
                 pos("systemctl restart nginx"), pos("b31-selfcheck.log")]
        self.assertEqual(order, sorted(order))

    def test_runcmd_shell_snippets_parse(self):
        for c in self.doc["runcmd"]:
            if isinstance(c, list) and c[:2] == ["sh", "-c"]:
                with self.subTest(cmd=c[2][:40]):
                    r = subprocess.run(["sh", "-n", "-c", c[2]], capture_output=True, text=True)
                    self.assertEqual(r.returncode, 0, r.stderr)


class PolicyTest(unittest.TestCase):
    statements = policy_statements()
    shape = re.compile(
        r"^Allow group b31-operators to (inspect|read|use|manage) ([a-z-]+) "
        r"in (compartment codyssey-aio-b31|tenancy)$"
    )

    def test_every_statement_is_scoped(self):
        self.assertTrue(self.statements)
        for s in self.statements:
            with self.subTest(s=s):
                self.assertRegex(s, self.shape)

    def test_manage_only_inside_lab_compartment(self):
        for s in self.statements:
            m = self.shape.match(s)
            if m and m.group(1) == "manage":
                self.assertEqual(m.group(3), "compartment codyssey-aio-b31", s)

    def test_tenancy_wide_is_inspect_or_cloud_shell_only(self):
        for s in self.statements:
            m = self.shape.match(s)
            if m and m.group(3) == "tenancy":
                self.assertTrue(
                    (m.group(1), m.group(2)) == ("inspect", "compartments")
                    or (m.group(1) == "use" and m.group(2).startswith("cloud-shell")),
                    s,
                )

    def test_required_families_present(self):
        joined = "\n".join(self.statements)
        self.assertIn("manage virtual-network-family in compartment codyssey-aio-b31", joined)
        self.assertIn("manage instance-family in compartment codyssey-aio-b31", joined)

    def test_no_admin_or_unrelated_services(self):
        banned = ["all-resources", "object-family", "objectstorage", "buckets", "database",
                  "autonomous", "mysql", "Administrators", "policies", "users", "groups"]
        for s in self.statements:
            for word in banned:
                self.assertNotIn(word, s)


if __name__ == "__main__":
    unittest.main()
