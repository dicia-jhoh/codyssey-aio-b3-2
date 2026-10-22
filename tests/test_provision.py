"""provision.sh — 미리보기 순서·보안 규칙, 가짜 oci 로 --apply 흐름(OCID 가 다음 명령으로 이어지나)."""

import json
import os
import shutil
import subprocess
import unittest
from unittest import mock

from tests.helpers import REPO, SCRIPTS, TempDirMixin, arg, oci_lines, read_log, run_script, verb

INFRA_ORDER = [
    "iam compartment list",
    "iam availability-domain list",
    "compute image list",
    "network vcn create",
    "network internet-gateway create",
    "network route-table create",
    "network security-list create",
    "network subnet create",
    "network nsg create",
    "network nsg rules add",
    "compute instance launch",
    "compute instance list-vnics",
]


class ShellSyntaxTest(unittest.TestCase):
    def test_every_script_parses(self):
        for sh in sorted(SCRIPTS.glob("*.sh")):
            with self.subTest(script=sh.name):
                r = subprocess.run(["bash", "-n", str(sh)], capture_output=True, text=True)
                self.assertEqual(r.returncode, 0, r.stderr)


class ProvisionDryRunTest(TempDirMixin, unittest.TestCase):
    def dry(self, *args):
        r = run_script("provision.sh", *args, fake_oci=True, env=self.fake_env())
        self.assertEqual(r.returncode, 0, r.stderr)
        return r

    def test_infra_plan_order_matches_mission_flow(self):
        r = self.dry("infra", "--my-ip", "203.0.113.7")
        self.assertEqual([verb(a) for a in oci_lines(r.stdout)], INFRA_ORDER)
        self.assertIn("미리보기", r.stdout)

    def test_dry_run_never_calls_oci_and_writes_no_state(self):
        self.dry("infra", "--my-ip", "203.0.113.7")
        self.dry("iam")
        self.assertEqual(read_log(self.log), [])
        self.assertFalse(self.state.exists())

    def test_inherited_shell_settings_do_not_change_plan(self):
        # OCR 지적 재현: 셸에 COMPARTMENT_ID·REGION 이 export 돼 있으면 순서·리전 단언이 깨졌다
        with mock.patch.dict(os.environ, {"COMPARTMENT_ID": "ocid1.compartment.x",
                                          "REGION": "us-ashburn-1"}):
            r = self.dry("infra", "--my-ip", "203.0.113.7")
        self.assertEqual([verb(a) for a in oci_lines(r.stdout)], INFRA_ORDER)
        self.assertIn("--region ap-seoul-1", r.stdout)

    def test_every_command_targets_seoul(self):
        r = self.dry("infra", "--my-ip", "203.0.113.7")
        for a in oci_lines(r.stdout):
            self.assertEqual(a[:2], ["--region", "ap-seoul-1"])

    def test_nsg_rules_http_world_ssh_my_ip_only(self):
        r = self.dry("infra", "--my-ip", "203.0.113.7")
        rules_cmd = next(a for a in oci_lines(r.stdout) if verb(a) == "network nsg rules add")
        rules = json.loads(arg(rules_cmd, "--security-rules"))
        ingress = [x for x in rules if x["direction"] == "INGRESS"]
        ports = {
            x["tcpOptions"]["destinationPortRange"]["min"]: x["source"] for x in ingress
        }
        self.assertEqual(ports, {80: "0.0.0.0/0", 22: "203.0.113.7/32"})
        for x in ingress:
            # 원문 금지: 0.0.0.0/0 에 전체 포트. 모든 수신 규칙은 TCP + 한 포트여야 한다
            self.assertEqual(x["protocol"], "6")
            pr = x["tcpOptions"]["destinationPortRange"]
            self.assertEqual(pr["min"], pr["max"])
            if x["source"] == "0.0.0.0/0":
                self.assertEqual(pr["min"], 80)

    def test_security_list_is_empty_so_default_ssh_rule_is_not_used(self):
        r = self.dry("infra", "--my-ip", "203.0.113.7")
        sl = next(a for a in oci_lines(r.stdout) if verb(a) == "network security-list create")
        self.assertEqual(json.loads(arg(sl, "--ingress-security-rules")), [])
        subnet = next(a for a in oci_lines(r.stdout) if verb(a) == "network subnet create")
        self.assertEqual(json.loads(arg(subnet, "--security-list-ids")), ["<SL_ID>"])
        self.assertEqual(arg(subnet, "--route-table-id"), "<RT_ID>")
        self.assertEqual(arg(subnet, "--prohibit-public-ip-on-vnic"), "false")

    def test_route_default_to_internet_gateway(self):
        r = self.dry("infra", "--my-ip", "203.0.113.7")
        rt = next(a for a in oci_lines(r.stdout) if verb(a) == "network route-table create")
        self.assertEqual(
            json.loads(arg(rt, "--route-rules")),
            [
                {
                    "destination": "0.0.0.0/0",
                    "destinationType": "CIDR_BLOCK",
                    "networkEntityId": "<IGW_ID>",
                }
            ],
        )

    def test_instance_is_always_free_micro_with_cloud_init(self):
        r = self.dry("infra", "--my-ip", "203.0.113.7")
        launch = next(a for a in oci_lines(r.stdout) if verb(a) == "compute instance launch")
        self.assertEqual(arg(launch, "--shape"), "VM.Standard.E2.1.Micro")
        self.assertEqual(arg(launch, "--user-data-file"), "scripts/cloud-init.yaml")
        self.assertEqual(json.loads(arg(launch, "--nsg-ids")), ["<NSG_ID>"])

    def test_without_my_ip_dry_run_shows_placeholder(self):
        r = self.dry("infra")
        self.assertIn("<MY_IP>/32", r.stdout)

    def test_ssh_source_must_be_narrow(self):
        for bad in ["0.0.0.0/0", "0.0.0.0", "10.0.0.0/8", "300.1.2.3", "1.2.3", "abc", "1.2.3.4/x"]:
            with self.subTest(my_ip=bad):
                r = run_script("provision.sh", "infra", "--my-ip", bad)
                self.assertEqual(r.returncode, 2)
                self.assertIn("--my-ip", r.stderr)
                self.assertNotIn("nsg rules add", r.stdout)

    def test_cidr_range_is_accepted(self):
        r = self.dry("infra", "--my-ip", "203.0.113.0/24")
        self.assertIn('"source":"203.0.113.0/24"', r.stdout)

    def test_iam_statements_are_policy_file_lines(self):
        r = self.dry("iam")
        cmds = oci_lines(r.stdout)
        self.assertEqual([verb(a) for a in cmds], ["iam compartment create", "iam policy create"])
        statements = json.loads(arg(cmds[1], "--statements"))
        expected = [
            ln.strip()
            for ln in (REPO / "iam" / "policy.txt").read_text(encoding="utf-8").splitlines()
            if ln.strip() and not ln.lstrip().startswith("#")
        ]
        self.assertEqual(statements, expected)

    def test_flag_without_value_is_usage_error(self):
        for args in (["infra", "--my-ip"], ["infra", "--ssh-key"], ["infra", "--my-ip", "--apply"]):
            with self.subTest(args=args):
                r = run_script("provision.sh", *args)
                self.assertEqual(r.returncode, 2)
                self.assertIn("뒤에 값이 필요하다", r.stderr)

    def test_tags_mark_only_infra_resources(self):
        # OCR 지적 재현: cleanup 마지막 태그 검색이 일부러 남겨 둔 구획·정책까지 잡았다.
        # 태그는 infra 가 만드는 것에만 붙인다
        for a in oci_lines(self.dry("iam").stdout):
            self.assertNotIn("--freeform-tags", a, verb(a))
        for a in oci_lines(self.dry("infra", "--my-ip", "203.0.113.7").stdout):
            if verb(a).endswith((" create", " launch")):
                self.assertEqual(arg(a, "--freeform-tags"), '{"project":"codyssey-aio-b31"}', verb(a))

    def test_reserve_ip_plan(self):
        cmds = oci_lines(self.dry("reserve-ip").stdout)
        self.assertEqual(
            [verb(a) for a in cmds],
            ["compute instance list-vnics", "network private-ip list", "network public-ip get",
             "network public-ip delete", "network public-ip create", "network public-ip get"],
        )
        self.assertEqual(arg(cmds[4], "--lifetime"), "RESERVED")

    def test_usage_errors_exit_2(self):
        self.assertEqual(run_script("provision.sh").returncode, 2)
        self.assertEqual(run_script("provision.sh", "infra", "--bogus").returncode, 2)
        self.assertEqual(run_script("provision.sh", "--help").returncode, 0)


