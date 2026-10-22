# 리소스 정리 체크리스트 — B3-1 (OCI)

> [!IMPORTANT]
> **실측 전 초안이다.** 체크 칸은 실제로 지운 뒤에 `[x]` 로 바꾸고, 「근거」 칸에 확인 명령의 출력이나 스크린샷 파일 이름을 적는다.
> 지금은 전부 비어 있다(⏳). 만든 적 없는 것을 지웠다고 적지 않는다.

**왜 이 순서인가** — 클라우드 리소스는 서로 붙잡고 있어서, **붙잡는 쪽부터** 지워야 지워진다.
인스턴스가 서브넷·NSG 를 붙잡고, 서브넷이 라우트 테이블·보안 목록을 붙잡고, 라우트 테이블이 IGW 를 가리키고,
VCN 은 이 모두를 품는다. 그래서 만든 순서(VCN → IGW → 라우트 → 보안 목록 → 서브넷 → NSG → 인스턴스)의 **정확한 역순**으로 지운다.
`scripts/cleanup.sh` 가 이 순서 그대로 돈다(`tests/test_verify_cleanup.py` 가 「삭제 순서 = 생성 순서의 역순」을 단언).

명령으로 한 번에 지울 때는 아래 두 줄이다. 먼저 `--apply` 없이 돌려 무엇을 지울지 미리 본다:

```bash
# 실습 사용자 Cloud Shell(또는 oci CLI 가 설정된 내 PC)에서, 저장소 폴더 안에서
bash scripts/cleanup.sh infra            # 미리보기
bash scripts/cleanup.sh infra --apply    # 실제 삭제
# 관리자 계정으로(infra 가 끝난 뒤)
bash scripts/cleanup.sh iam --apply
```

## 체크리스트

`<…_ID>` 는 저장소 폴더의 `.b31-state.env` 에 적힌 값이다. 콘솔로 확인할 때는 오른쪽 위 리전이 **South Korea Central (Seoul)**,
왼쪽 구획(Compartment) 선택이 **codyssey-aio-b31** 인지 먼저 본다.

