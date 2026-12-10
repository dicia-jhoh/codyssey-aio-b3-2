<div align="center">

# ☁️ 내 웹사이트를 인터넷에 올리기 — OCI 판

### 클라우드에 작은 컴퓨터를 빌려 nginx 를 띄우고, 필요한 문만 열고, 끝나면 깨끗이 치운다

![Mission](https://img.shields.io/badge/Mission-B3--1%20%C2%B7%20185015-222222)
![Cloud](https://img.shields.io/badge/Cloud-OCI%20ap--seoul--1%20(AWS%20대체)-C74634)
![Status](https://img.shields.io/badge/상태-실측%20전%20초안%20·%20리소스%200개-FFB000)
![Tests](https://img.shields.io/badge/tests-51%20passed-2EA44F)
![Shell](https://img.shields.io/badge/scripts-bash%20·%20oci%20CLI-4EAA25?logo=gnubash&logoColor=white)
![Bonus](https://img.shields.io/badge/Bonus-2번%20절차서만(⏳)%20·%201번%20안%20함-6A6A6A)

AI/SW 기초 · 클라우드와 AI API

<img src="docs/architecture.png" alt="B3-1 아키텍처 — VCN·퍼블릭 서브넷·인터넷 게이트웨이·라우트 테이블·NSG·인스턴스와 트래픽 흐름" width="760">

</div>

---

## 🧒 쉽게 말하면

> 클라우드에 **아파트 단지(VCN)** 를 하나 분양받는다. 단지 안에 **동(서브넷)** 을 하나 짓고, 그 동에 **우리 집(인스턴스)** 을 들인다.
> 바깥 도로와 단지를 잇는 **정문(인터넷 게이트웨이)** 을 달고, 단지 입구에 **「바깥으로 가려면 정문으로」 안내판(라우트 테이블)** 을 세운다.
> 경비실(**NSG**)에는 「손님은 **80번 현관(웹)** 으로만, **22번 뒷문(관리용 SSH)** 은 **집주인 얼굴(내 IP)** 만」이라고 적어 둔다.
> 관리사무소 열쇠(**IAM**)는 「이 단지 안에서 네트워크와 집만 손볼 수 있는 열쇠」만 준다 — 금고(Object Storage)·창고(DB) 열쇠는 안 준다.
> 다 쓰면 **들인 순서의 반대로** 하나씩 빼서 관리비(과금)가 안 나오게 한다.

| 비유 | OCI 이름 | 원문(AWS) 이름 | 이 저장소에서 |
|---|---|---|---|
| 🏘️ 아파트 단지 | VCN | VPC | `b31-vcn` 10.0.0.0/16 |
| 🏢 동 | 퍼블릭 서브넷 | Public Subnet | `b31-subnet-public` 10.0.1.0/24 |
| 🚪 단지 정문 | Internet Gateway | Internet Gateway | `b31-igw` |
| 🧭 길 안내판 | 라우트 테이블 | Route Table | `b31-rt-public` — `0.0.0.0/0 → b31-igw` |
| 🛡️ 경비실 명부 | NSG(네트워크 보안 그룹) | Security Group | `b31-nsg-web` — 80 모두, 22 내 IP만 |
| 🔒 우리 집 현관 잠금 | VM 안 iptables | (AWS Ubuntu 에는 기본으로 없다) | cloud-init 이 80 을 연다 — **OCI 함정** |
| 🏠 우리 집 | Compute 인스턴스 | EC2 | `b31-web` (Always Free micro, Ubuntu 24.04) |
| 🔑 관리사무소 열쇠 | IAM 그룹 + 정책 | IAM 사용자/역할 + 정책 | `b31-operators` + [`iam/policy.txt`](iam/policy.txt) |

> [!TIP]
> **처음이면 [준비물](#-준비물) → [따라 하기](#-따라-하기) 두 절만 보면 된다.** 따라 하기 1~5단계는 **돈도 계정도 없이** 내 컴퓨터에서 끝나는 리허설이고,
> 6단계부터가 실제 클라우드다. 그 아래 0~6절은 과제 채점용 기록이다.

> [!IMPORTANT]
> **이 저장소는 실측 전 초안이다.** 사용자 결정으로 원문의 AWS 대신 **OCI(Oracle Cloud)** 를 쓰고, 이번 단계에서는 클라우드 리소스를 **하나도 만들지 않았다**.
> 대신 실측 때 그대로 쓸 준비물(cloud-init·프로비저닝·정리·검증 스크립트, 최소권한 정책, 다이어그램, 보고서 틀)을 만들고 **로컬에서 확인할 수 있는 만큼** 확인했다.
> 클라우드에서만 나오는 출력·IP·스크린샷 자리는 전부 **⏳** 로 비워 두었다 — 지어낸 출력은 없다.

## 📚 목차
- 처음 하는 사람: [쉽게 말하면](#-쉽게-말하면) · [준비물](#-준비물) · [따라 하기](#-따라-하기) · [용어 사전](#-용어-사전)
- 과제 기록: [0. AWS → OCI 대응표](#0-클라우드-선택--aws-대신-oci) · [1. 네트워크](#1-네트워크-구성) · [2. 컴퓨트·웹 서버](#2-컴퓨트-및-웹-서버-배포) · [3. 보안 그룹](#3-접근-제어보안-그룹--nsg) · [4. IAM](#4-권한iam-최소권한) · [5. 외부 접속 검증](#5-외부-접속-검증--선택-b) · [6. 과금 방지](#6-운영-안정성과금-방지) · [최종 결과물](#-최종-결과물-4가지) · [테스트](#-테스트) · [보너스](#-보너스) · [설명](#-설명) · [파일 구성](#-파일-구성)

## 🧰 준비물
리허설(1~5단계)은 아래 표의 위 네 줄만 있으면 된다. 클라우드(6단계~)는 아래 세 줄이 더 필요하다.

| 필요한 것 | 어떻게 확인하나 | 없으면 |
|---|---|---|
| 💻 컴퓨터 1대 | Windows · macOS · Linux 아무거나 | — |
| ⌨️ 터미널(글자로 명령을 치는 창) | Windows: 시작 메뉴에서 `Git Bash` 검색 · macOS: `⌘ + Space` → `터미널` · Linux: `Ctrl + Alt + T` | Windows 는 [Git for Windows](https://git-scm.com/download/win) 를 설치하면 **Git Bash** 가 생긴다(스크립트가 bash 라 PowerShell 로는 안 된다) |
| 🐚 bash · curl | 터미널에 `bash --version` 과 `curl --version` → 버전 숫자가 나오면 OK | macOS·Linux·Git Bash 에 이미 들어 있다 |
| 🐍 Python 3.8 이상 (테스트·리허설용) | `python3 --version`(Windows 는 `python --version`) → `Python 3.12.4` 처럼 3.8 이상 | [python.org](https://www.python.org/downloads/) 에서 설치. Windows 는 첫 화면의 **「Add python.exe to PATH」를 꼭 체크** |
| 📧 이메일 · 📱 휴대폰 · 💳 해외 결제 카드 | OCI 가입 때 본인 확인용(카드는 소액 승인 후 취소 — Free Tier 는 청구 안 됨) | 카드가 없으면 OCI 가입이 막힌다 |
| 📲 인증 앱 | OCI 로그인 2단계 인증(MFA)용 — `Oracle Mobile Authenticator` 또는 다른 OTP 앱 | 앱스토어에서 설치 |
| 🔑 SSH 키 | 터미널에 `ssh -V` → `OpenSSH_…` 가 나오면 키를 만들 수 있다(11단계) | macOS·Linux·Git Bash 에 이미 들어 있다 |

- 이 저장소의 스크립트는 **bash** 로 쓴다. 파이썬 라이브러리 설치(`pip install`)는 한 번도 하지 않는다 — 테스트는 파이썬 표준 기능만 쓴다.
- `oci` 명령(OCI CLI)은 **내 컴퓨터에 설치하지 않아도 된다.** 클라우드 단계는 콘솔(웹 화면) 클릭으로 하고, 명령으로 하고 싶으면 OCI 콘솔 안의 **Cloud Shell**(oci 가 이미 깔린 브라우저 터미널)을 쓴다.
- 이 문서의 명령은 macOS·Linux 기준으로 `python3` 라고 썼다. **Windows 에서는 `python3` 대신 `python` 이라고 친다.**

## 🚶 따라 하기
각 단계는 **칠 것 → 👀 나와야 하는 것 → 💬 무슨 뜻 → 🆘 안 되면** 순서다. 👀 는 세 종류로 나눴다 —
**로컬 단계**는 이 PC 에서 실제로 돌려 받은 출력, **콘솔 단계**는 화면에서 확인할 상태, **클라우드 출력**은 ⏳(실측 전이라 비워 둠).

**A. 내 컴퓨터에서 리허설 — 돈 0원, 계정 없이, 10분**

1. **파일을 받고 그 폴더로 들어간다.** GitHub 저장소에서 초록색 **[Code] → [Download ZIP]** → 압축을 푼다(지금은 올리기 전 초안이라 주소는 올린 뒤 들어간다).
   터미널에 `cd ` 까지 치고(뒤에 빈칸) 압축 푼 폴더를 창으로 끌어다 놓은 뒤 Enter. 파일 목록을 본다.
   ```bash
   # 파일 목록 보기
   ls
   ```
   👀 아래 다섯 이름이 보이면 성공이다.
   ```text
   docs  iam  README.md  scripts  tests
   ```
   🆘 `scripts` 가 안 보이면 다른 폴더에 있는 것이다. 압축 푼 폴더를 다시 끌어다 놓는다.

2. **테스트를 돌린다.** 스크립트·설정·정책이 원문 규칙(80 만 전체 공개, 22 는 내 IP, 관리자 권한 없음 …)을 지키는지 51가지를 확인한다. 클라우드에는 아무것도 보내지 않는다.
   ```bash
   # 테스트 실행 (Windows 는 python -m unittest)
   python3 -m unittest
   ```
   👀 마지막 세 줄이 이렇게 나오면 성공이다(시간 숫자는 컴퓨터마다 다르다).
   ```text
   Ran 51 tests in 6.377s

   OK
   ```
   💬 가짜 `oci` 명령(테스트 폴더의 `tests/fake_bin/oci`)으로 「만들기 → 지우기」를 끝까지 흉내 내고, 가짜 웹 서버로 검증 스크립트까지 돌려 본 것이다.
   🆘 `ruby` 가 없으면 cloud-init YAML 파싱 테스트 몇 개가 `skipped` 로 나온다 — 실패가 아니다.

3. **클라우드에 무엇을 만들지 미리 본다.** `--my-ip` 에는 SSH 를 열어 줄 IP 를 넣는다. 지금은 문서용 예시 주소 `203.0.113.7` 을 쓴다.
   ```bash
   # 미리보기 — oci 를 부르지 않는다. 아무것도 만들지 않는다
   bash scripts/provision.sh infra --my-ip 203.0.113.7
   ```
   👀 단계 제목이 이 순서로 나오고, 각 제목 밑에 `+ oci …` 명령이 찍힌다.
   ```text
   미리보기 — 아무것도 만들지 않는다. 실제로 만들려면 --apply

   == 0 구획 codyssey-aio-b31 의 OCID 찾기
   == 1/9 가용 도메인·Ubuntu 24.04 이미지 고르기
   == 2/9 VCN(= AWS VPC) 10.0.0.0/16
   == 3/9 인터넷 게이트웨이(= AWS IGW) — VCN 에 붙인다
   == 4/9 라우트 테이블 — 0.0.0.0/0 → IGW
   == 5/9 빈 보안 목록 — 기본 보안 목록(22 를 0.0.0.0/0 에 연다) 대신 붙인다. 규칙은 NSG 한 곳에만
   == 6/9 퍼블릭 서브넷 10.0.1.0/24 — 위 라우트 테이블·빈 보안 목록 연결
   == 7/9 NSG(= AWS 보안 그룹) — 80 은 모두, 22 는 203.0.113.7/32 만, 나가는 건 모두
   == 8/9 인스턴스(= AWS EC2) VM.Standard.E2.1.Micro — cloud-init 이 nginx 를 깐다
   == 9/9 공인 IP 확인
   ```
   <details><summary>전체 출력 펼치기 (실제 출력 그대로)</summary>

   ```text
   미리보기 — 아무것도 만들지 않는다. 실제로 만들려면 --apply

   == 0 구획 codyssey-aio-b31 의 OCID 찾기
   + oci --region ap-seoul-1 iam compartment list --compartment-id '<TENANCY_OCID>' --name codyssey-aio-b31 --lifecycle-state ACTIVE --query 'data[0].id' --raw-output

   == 1/9 가용 도메인·Ubuntu 24.04 이미지 고르기
   + oci --region ap-seoul-1 iam availability-domain list --compartment-id '<COMPARTMENT_ID>' --query 'data[0].name' --raw-output
   + oci --region ap-seoul-1 compute image list --compartment-id '<COMPARTMENT_ID>' --operating-system 'Canonical Ubuntu' --operating-system-version 24.04 --shape VM.Standard.E2.1.Micro --sort-by TIMECREATED --sort-order DESC --query 'data[0].id' --raw-output

   == 2/9 VCN(= AWS VPC) 10.0.0.0/16
   + oci --region ap-seoul-1 network vcn create --compartment-id '<COMPARTMENT_ID>' --cidr-blocks '["10.0.0.0/16"]' --display-name b31-vcn --dns-label b31vcn --freeform-tags '{"project":"codyssey-aio-b31"}' --wait-for-state AVAILABLE --query data.id --raw-output

   == 3/9 인터넷 게이트웨이(= AWS IGW) — VCN 에 붙인다
   + oci --region ap-seoul-1 network internet-gateway create --compartment-id '<COMPARTMENT_ID>' --vcn-id '<VCN_ID>' --is-enabled true --display-name b31-igw --freeform-tags '{"project":"codyssey-aio-b31"}' --wait-for-state AVAILABLE --query data.id --raw-output

   == 4/9 라우트 테이블 — 0.0.0.0/0 → IGW
   + oci --region ap-seoul-1 network route-table create --compartment-id '<COMPARTMENT_ID>' --vcn-id '<VCN_ID>' --display-name b31-rt-public --route-rules '[{"destination":"0.0.0.0/0","destinationType":"CIDR_BLOCK","networkEntityId":"<IGW_ID>"}]' --freeform-tags '{"project":"codyssey-aio-b31"}' --wait-for-state AVAILABLE --query data.id --raw-output

   == 5/9 빈 보안 목록 — 기본 보안 목록(22 를 0.0.0.0/0 에 연다) 대신 붙인다. 규칙은 NSG 한 곳에만
   + oci --region ap-seoul-1 network security-list create --compartment-id '<COMPARTMENT_ID>' --vcn-id '<VCN_ID>' --display-name b31-sl-empty --ingress-security-rules '[]' --egress-security-rules '[]' --freeform-tags '{"project":"codyssey-aio-b31"}' --wait-for-state AVAILABLE --query data.id --raw-output

   == 6/9 퍼블릭 서브넷 10.0.1.0/24 — 위 라우트 테이블·빈 보안 목록 연결
   + oci --region ap-seoul-1 network subnet create --compartment-id '<COMPARTMENT_ID>' --vcn-id '<VCN_ID>' --cidr-block 10.0.1.0/24 --display-name b31-subnet-public --dns-label pub --route-table-id '<RT_ID>' --security-list-ids '["<SL_ID>"]' --prohibit-public-ip-on-vnic false --freeform-tags '{"project":"codyssey-aio-b31"}' --wait-for-state AVAILABLE --query data.id --raw-output

   == 7/9 NSG(= AWS 보안 그룹) — 80 은 모두, 22 는 203.0.113.7/32 만, 나가는 건 모두
   + oci --region ap-seoul-1 network nsg create --compartment-id '<COMPARTMENT_ID>' --vcn-id '<VCN_ID>' --display-name b31-nsg-web --freeform-tags '{"project":"codyssey-aio-b31"}' --wait-for-state AVAILABLE --query data.id --raw-output
   + oci --region ap-seoul-1 network nsg rules add --nsg-id '<NSG_ID>' --security-rules '[{"direction":"INGRESS","protocol":"6","source":"0.0.0.0/0","sourceType":"CIDR_BLOCK","tcpOptions":{"destinationPortRange":{"min":80,"max":80}},"description":"HTTP from anywhere"},{"direction":"INGRESS","protocol":"6","source":"203.0.113.7/32","sourceType":"CIDR_BLOCK","tcpOptions":{"destinationPortRange":{"min":22,"max":22}},"description":"SSH from my IP only"},{"direction":"EGRESS","protocol":"all","destination":"0.0.0.0/0","destinationType":"CIDR_BLOCK","description":"outbound for apt and curl"}]'

   == 8/9 인스턴스(= AWS EC2) VM.Standard.E2.1.Micro — cloud-init 이 nginx 를 깐다
   + oci --region ap-seoul-1 compute instance launch --compartment-id '<COMPARTMENT_ID>' --availability-domain '<AD>' --shape VM.Standard.E2.1.Micro --image-id '<IMAGE_ID>' --subnet-id '<SUBNET_ID>' --nsg-ids '["<NSG_ID>"]' --assign-public-ip true --display-name b31-web --hostname-label web --ssh-authorized-keys-file ~/.ssh/b31.pub --user-data-file scripts/cloud-init.yaml --freeform-tags '{"project":"codyssey-aio-b31"}' --wait-for-state RUNNING --query data.id --raw-output

   == 9/9 공인 IP 확인
   + oci --region ap-seoul-1 compute instance list-vnics --instance-id '<INSTANCE_ID>' --query 'data[0]."public-ip"' --raw-output

   다음: 2~5분 뒤(cloud-init 이 nginx 를 까는 시간) bash scripts/verify.sh <PUBLIC_IP>
   ```
   </details>

   💬 `<VCN_ID>` 처럼 꺾쇠로 감싼 자리는 「앞 단계에서 만들어진 번호가 들어갈 곳」이다. 실제로 돌리면(`--apply`) 진짜 번호(OCID)로 채워진다.
   일부러 SSH 를 전 세계에 열어 보면 스크립트가 거부한다:
   ```bash
   # 0.0.0.0/0 = 전 세계. 원문 보안 제약 위반이라 막혀야 한다
   bash scripts/provision.sh infra --my-ip 0.0.0.0/0
   ```
   👀 오류와 함께 멈추면 성공이다.
   ```text
   미리보기 — 아무것도 만들지 않는다. 실제로 만들려면 --apply
   오류: --my-ip 대역은 /16~/32 만 허용한다(지금 /0) — SSH 를 넓게 열지 않는다
   ```

4. **검증 스크립트를 내 컴퓨터에서 리허설한다.** 클라우드 nginx 대신 파이썬 내장 웹 서버로 `/health` 에 `OK` 를 돌려주는 가짜 서버를 18080 번 포트에 잠깐 띄운다.
   ```bash
   # 가짜 사이트 파일 두 개 만들기
   mkdir -p /tmp/b31-site && printf 'OK\n' > /tmp/b31-site/health && printf '<title>Hello Cloud</title>\n' > /tmp/b31-site/index.html
   # 가짜 서버를 뒤에서 켜고(&) 1초 기다린 뒤 검증 → 서버 끄기
   python3 -m http.server 18080 --bind 127.0.0.1 --directory /tmp/b31-site 2>/dev/null &
   sleep 1
   bash scripts/verify.sh 127.0.0.1:18080
   kill %1
   ```
   👀 두 줄 다 `[PASS]` 면 성공이다(날짜·시각은 다르다).
   ```text
   검증 대상: http://127.0.0.1:18080 (2026-10-21 21:32:46 KST)
   [PASS] (B) GET /health → 200, 본문 "OK"
   [PASS] (A) GET / → 200 <title>Hello Cloud</title>
   결과: 2/2 통과
   ```
   서버를 끈 뒤 한 번 더 돌리면 「연결 실패」가 나와야 한다 — 클라우드에서 80 이 막혔을 때 보게 될 화면이다.
   ```bash
   # 서버가 꺼진 상태에서 다시 검증
   bash scripts/verify.sh 127.0.0.1:18080
   ```
   👀 이렇게 FAIL 이 나오고 종료 코드가 1 이다.
   ```text
   검증 대상: http://127.0.0.1:18080 (2026-10-21 21:32:46 KST)
   [FAIL] (B) GET /health → 연결 실패(타임아웃·거부) — NSG 80·VM iptables·nginx 순으로 본다(docs/troubleshooting.md)
   [FAIL] (A) GET / → 000 (기대: 200)
   결과: 0/2 통과
   ```
   🆘 `Address already in use` 가 나오면 18080 을 다른 프로그램이 쓰는 것이다. 두 군데의 `18080` 을 `18081` 로 바꿔서 다시 한다. 끝나면 `rm -rf /tmp/b31-site` 로 치운다.

5. **정리 순서도 미리 본다.** 만든 순서의 정확한 역순으로 지운다.
   ```bash
   # 미리보기 — 아무것도 지우지 않는다
   bash scripts/cleanup.sh infra
   ```
   👀 단계 제목이 `1/10 인스턴스 종료` → `2/10 부트 볼륨 … [] 여야 한다` → `3/10 예약 공인 IP` → `4/10 NSG` → `5/10 서브넷` → `6/10 보안 목록` → `7/10 라우트 테이블` → `8/10 인터넷 게이트웨이` → `9/10 VCN` → `10/10 태그 … 검색` 순으로 나오면 된다.
   💬 리허설 끝. 여기까지는 돈도 계정도 쓰지 않았다.

**B. 실제 클라우드 — ⏳ 실측 시. 화면 메뉴 이름은 2026-10 콘솔 기준(영어 화면)이고, 바뀌었으면 실측 때 스크린샷으로 고친다**

6. **OCI 에 가입한다(관리자 계정이 생긴다).** 브라우저로 [oracle.com/cloud/free](https://www.oracle.com/cloud/free/) → **Start for free**.
   국가 `South Korea`, 이름, 이메일 → 받은 메일의 인증 링크 → 비밀번호, **Cloud Account Name**(테넌시 이름, 로그인 때 쓴다 — 적어 둔다),
   **Home Region = `South Korea Central (Seoul)`** → 주소·휴대폰 → 카드 확인 → 약관 동의.
   👀 확인할 것: 「계정 준비 완료」 메일이 오고, [cloud.oracle.com](https://cloud.oracle.com) 에 Cloud Account Name → 이메일·비밀번호로 들어가면 2단계 인증(MFA) 등록 화면이 나온다. 인증 앱으로 등록한다.
   💬 **홈 리전은 나중에 못 바꾼다.** Always Free 인스턴스는 홈 리전에서만 만들 수 있으니 반드시 서울을 고른다(원문 「서울 리전」 = `ap-seoul-1`).
   🆘 카드 확인에서 막히면 다른 카드로 다시 한다. 가입 승인에 몇 시간 걸리기도 한다.

7. **(관리자) 실습 구획을 만든다.** ☰(왼쪽 위 메뉴) → **Identity & Security** → **Compartments** → **Create Compartment**.
   Name `codyssey-aio-b31`, Description `B3-1 실습 구획`, Parent Compartment = root(테넌시 이름) → **Create Compartment**.
   👀 확인할 것: 목록에 `codyssey-aio-b31` 이 **Active** 로 보인다.
   💬 구획은 「이 실습 물건만 담는 상자」다. 권한도 이 상자 안으로만 묶고, 끝나면 상자째 지운다.

8. **(관리자) 실습 그룹과 실습 사용자를 만든다.** ☰ → **Identity & Security** → **Domains** → **Default domain** → **User management** 탭.
   - **Groups → Create group**: Name `b31-operators` → Create.
   - **Users → Create user**: 이름, Username/Email(예: `내메일+b31@gmail.com` — 다른 메일함이 없으면 `+별칭` 을 쓴다), **Groups 에서 `b31-operators` 만 체크** → Create.
   👀 확인할 것: 사용자 상세의 Groups 에 `b31-operators` **하나만** 있고 `Administrators` 는 **없다**. 실습 사용자 메일함에 활성화 메일이 온다.
   💬 원문 「루트 계정 쓰지 않기·관리자 권한 주지 않기」를 여기서 지킨다. 관리자 계정은 7~9단계(그리고 마지막 정리)에만 쓴다.

9. **(관리자) 최소권한 정책을 붙인다.** 먼저 내 컴퓨터에서 붙여 넣을 문장만 뽑는다.
   ```bash
   # iam/policy.txt 에서 '#' 설명 줄과 빈 줄을 뺀다
   grep -v '^#' iam/policy.txt | grep .
   ```
   👀 아래 여섯 줄이 나온다(실제 출력).
   ```text
   Allow group b31-operators to inspect compartments in tenancy
   Allow group b31-operators to manage virtual-network-family in compartment codyssey-aio-b31
   Allow group b31-operators to manage instance-family in compartment codyssey-aio-b31
   Allow group b31-operators to use volume-family in compartment codyssey-aio-b31
   Allow group b31-operators to use cloud-shell in tenancy
   Allow group b31-operators to use cloud-shell-public-network in tenancy
   ```
   콘솔 ☰ → **Identity & Security** → **Policies** → 왼쪽 Compartment 를 **root** 로 → **Create Policy** → Name `b31-least-privilege` → **Show manual editor** 를 켜고 위 여섯 줄을 붙여 넣기 → **Create**.
   👀 확인할 것: 정책 상세에 문장 6개가 보인다. 오류 `group b31-operators not found` 가 나면 8단계를 먼저 한다.
   💬 「네트워크·인스턴스는 **이 구획 안에서만** 만들고 지울 수 있다. 나머지 테넌시 전체에서는 **구획 이름 보기와 Cloud Shell** 만 된다」는 뜻이다. 자세한 근거는 [4절](#4-권한iam-최소권한).

10. **실습 사용자로 바꿔 들어간다.** 관리자는 로그아웃 → 8단계 활성화 메일의 링크로 실습 사용자 비밀번호를 정하고 MFA 등록 → 로그인.
    오른쪽 위 **리전**이 `South Korea Central (Seoul)` 인지, 각 목록 화면 왼쪽 **Compartment** 가 `codyssey-aio-b31` 인지 확인한다.
    👀 확인할 것: ☰ → Identity & Security → Policies 를 열면 권한이 없어 목록이 비거나 거부된다 — 관리자 권한이 **없다**는 증거다.

11. **내 PC 에서 SSH 키를 만들고 내 공인 IP 를 확인한다.**
    ```bash
    # SSH 키 한 쌍 만들기 — 비밀번호(passphrase)는 원하면 넣는다. ~/.ssh/b31(개인키)·b31.pub(공개키)가 생긴다
    ssh-keygen -t ed25519 -f ~/.ssh/b31 -C b31
    # 내 공인 IP — 숫자 4묶음이 하나 나온다
    curl -s https://checkip.amazonaws.com
    ```
    👀 키 파일 두 개가 생기고(`ls ~/.ssh/b31*`), IP 는 `203.0.113.7` 같은 **모양**의 숫자다(여기 적은 건 문서용 예시 주소. 실제 값은 README 에 올리지 않는다).
    💬 **개인키(`b31`)는 다시 발급할 수 없다고 생각하고** 잘 둔다. 클라우드에는 공개키(`b31.pub`)만 올린다. 와이파이를 바꾸면 내 IP 도 바뀐다 — 그러면 15단계 22번 규칙을 고친다.

12. **VCN(= VPC) 을 만든다.** ☰ → **Networking** → **Virtual cloud networks** → **Create VCN**(⚠ 「Start VCN Wizard」 말고).
    Name `b31-vcn`, Compartment `codyssey-aio-b31`, IPv4 CIDR Blocks `10.0.0.0/16`, DNS label `b31vcn` → **Create VCN**.
    👀 확인할 것: 상태 **Available**.
    💬 마법사(Wizard)는 사설 서브넷·NAT Gateway·Service Gateway 까지 같이 만들어 정리할 게 늘어난다. 원문은 퍼블릭 서브넷 1개만 요구한다.

13. **인터넷 게이트웨이를 붙인다.** `b31-vcn` 상세 → **Gateways**(또는 Internet Gateways) → **Create Internet Gateway** → Name `b31-igw` → Create.
    👀 확인할 것: `b31-igw` 가 **Available**.

14. **라우트 테이블에 「바깥은 정문으로」를 적는다.** `b31-vcn` 상세 → **Route Tables** → **Create Route Table** → Name `b31-rt-public` → **+ Another Route Rule**:
    Target Type `Internet Gateway`, Destination CIDR Block `0.0.0.0/0`, Target `b31-igw` → Create.
    👀 확인할 것: 규칙 1개 — `0.0.0.0/0 → b31-igw`.

15. **빈 보안 목록과 NSG 를 만든다.**
    - `b31-vcn` 상세 → **Security Lists** → **Create Security List** → Name `b31-sl-empty`, 수신·송신 규칙 줄이 미리 있으면 전부 지우고 → Create.
    - `b31-vcn` 상세 → **Network Security Groups** → **Create Network Security Group** → Name `b31-nsg-web` → Next → 규칙 세 줄:

    | Direction | Source/Destination | Protocol | 포트 | 뜻 |
    |---|---|---|---|---|
    | Ingress | CIDR `0.0.0.0/0` | TCP | Destination Port `80` | 웹은 누구나 |
    | Ingress | CIDR `내IP/32`(11단계 값) | TCP | Destination Port `22` | SSH 는 나만 |
    | Egress | CIDR `0.0.0.0/0` | All Protocols | — | 나가는 건 모두(apt·curl) |

    👀 확인할 것: NSG 규칙이 정확히 3줄. **`0.0.0.0/0` + All Protocols 인 Ingress 줄은 없어야 한다**(원문 금지).
    💬 VCN 에 자동으로 생기는 **Default Security List 에는 22 를 `0.0.0.0/0` 에 여는 규칙**이 있다. OCI 는 보안 목록과 NSG 를 **합쳐서** 적용하므로, 서브넷이 기본 목록을 쓰면 NSG 에서 22 를 내 IP 로 막아도 소용없다. 그래서 빈 목록을 따로 만들었다([트러블슈팅 사례 2](docs/troubleshooting.md)).

16. **퍼블릭 서브넷을 만든다.** `b31-vcn` 상세 → **Subnets** → **Create Subnet**:
    Name `b31-subnet-public`, Subnet Type `Regional`, IPv4 CIDR `10.0.1.0/24`, Route Table `b31-rt-public`, Subnet Access **Public Subnet**,
    DNS label `pub`, Security Lists 에서 **Default Security List 를 빼고 `b31-sl-empty` 만** → Create Subnet.
    👀 확인할 것: 서브넷 상세에 Route Table `b31-rt-public`, Security Lists `b31-sl-empty` 하나.

17. **인스턴스(= EC2) 를 만든다.** ☰ → **Compute** → **Instances** → **Create instance**:
    - Name `b31-web`, Compartment `codyssey-aio-b31`
    - **Image** → Change image → **Ubuntu** → `Canonical Ubuntu 24.04` → Select
    - **Shape** → Change shape → Virtual machine → **Specialty and previous generation** → `VM.Standard.E2.1.Micro`(**Always Free-eligible** 표시 확인) → Select
    - **Networking** → Existing VCN `b31-vcn`, Subnet `b31-subnet-public`, **Use network security groups** 체크 → `b31-nsg-web`, **Automatically assign public IPv4 address** 켜기
    - **Add SSH keys** → Upload public key files → `~/.ssh/b31.pub`
    - **Boot volume** → 기본값(50GB — OCI 최소 크기, Always Free 합계 200GB 안)
    - **Show advanced options** → **Management** → Initialization script → **Choose cloud-init script file** → 이 저장소의 [`scripts/cloud-init.yaml`](scripts/cloud-init.yaml)
    - **Create**

    👀 확인할 것: 상태가 **Provisioning → Running**, 상세 화면 **Public IP address** 에 숫자가 생긴다. ⏳ 실제 연동 시 이 자리 — 인스턴스 상세 스크린샷.
    💬 cloud-init 이 첫 부팅 때 nginx 설치, `/health` 설정, **VM 안 iptables 에 80 허용**을 알아서 한다. Running 이 된 뒤 **2~5분** 기다린다.
    🆘 `Out of host capacity` 면 Placement 의 다른 Availability Domain 으로 다시 해 본다. 같은 일을 명령 한 줄로 하려면 아래 NOTE.

18. **SSH 로 들어가 인스턴스 안을 본다.**
    ```bash
    # 내 PC 에서 — <공인IP> 는 17단계에서 본 숫자
    ssh -i ~/.ssh/b31 ubuntu@<공인IP>
    # 여기부터 인스턴스 안: 첫 부팅 자기 점검 기록, localhost 200, 바깥으로 나가기
    cat /var/log/b31-selfcheck.log
    curl -s -o /dev/null -w '%{http_code}\n' http://localhost
    curl -s -o /dev/null -w '%{http_code}\n' https://example.com
    ```
    👀 ⏳ 실제 연동 시 이 자리 — `active`, `localhost / -> 200`, `OK`, `outbound … -> 200`, iptables 목록에서 80 ACCEPT 가 REJECT 보다 위.
    🆘 SSH 가 시간 초과면 내 IP 가 바뀌었는지(11단계 다시) 보고 NSG 22 규칙을 고친다. 첫 질문 `Are you sure you want to continue connecting` 에는 `yes`.

19. **밖에서 검증한다(제출 방식 B).** 내 PC 의 저장소 폴더에서 친다.
    ```bash
    # 외부 (B) /health·(A) / 검사 + SSH 로 인스턴스 안 4가지 검사
    bash scripts/verify.sh <공인IP> --ssh ~/.ssh/b31
    ```
    👀 ⏳ 실제 연동 시 이 자리 — `[PASS]` 7줄과 `결과: 7/7 통과`. 4단계 리허설과 같은 모양이다.
    브라우저로 `http://<공인IP>/health` 를 열어 `OK` 가 보이는 화면을 캡처해 `docs/screenshots/health.png` 로 저장한다(⏳).
    🆘 `[FAIL] … 연결 실패` 면 [트러블슈팅 사례 1](docs/troubleshooting.md) 의 순서(NSG → 라우트 → VM iptables → nginx)대로 본다.

20. **다 했으면 바로 정리한다.** [정리 체크리스트](docs/cleanup-checklist.md) 를 위에서부터 하나씩 지우고 칸에 근거를 적는다.
    콘솔에서는 인스턴스 **Terminate** 때 **「Permanently delete the attached boot volume」 체크**를 꼭 켠다. 그다음 VCN 상세에서 NSG → 서브넷 → 보안 목록 → 라우트 테이블 → IGW → VCN 순으로 지운다.
    관리자로 다시 들어가 정책 → 사용자·그룹 → 구획을 지우고, ☰ → **Billing & Cost Management** → **Cost Analysis** 에서 금액이 0 인지 본다.
    👀 ⏳ 실제 연동 시 이 자리 — 체크리스트 16칸이 전부 `[x]`, Cost Analysis 스크린샷.

> [!NOTE]
> **12~17단계를 명령 한 번으로** — 실습 사용자로 콘솔 오른쪽 위 **Cloud Shell**(`>_` 아이콘)을 열고, 이 저장소를 올린 뒤(`git clone` 또는 Cloud Shell 메뉴의 Upload)
> `bash scripts/provision.sh infra --my-ip <내IP> --ssh-key <공개키 경로>` 로 먼저 미리보고, 맞으면 끝에 `--apply` 를 붙인다. 만든 번호(OCID)는 `.b31-state.env` 에 남고,
> 정리는 `bash scripts/cleanup.sh infra --apply` 가 그 파일을 읽어 역순으로 지운다. 관리자 단계(7·9)는 `provision.sh iam`, 고정 IP 가 필요하면 `provision.sh reserve-ip`.
> **주의**: Cloud Shell 의 IP 는 내 PC IP 가 아니다. `--my-ip` 에는 11단계에서 **내 PC** 로 확인한 값을 넣는다.

---

## 0. 클라우드 선택 — AWS 대신 OCI
> 🧒 같은 아파트를 다른 건설사(Oracle)에서 짓는다. 방 이름만 다르고 구조는 같다.

원문은 AWS 서울 리전을 지정하지만 **사용자 결정으로 OCI 를 쓴다.** 원문 요구 하나하나를 OCI 의 같은 역할로 옮겼다.

| 원문 요구(AWS) | OCI 대응 | 이 저장소의 값 | 차이·주의 |
|---|---|---|---|
| 서울 리전 `ap-northeast-2` | 서울 리전 **`ap-seoul-1`** (South Korea Central) | `REGION=ap-seoul-1` | 가입 때 **홈 리전**으로 골라야 Always Free 인스턴스를 만든다 |
| VPC | **VCN** | `b31-vcn` 10.0.0.0/16 | — |
| Public Subnet | **퍼블릭 서브넷**(Subnet Access = Public) | `b31-subnet-public` 10.0.1.0/24 | OCI 서브넷은 AZ 가 아니라 리전 단위(Regional)로 만든다 |
| Internet Gateway | **Internet Gateway** | `b31-igw` | — |
| Route Table `0.0.0.0/0 → IGW` | **Route Table** 같은 규칙 | `b31-rt-public` | — |
| Security Group | **NSG**(Network Security Group) | `b31-nsg-web`: 80←`0.0.0.0/0`, 22←`내IP/32`, OUT all | OCI 는 **보안 목록 ∪ NSG** 로 적용 → 기본 보안 목록(22 전체 공개)을 빼고 **빈 보안 목록** `b31-sl-empty` 를 붙였다 |
| (해당 없음) | **VM 안 iptables** | cloud-init runcmd 1·2 | ⚠ **OCI 고유 함정**: Oracle 제공 Ubuntu 이미지는 `rules.v4` 에 기본 `REJECT` 가 있어 NSG 만 열어서는 80 이 안 열린다 |
| IAM 사용자/역할 + 정책 | **IAM 사용자 + 그룹 + 정책**(Identity Domain) | 사용자 `b31-operator` ∈ 그룹 `b31-operators`, 정책 [`iam/policy.txt`](iam/policy.txt) | 실습 구획 `codyssey-aio-b31` 한정 `manage instance-family`·`manage virtual-network-family` + 필요한 읽기만 |
| AdministratorAccess 금지 | **Administrators 그룹에 넣지 않기** | 8단계 확인 항목 | — |
| 루트 계정 미사용 | 가입 계정(테넌시 관리자)은 IAM 준비·정리에만 | 7~9·20단계 | OCI 에 AWS 식 「루트 사용자」는 없고 가입 계정이 Administrators 그룹이다 |
| EC2 t2/t3.micro | **Compute 인스턴스 `VM.Standard.E2.1.Micro`** | Always Free(AMD 1 OCPU·1GB) | 1GB 메모리라 nginx 정적 서빙엔 충분 |
| Ubuntu LTS | **Canonical Ubuntu 24.04** | `UBUNTU_VERSION=24.04` | 기본 사용자 `ubuntu` |
| EBS 8~10GiB | **부트 볼륨** 기본 50GB | 콘솔 기본값 | OCI 부트 볼륨 **최소가 50GB** 라 8~10GiB 로 못 줄인다. Always Free 합계 200GB 안 |
| Elastic IP | **Reserved Public IP** | (선택) `provision.sh reserve-ip` → `b31-ip` | 기본은 임시(ephemeral) 공인 IP. 예약 IP 를 만들면 정리 대상에 추가 |
| 키페어 1개 | **SSH 키** 1쌍(내 PC 에서 생성, 공개키만 업로드) | `~/.ssh/b31`, `b31.pub` | — |
| Billing Dashboard | **Billing & Cost Management → Cost Analysis** | 20단계 | — |
| 프리 티어 | **Always Free + Free Tier 계정** | — | Pay As You Go 로 올리지 않으면 한도 밖 리소스는 만들어지지 않는다 |

## 1. 네트워크 구성
> 🧒 단지(VCN)를 짓고, 동(서브넷)을 세우고, 정문(IGW)을 달고, 「바깥은 정문으로」 안내판(라우트)을 세운다.

| 원문 요구 | 어떻게 | 어디 | 확인 |
|---|---|---|---|
| VPC 1개 | VCN `b31-vcn` 10.0.0.0/16 | `provision.sh` 2/9 · 따라 하기 12 | 미리보기 ✅ · 실측 ⏳ |
| Public Subnet 1개 | `b31-subnet-public` 10.0.1.0/24, `--prohibit-public-ip-on-vnic false` | 6/9 · 16 | `test_security_list_is_empty_…` ✅ · 실측 ⏳ |
| IGW 를 VPC 에 연결 | `internet-gateway create --vcn-id <VCN_ID> --is-enabled true` | 3/9 · 13 | 가짜 oci 로 VCN 번호가 IGW 에 들어가는지 ✅ |
| 라우트 `0.0.0.0/0 → IGW` | `b31-rt-public` 을 서브넷에 연결 | 4/9 · 14 | `test_route_default_to_internet_gateway` ✅ |
| 아웃바운드(예: `curl https://example.com`) | NSG Egress all + 라우트 + 공인 IP | 7/9 · 18 | `verify.sh --ssh` 의 「아웃바운드」 줄 · ⏳ |

외부 요청과 인스턴스의 나가는 요청이 지나는 길을 그리면 이렇다. 들어올 때는 정문(IGW)에서 공인 IP 가 사설 IP 로 바뀌고, 나갈 때는 라우트 테이블이 정문을 가리킨다.

```mermaid
flowchart LR
    U["🌍 인터넷"] -->|"공인 IP :80"| IGW["🚪 IGW"]
    IGW -->|"사설 IP 10.0.1.x"| NSG{"🛡️ NSG<br/>80? 22=내 IP?"}
    NSG -->|"통과"| IPT{"🔒 VM iptables<br/>80 ACCEPT 가<br/>REJECT 보다 위?"}
    NSG -.->|"막힘"| X1["❌ 시간 초과"]
    IPT -->|"통과"| NG["🟢 nginx :80<br/>/health → OK"]
    IPT -.->|"막힘"| X2["❌ No route to host"]
    NG -->|"나가는 요청"| RT["🧭 라우트<br/>0.0.0.0/0 → IGW"] --> IGW
```

## 2. 컴퓨트 및 웹 서버 배포
> 🧒 집(인스턴스)을 들이고, 첫날 이삿짐센터(cloud-init)가 nginx 를 들여놓고 현관 잠금(iptables)을 풀어 둔다.

| 원문 요구 | 어떻게 | 어디 | 확인 |
|---|---|---|---|
| Public Subnet 에 EC2 1대 | `VM.Standard.E2.1.Micro`, Ubuntu 24.04, NSG `b31-nsg-web` | `provision.sh` 8/9 · 따라 하기 17 | `test_instance_is_always_free_micro_with_cloud_init` ✅ · 실측 ⏳ |
| SSH 접속 | 공개키 업로드 + NSG 22←내IP/32 | 11·17·18 | `verify.sh --ssh` 「SSH 접속 성공」 · ⏳ |
| nginx 설치·실행 | cloud-init `packages: [nginx]`, `systemctl enable` + `restart` | [`scripts/cloud-init.yaml`](scripts/cloud-init.yaml) | `test_runcmd_order` ✅ · 실측 ⏳ |
| `curl http://localhost` 200 | 사이트 `b31-web`: `/` = Hello Cloud, `/health` = 200 `OK` | 같은 파일 `write_files` | `/var/log/b31-selfcheck.log` · ⏳ |

cloud-init 이 하는 일은 여섯 가지다(실제 파일 내용 일부). 핵심은 맨 위 두 줄 — **80 허용 규칙을 INPUT 맨 위에 넣고 저장**하는 것이다.

```yaml
runcmd:
  # 1) VM 방화벽: 80 허용 규칙을 INPUT 맨 위에 넣는다 … -C 로 먼저 확인해 두 번 돌아도 겹치지 않는다
  - [sh, -c, "iptables -C INPUT -p tcp --dport 80 -m conntrack --ctstate NEW -j ACCEPT 2>/dev/null || iptables -I INPUT 1 -p tcp --dport 80 -m conntrack --ctstate NEW -j ACCEPT"]
  # 2) 재부팅해도 남도록 /etc/iptables/rules.v4 에 저장
  - [netfilter-persistent, save]
```

- **REJECT 줄 번호를 하드코딩하지 않는다** — 이미지 버전마다 줄 위치가 달라 `-I INPUT 6` 같은 식은 깨진다. 맨 위(1번)에 넣으면 어느 이미지든 REJECT 보다 먼저 검사된다.
- 기본 사이트(`sites-available/default`)를 덮어쓰지 않고 `b31-web` 이라는 새 파일을 쓴다 — nginx 패키지 설치 전에 파일이 먼저 생겨도 충돌이 없다. 기본 사이트는 끈다(둘 다 `default_server` 라 같이 켜면 nginx 가 안 뜬다).
- 로컬 확인: `ruby` 의 표준 YAML 파서로 구조를 읽고, runcmd 의 셸 조각을 `sh -n` 으로 문법 검사한다(`tests/test_config.py`). `nginx -t` 는 이 PC 에 nginx 가 없어 ⏳(18단계 자기 점검 기록이 대신한다).

## 3. 접근 제어(보안 그룹 → NSG)
> 🧒 경비실 명부에 「웹 손님은 누구나 80번, 관리인은 내 얼굴만 22번」 두 줄만 적는다. 「아무나 아무 문」 줄은 절대 안 쓴다.

| 원문 요구 | 이 저장소 | 근거 |
|---|---|---|
| 필요한 포트만 | 수신 규칙 정확히 2줄(80, 22), 둘 다 TCP 한 포트 | `test_nsg_rules_http_world_ssh_my_ip_only` 가 수신 규칙 전부를 「TCP + min=max 한 포트」로 단언 |
| HTTP 80 ← `0.0.0.0/0` | NSG 1번 줄 | 같은 테스트 |
| SSH 22 ← 내 IP | NSG 2번 줄 `내IP/32`, `--my-ip` 는 `/16~/32` 만 받음 | `test_ssh_source_must_be_narrow`: `0.0.0.0/0`·`0.0.0.0`·`10.0.0.0/8`·형식 오류 7가지 전부 exit 2 |
| `0.0.0.0/0` 전체 포트 금지 | 그런 규칙을 만드는 코드가 없고, 테스트가 `0.0.0.0/0` 출발 규칙은 80 만 허용 | 같은 테스트 |
| SSH 소스 제한 유지 | **기본 보안 목록(22 전체 공개)을 서브넷에서 뺐다** — 빈 목록 `b31-sl-empty` | `test_security_list_is_empty_so_default_ssh_rule_is_not_used` · [사례 2](docs/troubleshooting.md) |

> [!WARNING]
> OCI 에서는 **NSG 만 보면 안 된다.** 서브넷의 보안 목록 규칙이 NSG 와 **합집합**으로 적용된다. 콘솔로 할 때 16단계에서 Default Security List 를 꼭 뺀다.

### 3-1. SSH 를 `0.0.0.0/0` 로 열지 않는 다른 방법들 — 비교와 권고

이 저장소는 「22번을 내 IP(`/32`)만」 연다. 그런데 집·사무실·핫스팟마다 IP 가 바뀌면 규칙을 고쳐야 해서 `0.0.0.0/0` 으로 열고 싶어진다. 그 대신 쓸 수 있는 방법 셋을 비교했다.

| 방법 | 어떻게 | 좋은 점 | 나쁜 점 |
|---|---|---|---|
| **내 IP 만 허용**(지금) | NSG 22번 규칙의 출발지를 내 IP 로 | 추가 비용 0, 설정 한 줄, 오프보딩 없음 | IP 가 바뀔 때마다 규칙을 고쳐야 한다 |
| **점프 호스트** | 22번을 점프 호스트 한 대에만 열고, 다른 서버에는 사설 IP 로 점프 호스트를 거쳐 들어간다(`ssh -J`) | 서버마다 22번을 열지 않아도 되고 들어온 기록이 한 곳에 모인다 | 점프 호스트를 한 대 더 띄우고 지켜야 한다(비용·패치). 점프 호스트 자체는 어차피 내 IP 로만 열어야 한다 |
| **VPN**(Site-to-Site · Client VPN) | 서버에 공인 IP 를 아예 두지 않고 VPN 터널로만 들어간다 | 22번을 인터넷에 노출하지 않는다. 가장 강하다 | 구성이 가장 복잡하고 VPN 게이트웨이 비용이 든다. 실습 규모에는 크다 |
| **로드 밸런서 뒤로 숨기기** | 웹 서버의 80번은 로드 밸런서에서만 받고, SSH 는 로드 밸런서가 아니라 별도 경로로 둔다 | 웹 트래픽은 안전해진다 | SSH 를 보호하는 방법이 아니다. 22번은 여전히 따로 정해야 한다 |
| **세션 관리 도구**(OCI: Instance Console Connection / Bastion, AWS: Session Manager) | 22번을 아예 열지 않고 클라우드 콘솔이나 CLI 로 세션을 연다 | 방화벽 규칙이 필요 없고 세션마다 감사 로그가 남는다 | 쓸 수 있는 권한(IAM) 설정이 따로 필요하다 |

**권고** — 이번 실습처럼 서버 한 대를 잠깐 쓸 때는 **내 IP 만 허용**이 적당하다. 비용이 없고 원문이 「22번은 내 IP」를 요구한다.
서버가 여럿이거나 오래 운영한다면 **점프 호스트**나 **세션 관리 도구**로 넘어간다. **VPN** 은 서버를 인터넷에서 완전히 감춰야 할 때다. 어떤 방법이든 `0.0.0.0/0` 로 22번을 여는 것은 그 무엇보다 위험하다.

## 4. 권한(IAM) 최소권한
> 🧒 관리사무소 열쇠를 「이 단지(구획) 안에서 네트워크와 집만」 여는 걸로 깎아서 준다.

정책 원문은 [`iam/policy.txt`](iam/policy.txt)(설명 주석 포함), 붙여 넣을 6줄은 따라 하기 9단계의 실제 출력이다.

| 문장 | 범위 | 왜 필요한가 | 원문 대응 |
|---|---|---|---|
| `manage virtual-network-family` | 구획 `codyssey-aio-b31` | VCN·서브넷·IGW·라우트·보안 목록·NSG·공인 IP 생성·조회·태그·삭제 | VPC/Security Group 구성 |
| `manage instance-family` | 구획 `codyssey-aio-b31` | 인스턴스 생성·조회·태그·종료 | EC2 |
| `use volume-family` | 구획 `codyssey-aio-b31` | 인스턴스에 부트 볼륨을 붙이는 데 필요(Oracle 문서의 인스턴스 생성 표준 정책). 만들기·지우기는 빠진 단계 | EBS |
| `inspect compartments` | tenancy | 구획 이름 목록만 보기 — 콘솔 구획 선택, 스크립트의 이름→번호 조회 | (읽기) |
| `use cloud-shell`, `use cloud-shell-public-network` | tenancy | Cloud Shell 로 스크립트를 돌릴 때만 | (도구) |

- **없는 것**: Object Storage(S3)·Database(RDS)·IAM 관리(users/groups/policies)·`all-resources`·Administrators 그룹. `test_no_admin_or_unrelated_services` 가 이 단어들이 정책에 없음을, `test_manage_only_inside_lab_compartment` 가 `manage` 는 실습 구획 안에만 있음을 단언한다.
- **실측 때 확인할 것(⏳)**: `use volume-family` 로 종료 시 부트 볼륨 삭제가 되는지([사례 3](docs/troubleshooting.md)) · Cost Analysis 를 실습 사용자가 볼 권한 이름(지금은 넣지 않고 관리자가 확인).
- **Security Group 과 IAM 의 차이**는 [📝 설명](#-설명) 2번.

### 4-1. 권한이 부족할 때 — 점진적 권한 부여와 감사 로그

정책은 필요한 최소만 적었으므로 실습 중 「권한이 없다(Not authorized)」는 오류를 만날 수 있다. 그때 바로 관리자 권한을 주지 않고 아래 순서로 넓힌다.

1. **어떤 권한이 없는지 확인한다.** 오류 메시지에는 서비스와 행동이 적혀 있다(예: `not authorized to use instance-agent` 또는 `InstanceActionNotAllowed`). 그것으로 필요한 권한 이름을 찾는다(Oracle 문서의 「Policy Reference」에서 서비스별 동사 표).
2. **가장 좁은 한 문장을 더한다.** 행동은 `inspect`(보기) → `use`(쓰기, 만들기·지우기 제외) → `manage`(전부) 순으로 넓다. 일단 `inspect` 나 `use` 로 시작한다. 범위도 실습 구획(`compartment codyssey-aio-b31`) 한정으로 둔다.
3. **다시 시도하고, 되면 멈춘다.** 그 문장만으로 충분하면 더 넓히지 않는다. 그래도 안 되면 2번으로 돌아가 한 단계만 넓힌다.
4. **왜 더했는지 정책 파일에 적는다.** [`iam/policy.txt`](iam/policy.txt) 의 주석처럼 「어느 단계 때문에, 무엇을, 어느 범위로」를 남긴다. 실습이 끝나면 그 문장을 뺀다.
5. **관리자 그룹에는 넣지 않는다.** Administrators 그룹에 사용자를 넣으면 tenancy 전체를 다루게 되므로 `test_no_admin_or_unrelated_services` 가 막는다.

**감사 로그(Audit)로 확인하기** — OCI 는 테넌시에서 일어난 콘솔·API 호출을 **Audit** 서비스에 남긴다. Governance & Administration → Audit 메뉴에서 본다.

| 확인할 것 | 거르는 법 | 보는 것 |
|---|---|---|
| 누가 무엇을 시도했나 | 기간 + 사용자 이름 | `identity`·`eventType`(예: `CreateInstance`)·`requestState` |
| 권한 거부가 언제 났나 | 같은 화면에서 실패한 호출 | 거부된 호출의 `eventType` 과 오류 본문 → 1번에서 필요한 권한을 찾는 데 쓴다 |
| 내가 실습 중 만들고 지운 것 | 사용자 = 실습 사용자 | `CreateInstance`·`TerminateInstance` 의 시각 → [`docs/cleanup-checklist.md`](docs/cleanup-checklist.md) 의 확인 기록으로 쓴다 |

정리 뒤에는 Audit 에서 **만든 호출 수와 지운 호출 수**를 대조한다. 만든 것보다 지운 것이 적으면 남은 리소스가 있다는 뜻이다.

## 5. 외부 접속 검증 — 선택: (B)
> 🧒 바깥에서 「살아 있니?」(`/health`) 하고 물어 「OK」 대답을 받는다.

| 항목 | 값 |
|---|---|
| **선택한 방식** | **(B) `GET http://<퍼블릭IP>/health` → 200 + 고정 응답 `OK`** (덤으로 (A) `GET /` 200 도 같이 확인) |
| 접속 정보 | ⏳ 실제 연동 시 이 자리 — `http://<공인IP>/health` (실측 후 IP 기입) |
| 검증 도구 | [`scripts/verify.sh`](scripts/verify.sh) — 상태 코드 200 **그리고** 본문이 정확히 `OK` 여야 PASS. 연결 실패·다른 코드·다른 본문은 FAIL, 종료 코드 1 |
| 스크린샷 | ⏳ 실제 연동 시 이 자리 — `docs/screenshots/health.png`(브라우저 `/health`), `docs/screenshots/verify.png`(verify.sh 출력) |
| 로컬 리허설 | 따라 하기 4단계(실제 출력) + `tests/test_verify_cleanup.py` 8개(정상·본문 틀림·503·닫힌 포트·사용법 오류·SSH 판정·SSH 비정상 종료·값 없는 `--ssh`) |

## 6. 운영 안정성(과금 방지)
> 🧒 이사 나갈 때 들인 순서의 반대로 짐을 빼고, 관리비 고지서(Cost Analysis)가 0원인지 본다.

- **생성 시점부터 추적**: `provision.sh infra` 가 만드는 인프라마다 태그 `project=codyssey-aio-b31` 을 붙이고(구획·정책은 관리자 단계에서 따로 지우므로 태그 없음), 번호(OCID)를 `.b31-state.env` 에 적는다(gitignore — 계정 식별자라 커밋하지 않는다).
- **역순 삭제**: [`scripts/cleanup.sh`](scripts/cleanup.sh) 는 인스턴스(부트 볼륨 함께) → 부트 볼륨 남았는지 → 예약 IP → NSG → 서브넷 → 보안 목록 → 라우트 → IGW → VCN → 태그 검색. `test_delete_order_mirrors_create_order` 가 「삭제 순서 = 생성 순서의 역순」을 단언한다.
- **중간에 멈춰도 안전**: 지운 항목은 상태 파일에서 빠지고, 실패하면 거기서 멈춘다. 고친 뒤 같은 명령을 다시 돌리면 남은 것부터 이어서 지운다(`test_failure_keeps_undeleted_ids_and_rerun_resumes`).
- **원문 최소 항목**: EC2·EBS·Elastic IP·IGW·VPC → 체크리스트 1·2·3·8·9번. NAT Gateway·ELB/ALB·RDS 는 만들지 않음(10번에서 확인).
- **체크리스트**: [`docs/cleanup-checklist.md`](docs/cleanup-checklist.md) — 16칸, 칸마다 콘솔 위치와 확인 명령. 완료 표시·근거는 ⏳(실측 후).

정리 순서가 왜 이렇게 되는지는 「누가 누구를 붙잡고 있나」로 보면 된다. 화살표 머리 쪽이 붙잡힌 쪽이라, 꼬리 쪽부터 지워야 한다.

```mermaid
flowchart RL
    I["1 인스턴스<br/>(+부트 볼륨)"] --> N["4 NSG"]
    I --> S["5 서브넷"]
    S --> SL["6 보안 목록"]
    S --> R["7 라우트 테이블"]
    R --> G["8 IGW"]
    N --> V["9 VCN"]
    SL --> V
    G --> V
    P["3 예약 IP"] -.-> I
```

### 6-1. 접속이 늘어날 때 — 어디가 먼저 막히고 어떻게 넓히는가

지금 구성은 인스턴스 한 대다. 동시 접속이 늘면 아래 순서로 막힌다. 수치는 이 구성에서 잰 것이 아니라 **일반적으로 알려진 경향**이다(실측 아님).

| 순서 | 막히는 곳 | 어떻게 알 수 있나 | 어떻게 넓히나 |
|---|---|---|---|
| 1 | **인스턴스 하나의 CPU·메모리** | 인스턴스 모니터링에서 CPU 사용률이 오래 높게 머문다. `/health` 응답이 느려진다 | 인스턴스 크기를 올린다(수직 확장). 한 대에서 할 수 있는 폭에는 한계가 있다 |
| 2 | **연결 수**(nginx 의 동시 연결) | nginx 오류 로그에 연결 대기·거부가 쌓인다 | nginx 의 `worker_connections` 를 조정하거나 서버를 늘린다(수평 확장) |
| 3 | **서버가 한 대라서 죽으면 모두 죽는다** | 장애가 나면 `/health` 가 전부 실패한다 | 서버를 여러 대 두고 **로드 밸런서**(OCI: Load Balancer, AWS: ALB)로 나눈다 |

**로드 밸런서와 오토스케일을 붙이면 달라지는 것**

- **로드 밸런서**: 인터넷 트래픽은 로드 밸런서의 공인 IP 를 향한다. 서버들은 **사설 IP** 만 갖고 80번은 로드 밸런서에서만 받는다. 이렇게 되면 서버마다 공인 IP 를 두지 않아도 된다. 로드 밸런서는 `/health` 로 서버가 살아 있는지 검사하고 죽은 서버에는 보내지 않는다.
- **오토스케일**: CPU 사용률 같은 지표를 보고 서버 수를 자동으로 늘리고 줄인다. 예: 「10분 평균 CPU 가 70% 넘으면 1대 추가, 30% 아래로 내려가면 1대 제거, 최소 1대·최대 4대」.
- **트레이드오프**: 로드 밸런서와 늘어난 서버 수만큼 비용이 든다. 그리고 서버가 여러 대가 되면 세션·파일을 서버 안에 두면 안 되고 공유 저장소에 두어야 한다.

**이번 실습 범위와 다른 점** — 원문 최소 항목은 ELB/ALB 를 만들지 않는다([6절](#6-운영-안정성과금-방지)). 그래서 위 설계는 만들지 않았고, 정리 체크리스트에서 「로드 밸런서가 없다」를 확인한다.

---

## 📦 최종 결과물 4가지

| # | 원문 결과물 | 파일 | 상태 |
|---|---|---|---|
| 1 | 아키텍처 다이어그램 1장 — VPC·Subnet·IGW·EC2·SG + 외부→서비스 흐름 | [`docs/architecture.png`](docs/architecture.png) (원본 [`docs/architecture.mmd`](docs/architecture.mmd)) | ✅ (OCI 이름 + 괄호 안 AWS 이름) |
| 2 | 외부 접속 증빙 — 방식·접속 정보 README 기재 + 스크린샷 1장 이상 | [5절](#5-외부-접속-검증--선택-b) | 방식 (B) 기재 ✅ · IP·스크린샷 ⏳ |
| 3 | 트러블슈팅 보고서 — 증상→가설→검증→조치→결과→재발방지 1건 이상 | [`docs/troubleshooting.md`](docs/troubleshooting.md) | 예상 사례 3건·확인 명령 ✅ · 결과·실측 기록 ⏳ |
| 4 | 리소스 정리 체크리스트 (+ 선택 Billing 스크린샷) | [`docs/cleanup-checklist.md`](docs/cleanup-checklist.md) | 항목·순서·확인 명령 ✅ · 완료 근거 ⏳ |

## 🧪 테스트
클라우드에 아무것도 보내지 않고 저장소 폴더에서 돈다. 가짜 `oci`·`ssh`(`tests/fake_bin/`)와 파이썬 내장 웹 서버를 쓴다.

```bash
# 저장소 폴더에서 (Windows 는 python -m unittest -v)
python3 -m unittest -v
```

| 파일 | 개수 | 무엇을 |
|---|---|---|
| `tests/test_provision.py` | 22 | 셸 문법(`bash -n`), 미리보기 순서·리전·셸 환경 변수에 안 흔들림·값 없는 옵션 거부·태그는 인프라에만·reserve-ip 순서, NSG 규칙, SSH 대역 거부, 빈 보안 목록, 라우트, 정책 문장 = 파일, 가짜 oci 로 `--apply` 시 OCID 연결·상태 파일·재실행 거부·중간 실패·oci 없음 |
| `tests/test_config.py` | 12 | cloud-init 첫 줄·탭 없음·`/health`·iptables 멱등, ruby YAML 파싱·runcmd 순서·셸 조각 문법, 정책 범위·금지 단어 |
| `tests/test_verify_cleanup.py` | 17 | verify.sh 로컬 리허설 8가지(ssh 비정상 종료·값 없는 `--ssh` 포함), cleanup 역순·실행·중단 후 재개·AD 없으면 삭제 전 멈춤·예약 IP 해제·iam 조회·상태 파일이 셸 변수를 못 덮음 |

결과: **51개 통과**(Python 3.14.8, Linux). 실측 전이라 **클라우드에서의 동작은 이 테스트가 증명하지 않는다** — `oci` 명령 이름·인자는 OCI CLI 문서 기준이고 실측 때 확인한다(⏳).

## 🎁 보너스

| 보너스 | 상태 | 내용 |
|---|---|---|
| 1. HTTPS (도메인 + Let's Encrypt) | **안 함** | 연결할 도메인이 없다. 하게 되면: 무료 서브도메인 A 레코드 → 공인 IP, NSG·iptables 에 443 추가, `certbot --nginx` (⏳) |
| 2. 인스턴스 위 Docker 로 웹 서비스 | **절차서만 (⏳)** | [`docs/bonus-docker.md`](docs/bonus-docker.md) — 이미지 `nginx:1.27-alpine`, `docker run -d --restart unless-stopped -p 80:80`, 포트 매핑 호스트 80 → 컨테이너 80, `/health` 설정 마운트. 스크린샷 2장(`docker ps`, 외부 `/health`)은 실측 후 |

## 📝 설명
원문 「과제 목표」 5가지에 이 저장소의 실제 예로 답한다.

| # | 질문 | 답 (이 저장소의 예) |
|---|---|---|
| 1 | VPC·Subnet·Route Table·IGW 의 역할과 트래픽 흐름 | **VCN(VPC)** 은 나만 쓰는 사설 주소 공간 `10.0.0.0/16` — 바깥과 끊긴 울타리다. **서브넷** `10.0.1.0/24` 은 그 안을 나눈 구역으로, 인스턴스는 여기 사설 IP(`10.0.1.x`)를 받는다. **IGW** 는 울타리에 낸 유일한 대문으로, 공인 IP ↔ 사설 IP 를 1:1 로 바꿔 준다. **라우트 테이블**은 서브넷에서 나가는 패킷의 길 안내판 — `0.0.0.0/0 → b31-igw` 가 「모르는 주소는 전부 대문으로」라는 뜻이다. 흐름: 인터넷 → 공인 IP → IGW(사설 IP 로 바꿈) → 서브넷 → NSG → 인스턴스, 응답·아웃바운드는 인스턴스 → 라우트 테이블 → IGW → 인터넷([1절 그림](#1-네트워크-구성)) |
| 2 | Security Group 과 IAM 의 차이, 최소 권한 | **보안 그룹(NSG)** 은 **네트워크 패킷**을 거른다 — 「어느 IP 에서 어느 포트로 들어오나」(80←모두, 22←내 IP). **IAM** 은 **사람·프로그램의 API 요청**을 거른다 — 「누가 어떤 리소스를 만들고 지울 수 있나」. NSG 가 잘못되면 서버가 털리고, IAM 이 잘못되면 계정이 털린다. 최소 권한은 「지금 할 일에 필요한 것만, 필요한 범위에서만」: 이 실습은 `manage` 를 **구획 `codyssey-aio-b31` 안의 네트워크·인스턴스**로만 줬고, tenancy 전체는 보기·Cloud Shell 만. 키가 새도 피해가 실습 구획을 못 넘는다 |
| 3 | 외부 요청이 웹 서버까지 오려면 | 다섯 관문을 **전부** 통과해야 한다: ① 인스턴스에 **공인 IP**(17단계 자동 할당) ② 서브넷 **라우트** `0.0.0.0/0 → IGW`(응답이 돌아 나갈 길) + IGW 활성 ③ **NSG** 80←`0.0.0.0/0` (그리고 서브넷 보안 목록이 막거나 22 를 넓게 열지 않을 것) ④ **VM 안 iptables** 80 허용(OCI 고유) ⑤ **nginx** 가 80 에서 실행 중. 하나라도 빠지면 바깥에서는 「연결 실패」 하나로만 보여서, 바깥→안쪽 순으로 하나씩 지워 나간다 |
| 4 | 트러블슈팅 과정 | **증상**을 정확히 적고(「localhost 는 200, 밖에서는 시간 초과」) → 가능한 **가설**을 관문 순서대로 나열 → 가설마다 **검증 명령**을 하나씩(NSG 규칙 조회 → 라우트 조회 → `iptables -L --line-numbers` → `tcpdump` 로 패킷 도착 여부 → nginx access.log) → 맞은 가설만 **조치** → 같은 검증으로 **결과** 확인 → **재발 방지**는 사람이 기억하는 대신 코드로(cloud-init 에 iptables 처리, verify.sh 가 매번 확인). [docs/troubleshooting.md](docs/troubleshooting.md) 사례 1이 이 틀이다(결과 ⏳) |
| 5 | 과금 요인과 안전한 정리 순서 | 대표 요인: 켜 둔 **인스턴스**, 인스턴스를 지워도 남는 **볼륨**, 안 써도 잡히는 **예약 IP·NAT Gateway·로드밸런서**, 무료 한도 초과. 정리는 **붙잡는 쪽부터** — 인스턴스(볼륨 함께) → NSG → 서브넷 → 보안 목록 → 라우트(IGW 를 가리키는 규칙) → IGW → VCN → (관리자) 정책 → 구획. 순서를 어기면 「사용 중이라 못 지움」 오류가 나고, 거기서 포기하면 남은 게 과금된다. 끝나면 태그 검색 0건 + Cost Analysis 0원으로 확인([6절](#6-운영-안정성과금-방지)) |

## 📖 용어 사전

| 용어 | 쉬운 말 | 비유 |
|---|---|---|
| 클라우드 | 남의 데이터센터 컴퓨터·네트워크를 빌려 쓰는 것 | 렌터카 |
| OCI | Oracle 의 클라우드(Oracle Cloud Infrastructure). AWS 의 경쟁 서비스 | 다른 렌터카 회사 |
| 리전 | 데이터센터가 모인 도시. 서울 = `ap-seoul-1` | 지점 |
| 홈 리전 | 가입 때 고른 기본 리전. 못 바꾸고, Always Free 인스턴스는 여기서만 | 내 단골 지점 |
| 테넌시 | 내 OCI 계정 전체 | 내 이름으로 된 회원 카드 |
| 구획(Compartment) | 리소스를 묶는 폴더. 권한도 이 단위로 준다 | 이사 박스 |
| OCID | OCI 가 리소스마다 붙이는 고유 번호(`ocid1.vcn.oc1…`) | 주민번호 |
| VCN / VPC | 나만 쓰는 사설 네트워크 | 아파트 단지 울타리 |
| CIDR (`10.0.0.0/16`) | IP 주소 범위 표기. `/` 뒤 숫자가 클수록 좁다. `/32` 는 딱 1개, `/0` 은 전부 | 「101동~199동」 같은 범위 |
| 서브넷 | VCN 을 나눈 구역 | 동 |
| 퍼블릭 서브넷 | 안의 인스턴스가 공인 IP 를 가질 수 있는 서브넷 | 큰길에 면한 동 |
| 인터넷 게이트웨이(IGW) | VCN 과 인터넷을 잇는 문 | 단지 정문 |
| 라우트 테이블 | 나가는 패킷의 목적지별 길 안내 | 갈림길 표지판 |
| `0.0.0.0/0` | 「모든 주소」 | 「그 밖의 모든 곳」 |
| 보안 목록(Security List) | 서브넷 단위 방화벽 규칙 | 동 출입구 경비 |
| NSG / 보안 그룹 | 인스턴스(VNIC) 단위 방화벽 규칙 | 우리 집 앞 경비 명부 |
| 인바운드 / 아웃바운드 (Ingress / Egress) | 들어오는 / 나가는 연결 | 손님 / 외출 |
| 포트 | 한 컴퓨터 안의 문 번호. 80 = 웹(HTTP), 22 = SSH | 현관 80번, 뒷문 22번 |
| iptables | 리눅스 안의 방화벽 | 현관 잠금장치 |
| REJECT | iptables 의 「거절」 규칙. 위에서부터 검사해 먼저 걸린 규칙을 따른다 | 「출입 금지」 팻말 |
| 인스턴스 / EC2 | 빌린 가상 컴퓨터 | 빌린 집 |
| 셰이프(Shape) | 인스턴스 크기(CPU·메모리). `VM.Standard.E2.1.Micro` = 무료 소형 | 평수 |
| Always Free | 기간 제한 없이 무료인 OCI 한도 | 기본 무료 주차 |
| 부트 볼륨 / EBS | 인스턴스의 하드디스크 | 집에 딸린 창고 |
| 공인 IP / 사설 IP | 인터넷에서 보이는 주소 / VCN 안에서만 쓰는 주소 | 도로명 주소 / 동·호수 |
| 예약 공인 IP / Elastic IP | 인스턴스를 바꿔도 유지되는 고정 공인 IP | 평생 전화번호 |
| SSH / 키 쌍 | 원격 컴퓨터에 안전하게 접속하는 방법 / 자물쇠(공개키)와 열쇠(개인키) | 뒷문과 열쇠 |
| nginx | 웹 서버 프로그램 | 손님 응대 직원 |
| `/health` · 헬스체크 | 「살아 있니?」에 「OK」로 답하는 주소 | 출석 부르기 |
| cloud-init | 인스턴스 첫 부팅 때 자동으로 실행되는 설정 스크립트 | 이삿짐센터 |
| IAM · 정책 · 그룹 | 누가 무엇을 할 수 있는지 정하는 규칙 / 그 문장 / 같은 권한을 받는 사람 묶음 | 열쇠 관리 대장 |
| 최소 권한 원칙 | 필요한 것만, 필요한 범위에서만 허락 | 청소 아저씨에게는 청소함 열쇠만 |
| MFA | 비밀번호 + 휴대폰 인증 두 단계 로그인 | 도어락 + 지문 |
| Cloud Shell | OCI 콘솔 안의 브라우저 터미널(oci CLI 포함) | 관리사무소 단말기 |
| OCI CLI (`oci`) | OCI 를 명령으로 다루는 프로그램 | 전화 주문 |
| 미리보기(dry-run) | 실제로 하지 않고 할 일만 보여 주기 | 견적서 |
| 상태 파일 `.b31-state.env` | 만든 리소스 번호 기록. 정리 때 읽는다 | 짐 목록 |
| 태그 | 리소스에 붙이는 이름표(`project=codyssey-aio-b31`) | 이삿짐 스티커 |
| Cost Analysis | OCI 비용 화면 | 관리비 고지서 |
| 테스트용 예시 IP `203.0.113.x` | 문서에만 쓰라고 정해 둔 주소 범위(실제 누구의 IP 도 아니다) | 「홍길동」 |

## 📁 파일 구성

```text
B3-1/
├── README.md                 ← 이 문서
├── docs/
│   ├── architecture.png      ← 결과물 1 (렌더 결과)
│   ├── architecture.mmd      ← 결과물 1 원본(Mermaid)
│   ├── troubleshooting.md    ← 결과물 3
│   ├── cleanup-checklist.md  ← 결과물 4
│   └── bonus-docker.md       ← 보너스 2 절차서
├── iam/policy.txt            ← 최소권한 정책 문장
├── scripts/
│   ├── cloud-init.yaml       ← 첫 부팅: nginx·/health·iptables 80
│   ├── provision.sh          ← 만들기(iam · infra · reserve-ip), 기본 미리보기
│   ├── cleanup.sh            ← 지우기(infra · iam), 역순, 기본 미리보기
│   ├── verify.sh             ← 외부 (B)(A) 검증 + --ssh 인스턴스 안 점검
│   └── lib.sh                ← 두 스크립트 공용(미리보기/실행, 상태 파일)
└── tests/                    ← unittest 51개, 가짜 oci·ssh
```

다이어그램을 고쳤으면 Mermaid CLI 로 다시 그린다(이 PC 에서는 시스템 Chromium 을 쓰는 설정 `pptr.json` 으로 렌더했다).

```bash
# @mermaid-js/mermaid-cli 가 설치된 곳에서
mmdc -i docs/architecture.mmd -o docs/architecture.png -b white -w 1400 -s 2
```

> [!NOTE]
> **이렇게 해석했다** — ① 원문의 AWS 를 사용자 결정으로 OCI 로 바꿨고, 원문 이름은 [0절](#0-클라우드-선택--aws-대신-oci) 대응표와 다이어그램 괄호로 남겼다.
> ② 원문 「EBS 8~10GiB」는 OCI 부트 볼륨 최소 50GB 라 지킬 수 없어 기본값(Always Free 한도 안)으로 했다. ③ Elastic IP 는 원문도 「할당했다면」이라 기본은 임시 공인 IP, 예약 IP 는 선택 단계로 뒀다.
> ④ 「IAM 사용자 1개」는 OCI 에서 사용자 + 그룹 + 정책 세트로 구현했다(OCI 정책은 그룹에 붙는다). ⑤ 아웃바운드 예시 `curl https://example.com` 은 원문 표기(`<https://example.com`\>`)의 변환 잔재를 걷어 낸 것으로 읽었다.