class ProvisionApplyTest(TempDirMixin, unittest.TestCase):
    """가짜 oci 로 --apply 를 끝까지 돌려, 앞 단계 OCID 가 뒤 단계 인자로 들어가는지 본다."""

    def apply(self, *extra, **env):
        return run_script(
            "provision.sh",
            "infra",
            "--apply",
            "--ssh-key",
            str(self.key),
            *extra,
            fake_oci=True,
            env=self.fake_env(COMPARTMENT_ID="ocid1.compartment.oc1.test", **env),
        )

    def test_apply_chains_ocids_and_records_state(self):
        r = self.apply("--my-ip", "203.0.113.7")
        self.assertEqual(r.returncode, 0, r.stderr)
        calls = read_log(self.log)
        self.assertEqual([verb(a) for a in calls], INFRA_ORDER[1:])  # 구획 OCID 는 환경 변수로 줌
        st = self.state_dict()
        by = {verb(a): a for a in calls}
        self.assertEqual(arg(by["network internet-gateway create"], "--vcn-id"), st["VCN_ID"])
        route = json.loads(arg(by["network route-table create"], "--route-rules"))
        self.assertEqual(route[0]["networkEntityId"], st["IGW_ID"])
        subnet = by["network subnet create"]
        self.assertEqual(arg(subnet, "--route-table-id"), st["RT_ID"])
        self.assertEqual(json.loads(arg(subnet, "--security-list-ids")), [st["SL_ID"]])
        launch = by["compute instance launch"]
        self.assertEqual(arg(launch, "--subnet-id"), st["SUBNET_ID"])
        self.assertEqual(arg(launch, "--availability-domain"), st["AD"])
        self.assertEqual(arg(launch, "--ssh-authorized-keys-file"), str(self.key))
        self.assertEqual(st["PUBLIC_IP"], "198.51.100.10")
        self.assertIn("verify.sh 198.51.100.10", r.stdout)

    def test_apply_requires_my_ip(self):
        r = self.apply()
        self.assertEqual(r.returncode, 2)
        self.assertEqual(read_log(self.log), [])

    def test_apply_refuses_second_run_over_existing_state(self):
        self.assertEqual(self.apply("--my-ip", "203.0.113.7").returncode, 0)
        before = len(read_log(self.log))
        r = self.apply("--my-ip", "203.0.113.7")
        self.assertEqual(r.returncode, 1)
        self.assertIn("cleanup.sh", r.stderr)
        self.assertEqual(len(read_log(self.log)), before)

    def test_failure_midway_stops_and_keeps_what_was_made(self):
        r = self.apply("--my-ip", "203.0.113.7", FAKE_OCI_FAIL_ON="subnet create")
        self.assertEqual(r.returncode, 1)
        st = self.state_dict()
        self.assertIn("VCN_ID", st)
        self.assertNotIn("SUBNET_ID", st)
        self.assertNotIn("compute instance launch", [verb(a) for a in read_log(self.log)])

    def test_apply_without_oci_cli_stops_before_anything(self):
        if shutil.which("oci", path="/usr/bin:/bin"):
            self.skipTest("이 PC 의 /usr/bin 에 진짜 oci 가 있다")
        r = run_script(
            "provision.sh",
            "infra",
            "--apply",
            "--my-ip",
            "203.0.113.7",
            env={"PATH": "/usr/bin:/bin", "STATE_FILE": str(self.state)},
        )
        self.assertEqual(r.returncode, 1)
        self.assertIn("oci CLI 가 없다", r.stderr)
        self.assertFalse(self.state.exists())


if __name__ == "__main__":
    unittest.main()
