# 트러블슈팅 보고서 — B3-1 (OCI)

> [!IMPORTANT]
> **실측 전 초안이다.** 아래 사례는 OCI 에서 미리 알려진 함정을 「예상 사례」로 적은 것이고,
> 클라우드 리소스를 아직 하나도 만들지 않았다. **결과 칸(⏳)과 「실측 기록」은 실제로 겪은 뒤에만 채운다** —
> 출력·로그를 지어내지 않는다. 확인 명령은 그대로 복사해 쓸 수 있게 적었다.

형식: 원문 결과 예시의 표(증상 → 원인 가설 → 검증 방법 → 조치 내용 → 결과 → 재발 방지)를 사례마다 그대로 쓴다.

| # | 사례 | 분류 | 상태 |
|---|---|---|---|
| 1 | NSG 에서 80 을 열었는데 외부 접속이 안 된다 — VM 안 iptables REJECT | 통신 | ⏳ 실측 대기(예방 조치는 cloud-init 에 이미 넣음) |
| 2 | SSH 22 가 내 IP 말고 전 세계에 열려 있다 — VCN 기본 보안 목록 | 보안 | ⏳ 실측 대기(예방 조치는 provision.sh 에 이미 넣음) |
| 3 | 인스턴스를 지웠는데 부트 볼륨이 남는다 / 권한 오류 | 권한·과금 | ⏳ 실측 대기 |

---

## 사례 1. NSG 에서 80 을 열었는데 외부에서 접속이 안 된다

> 🧒 건물 정문(NSG)은 열어 줬는데, 사무실 문(VM 안 방화벽)이 따로 잠겨 있는 상황이다.

| 항목 | 내용 |
|---|---|
| 증상(문제 상황) | 인스턴스 안에서는 `curl http://localhost` 가 200 인데, 내 PC 에서 `curl http://<공인IP>/health` 는 응답이 없거나 `No route to host`·`Connection refused` 로 끝난다. 브라우저는 「연결할 수 없음」 |
| 원인 가설 | ① NSG 에 80 규칙이 없다 ② 서브넷 라우트 테이블에 `0.0.0.0/0 → IGW` 가 없다 ③ **Oracle 제공 Ubuntu 이미지의 VM 안 iptables 에 기본 `REJECT` 줄이 있어 80 이 막힌다**(가장 유력 — OCI 이미지 고유 동작) ④ nginx 가 꺼져 있다 |
| 검증 방법 | 아래 「확인할 명령」을 순서대로. 가설을 하나씩 지운다 — 바깥(①②)에서 안쪽(③④) 순 |
| 조치 내용 | ③ 이면 80 허용 규칙을 REJECT 줄보다 **위**에 넣고 저장: `sudo iptables -I INPUT 1 -p tcp --dport 80 -m conntrack --ctstate NEW -j ACCEPT` → `sudo netfilter-persistent save` |
| 결과 | ⏳ 실측 후 이 자리에 — 조치 전·후 `verify.sh` 출력과 iptables 목록을 붙인다 |
| 재발 방지 | 조치를 `scripts/cloud-init.yaml` 의 runcmd 1·2번으로 옮겨 **첫 부팅 때 자동**으로 하게 했다. `verify.sh --ssh` 가 「VM iptables 80 허용 규칙: yes」를 매번 확인한다 |

**확인할 명령** (바깥 → 안쪽)

① NSG 규칙 — 80 이 `0.0.0.0/0`, 22 가 `내IP/32` 로 보여야 한다(내 PC 또는 Cloud Shell):

```bash
# NSG OCID 는 .b31-state.env 의 NSG_ID
oci network nsg rules list --nsg-id <NSG_ID> --query 'data[].{dir:direction,src:source,port:"tcp-options"."destination-port-range".min}' --output table
```

② 라우트 테이블 — `0.0.0.0/0` 의 대상이 IGW OCID 여야 한다:

```bash
# RT OCID 는 .b31-state.env 의 RT_ID
oci network route-table get --rt-id <RT_ID> --query 'data."route-rules"'
```

③ VM 안 iptables — SSH 로 들어가서 본다. `REJECT` 줄의 번호가 `dpt:80 ... ACCEPT` 줄보다 **작으면** 이 가설이 맞다:

```bash
# 인스턴스 안에서
sudo iptables -L INPUT -n --line-numbers
```

같은 때 패킷이 VM 까지 오는지도 본다. 내 PC 에서 `curl` 을 칠 때 아래 창에 줄이 찍히면 NSG·라우팅은 통과한 것이다(남은 범인은 VM 안):

```bash
# 인스턴스 안에서 — 네트워크 카드 이름은 ip -br link 로 확인(OCI Ubuntu 는 대개 ens3)
sudo tcpdump -ni ens3 tcp port 80 -c 5
```

④ nginx — `active` 와 접속 로그를 본다. 바깥 요청이 access.log 에 **안 찍히면** nginx 앞에서 막힌 것이다:

```bash
# 인스턴스 안에서
systemctl is-active nginx
sudo tail -n 5 /var/log/nginx/access.log
cat /var/log/b31-selfcheck.log
```

**실측 기록** ⏳ 실측 후 이 자리에 — 날짜·인스턴스 이미지 이름·조치 전/후 출력 원문.

---

## 사례 2. SSH 22 가 내 IP 말고 전 세계에 열려 있다

> 🧒 경비실(NSG)에서는 「내 얼굴만 통과」로 정했는데, 옆문(기본 보안 목록)이 「아무나 통과」로 열려 있는 상황이다.

| 항목 | 내용 |
|---|---|
| 증상(문제 상황) | NSG 의 22 규칙은 `내IP/32` 인데, 다른 네트워크(예: 휴대폰 핫스팟)에서도 `ssh` 접속 시도가 키 확인 단계까지 간다. `/var/log/auth.log` 에 모르는 IP 의 접속 시도가 쌓인다 |
| 원인 가설 | OCI 는 **보안 목록(서브넷 단위)과 NSG(VNIC 단위)의 규칙을 합집합**으로 적용한다. VCN 을 만들 때 생기는 **기본 보안 목록에는 22 를 `0.0.0.0/0` 에 여는 규칙**이 들어 있어, 서브넷이 그 목록을 쓰면 NSG 제한이 무력해진다 |
| 검증 방법 | 서브넷에 붙은 보안 목록 OCID 를 보고, 그 목록의 수신 규칙에 `0.0.0.0/0`·22 가 있는지 본다(아래 명령). 다른 IP 에서 `nc -vz <공인IP> 22` 가 열리는지 본다 |
| 조치 내용 | 서브넷에 **규칙 0개인 보안 목록**(`b31-sl-empty`)을 붙이고, 허용 규칙은 NSG 한 곳에만 둔다 |
| 결과 | ⏳ 실측 후 이 자리에 — 내 IP 에서는 접속, 다른 IP 에서는 시간 초과 |
| 재발 방지 | `scripts/provision.sh` 5·6단계가 빈 보안 목록을 만들어 서브넷에 붙인다. `tests/test_provision.py` 가 「보안 목록 수신 규칙 = []」「NSG 22 출발지 = /32」를 매번 단언한다. `--my-ip` 는 /16 보다 넓은 대역을 거부한다 |

서브넷이 어떤 보안 목록을 쓰는지, 그 목록에 무엇이 열려 있는지 확인한다:

```bash
# SUBNET_ID·SL_ID 는 .b31-state.env 에 있다
oci network subnet get --subnet-id <SUBNET_ID> --query 'data."security-list-ids"'
oci network security-list get --security-list-id <SL_ID> --query 'data."ingress-security-rules"'
```

**실측 기록** ⏳ 실측 후 이 자리에.

---

## 사례 3. 인스턴스를 지웠는데 부트 볼륨이 남는다 / 권한 오류

> 🧒 컴퓨터는 버렸는데 하드디스크만 창고에 남아 자리를 차지하는 상황이다.

| 항목 | 내용 |
|---|---|
| 증상(문제 상황) | `cleanup.sh infra --apply` 2단계 부트 볼륨 확인이 `[]` 가 아니라 `b31-web (Boot Volume)` 같은 이름을 돌려준다. 또는 종료 명령이 `NotAuthorizedOrNotFound` 로 실패한다 |
| 원인 가설 | ① 콘솔에서 종료할 때 「Permanently delete the attached boot volume」 체크를 빼먹었다 ② 실습 그룹 정책이 `use volume-family` 라 부트 볼륨 **삭제** 권한(manage)이 없다 |
| 검증 방법 | 아래 명령으로 남은 부트 볼륨을 본다. 종료 명령의 오류 원문에 `BOOT_VOLUME_DELETE` 같은 권한 이름이 나오는지 본다 |
| 조치 내용 | ① 이면 콘솔 Storage → Block Storage → Boot Volumes 에서 그 볼륨을 Terminate ② 이면 관리자 계정이 지우고, 정책을 `manage volume-family in compartment codyssey-aio-b31` 로 올릴지 기록과 함께 판단(실습 구획 한정이면 최소권한 원칙 안) |
| 결과 | ⏳ 실측 후 이 자리에 |
| 재발 방지 | `cleanup.sh` 가 종료 때 `--preserve-boot-volume false` 를 주고, 바로 다음 단계에서 남은 부트 볼륨을 검색한다. `docs/cleanup-checklist.md` 2번 항목 |

남은 부트 볼륨을 찾는 명령이다(결과가 `[]` 이면 깨끗하다):

```bash
# COMPARTMENT_ID·AD 는 .b31-state.env 에 있다
oci bv boot-volume list --compartment-id <COMPARTMENT_ID> --availability-domain <AD> --all \
  --query "data[?\"lifecycle-state\"!='TERMINATED'].\"display-name\""
```

**실측 기록** ⏳ 실측 후 이 자리에.