| # | 정리 대상 (원문 AWS 이름) | 콘솔에서 확인하는 곳 | 확인 명령 → 기대 결과 | 완료 | 근거 |
|---|---|---|---|---|---|
| 1 | 인스턴스 b31-web (EC2) | Compute → Instances | `oci compute instance get --instance-id <INSTANCE_ID> --query 'data."lifecycle-state"'` → `"TERMINATED"` | [ ] | ⏳ |
| 2 | 부트 볼륨 (EBS, 미사용 포함) | Storage → Block Storage → Boot Volumes | `oci bv boot-volume list --compartment-id <COMPARTMENT_ID> --availability-domain <AD> --all --query "data[?\"lifecycle-state\"!='TERMINATED']"` → `[]` | [ ] | ⏳ |
| 3 | 예약 공인 IP b31-ip (Elastic IP) — reserve-ip 를 했을 때만 | Networking → IP Management → Reserved Public IPs | `oci network public-ip list --scope REGION --lifetime RESERVED --compartment-id <COMPARTMENT_ID>` → `[]` 또는 빈 출력 | [ ] | ⏳ |
| 4 | NSG b31-nsg-web (Security Group) | Networking → Virtual Cloud Networks → b31-vcn → Network Security Groups | `oci network nsg list --compartment-id <COMPARTMENT_ID> --vcn-id <VCN_ID>` → 목록에 없음 | [ ] | ⏳ |
| 5 | 서브넷 b31-subnet-public (Public Subnet) | 같은 VCN → Subnets | `oci network subnet list --compartment-id <COMPARTMENT_ID> --vcn-id <VCN_ID>` → 목록에 없음 | [ ] | ⏳ |
| 6 | 보안 목록 b31-sl-empty | 같은 VCN → Security Lists | `oci network security-list get --security-list-id <SL_ID> --query 'data."lifecycle-state"'` → `"TERMINATED"` 또는 NotFound | [ ] | ⏳ |
| 7 | 라우트 테이블 b31-rt-public (Route Table) | 같은 VCN → Route Tables | `oci network route-table get --rt-id <RT_ID> --query 'data."lifecycle-state"'` → `"TERMINATED"` 또는 NotFound | [ ] | ⏳ |
| 8 | 인터넷 게이트웨이 b31-igw (Internet Gateway, Detach + 삭제) | 같은 VCN → Internet Gateways | `oci network internet-gateway get --ig-id <IGW_ID> --query 'data."lifecycle-state"'` → `"TERMINATED"` 또는 NotFound | [ ] | ⏳ |
| 9 | VCN b31-vcn (VPC — 기본 라우트 테이블·보안 목록 포함) | Networking → Virtual Cloud Networks | `oci network vcn list --compartment-id <COMPARTMENT_ID>` → 목록에 없음 | [ ] | ⏳ |
| 10 | NAT Gateway · Load Balancer(ELB/ALB) · DB(RDS) | Networking → NAT Gateways / Load Balancers, Oracle Database | **만들지 않았다**(VCN 마법사를 쓰지 않은 이유 — 마법사는 NAT·Service Gateway·사설 서브넷을 같이 만든다). 11번 검색으로 0건을 확인 | [ ] | ⏳ |
| 11 | 태그 `project=codyssey-aio-b31` 로 남은 것 전체 | 상단 검색창 | `cleanup.sh infra` 10단계의 structured-search → `[]` | [ ] | ⏳ |
| 12 | 정책 b31-least-privilege (IAM 정책) — 관리자 | Identity & Security → Policies (root 구획) | `oci iam policy list --compartment-id <TENANCY_OCID> --name b31-least-privilege` → 빈 결과 | [ ] | ⏳ |
| 13 | 사용자 b31-operator · 그룹 b31-operators (IAM 사용자) — 관리자 | Identity & Security → Domains → Default domain → User management | 콘솔 목록에 없음(사용자의 API 키도 함께 사라진다) | [ ] | ⏳ |
| 14 | 구획 codyssey-aio-b31 — 관리자, 마지막 | Identity & Security → Compartments | `oci iam compartment get --compartment-id <COMPARTMENT_ID> --query 'data."lifecycle-state"'` → `"DELETED"`(수 분~수십 분 걸린다. 그동안 `DELETING`) | [ ] | ⏳ |
| 15 | 비용 확인 (Billing Dashboard) | Billing & Cost Management → Cost Analysis | 실습 기간 필터에서 금액 0 — 스크린샷을 `docs/screenshots/` 에 | [ ] | ⏳ |
| 16 | 내 PC 의 흔적 | — | `.b31-state.env` 삭제, `~/.ssh/b31`(SSH 키)·`~/.oci/`(API 키)는 더 쓰지 않으면 삭제 | [ ] | ⏳ |

> [!NOTE]
> **원문 순서와 다른 점** — AWS 예시는 「IGW Detach → VPC 및 Subnet/Route Table」 순이지만, OCI 는 라우트 규칙이 IGW 를 가리키는 동안
> IGW 를 지울 수 없고, VCN 안에 NSG 가 남아 있으면 VCN 을 지울 수 없다. 그래서 NSG(4)를 서브넷보다 먼저, 라우트 테이블(7)을 IGW(8)보다 먼저 지운다.

> [!TIP]
> **과금이 생기는 대표 요인** — ① 켜져 있는 인스턴스(Always Free 셰이프가 아니면 시간당) ② 남은 부트/블록 볼륨(인스턴스를 지워도 따로 남을 수 있다)
> ③ 예약 공인 IP·NAT Gateway·Load Balancer 처럼 「안 써도 켜 두면」 잡히는 네트워크 자원 ④ Always Free 한도(부트·블록 볼륨 합계 200GB, micro 인스턴스 2대)를 넘긴 것.
> Free Tier 계정을 **Pay As You Go 로 올리지 않았다면** 한도를 넘는 리소스는 애초에 만들어지지 않지만, 그래도 지운다 — 다음 실습의 한도를 차지한다.
