#!/usr/bin/env bash
# B3-1 OCI 리소스 만들기 — 기본은 미리보기(아무것도 만들지 않고 oci 명령 순서만 찍는다).
# 실제로 만들려면 --apply. 만든 OCID 는 .b31-state.env 에 남아 cleanup.sh 가 역순으로 지운다.
set -euo pipefail
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

usage() {
  cat <<'EOF'
사용법: bash scripts/provision.sh STAGE [--apply] [옵션]

STAGE
  iam         (관리자) 실습 구획 codyssey-aio-b31 + 최소권한 정책 b31-least-privilege
              먼저 콘솔에서 그룹 b31-operators 를 만들어 둔다(README 따라 하기 6단계)
  infra       (실습 사용자) VCN → IGW → 라우트 테이블 → 보안 목록 → 서브넷 → NSG → 인스턴스
  reserve-ip  (선택, verify 성공 뒤) 임시 공인 IP 를 예약 공인 IP(= Elastic IP)로 바꾼다

옵션
  --apply          실제로 만든다(없으면 미리보기 — oci 를 부르지 않는다)
  --my-ip IP[/N]   SSH(22) 를 열어 줄 내 공인 IP. infra --apply 에서 필수. /16~/32 만 허용
  --ssh-key PATH   인스턴스에 넣을 SSH 공개키(기본 ~/.ssh/b31.pub)
  -h, --help       이 도움말

환경 변수
  TENANCY_OCID     테넌시 OCID(Cloud Shell 은 OCI_TENANCY 로 자동). iam 과 구획 조회에 쓴다
  COMPARTMENT_ID   구획 OCID 를 직접 줄 때(없으면 상태 파일 → 이름 조회 순)
  REGION           기본 ap-seoul-1
EOF
}

SHAPE=VM.Standard.E2.1.Micro   # Always Free micro(AMD 1 OCPU·1GB) — 원문 t2/t3.micro 대응
UBUNTU_VERSION=24.04            # Ubuntu LTS
VCN_CIDR=10.0.0.0/16
SUBNET_CIDR=10.0.1.0/24
TENANCY_OCID=${TENANCY_OCID:-${OCI_TENANCY:-}}

STAGE=""
MY_IP=""
SSH_KEY=${SSH_KEY:-$HOME/.ssh/b31.pub}
while (($#)); do
  case $1 in
    iam | infra | reserve-ip) STAGE=$1 ;;
    --apply) APPLY=1 ;;
    --my-ip | --ssh-key)
      [[ $# -ge 2 && -n $2 && $2 != --* ]] || { usage >&2; DIE_CODE=2 die "$1 뒤에 값이 필요하다"; }
      if [[ $1 == --my-ip ]]; then MY_IP=$2; else SSH_KEY=$2; fi
      shift ;;
    -h | --help) usage; exit 0 ;;
    *) usage >&2; DIE_CODE=2 die "모르는 인자: $1" ;;
  esac
  shift
done
[[ -n $STAGE ]] || { usage >&2; DIE_CODE=2 die "STAGE(iam|infra|reserve-ip) 를 하나 고른다"; }
# 아래에서 저장소로 cd 하므로, 상대 경로로 받은 키는 지금 위치 기준 절대 경로로 바꿔 둔다
[[ $SSH_KEY == /* ]] || SSH_KEY=$PWD/$SSH_KEY

# SSH 허용 대역 검사 — 0.0.0.0/0 같은 "전체 공개"를 여기서 막는다(원문 보안 제약)
ssh_cidr() {
  local ip=$1 prefix=32 o
  if [[ $ip == */* ]]; then prefix=${ip#*/}; ip=${ip%/*}; fi
  [[ $ip =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]] ||
    DIE_CODE=2 die "--my-ip 형식이 아니다: $1 (예: 203.0.113.7 또는 203.0.113.0/24)"
  for o in "${BASH_REMATCH[@]:1}"; do
    ((10#$o <= 255)) || DIE_CODE=2 die "--my-ip 옥텟이 255 를 넘는다: $1"
  done
  [[ $prefix =~ ^[0-9]+$ ]] && ((prefix >= 16 && prefix <= 32)) ||
    DIE_CODE=2 die "--my-ip 대역은 /16~/32 만 허용한다(지금 /$prefix) — SSH 를 넓게 열지 않는다"
  [[ $ip != 0.0.0.0 ]] || DIE_CODE=2 die "--my-ip 에 0.0.0.0 은 안 된다 — 내 공인 IP 를 넣는다"
  printf '%s/%s' "$ip" "$prefix"
}

# iam/policy.txt 의 '#' 아닌 줄 → oci 가 받는 JSON 문자열 배열
policy_json() {
  local line out="" sep=""
  while IFS= read -r line || [[ -n $line ]]; do
    [[ $line =~ ^[[:space:]]*(#|$) ]] && continue
    line=${line//\\/\\\\}
    out+="$sep\"${line//\"/\\\"}\""
    sep=","
  done <"$B31_REPO/iam/policy.txt"
  printf '[%s]' "$out"
}

# 구획·정책에는 태그를 붙이지 않는다 — 태그는 cleanup.sh infra 끝의 "남은 인프라 검색" 표식이라,
# infra 정리 뒤에도 일부러 남겨 두는 IAM 쪽이 섞이면 "비어 있어야 한다"가 거짓이 된다.
stage_iam() {
  need TENANCY_OCID "Cloud Shell 에서 돌리거나 TENANCY_OCID=ocid1.tenancy... 를 준다"
  step "1/2 구획(compartment) $COMPARTMENT_NAME — 실습 리소스를 한 상자에 모은다"
  capture COMPARTMENT_ID data.id iam compartment create \
    --compartment-id "$TENANCY_OCID" --name "$COMPARTMENT_NAME" \
    --description "B3-1 실습 구획 — 끝나면 통째로 지운다" --wait-for-state ACTIVE
  step "2/2 최소권한 정책 b31-least-privilege — 그룹 $GROUP_NAME, iam/policy.txt"
  capture POLICY_ID data.id iam policy create \
    --compartment-id "$TENANCY_OCID" --name b31-least-privilege \
    --description "B3-1 실습 그룹 최소권한(실습 구획 한정)" \
    --statements "$(policy_json)" --wait-for-state ACTIVE
}

stage_infra() {
  local cidr nsg_rules
  if [[ -n $MY_IP ]]; then
    cidr=$(ssh_cidr "$MY_IP")
  elif ((APPLY)); then
    DIE_CODE=2 die "--my-ip 가 필요하다 — 내 PC 에서 curl -s https://checkip.amazonaws.com 으로 확인"
  else
    cidr="<MY_IP>/32"
    printf '(미리보기: --my-ip 를 안 줘서 SSH 출발지를 <MY_IP>/32 로 표시)\n'
  fi
  if ((APPLY)); then
    [[ -f $SSH_KEY ]] || die "SSH 공개키가 없다: $SSH_KEY (ssh-keygen -t ed25519 -f ~/.ssh/b31)"
    state_load
    # 반쯤 만들다 멈춘 뒤 다시 돌리면 VCN 이 두 벌 생긴다 — 먼저 정리하게 한다
    [[ -z ${VCN_ID:-} ]] ||
      die "상태 파일에 이미 VCN_ID 가 있다($STATE_FILE) — bash scripts/cleanup.sh infra --apply 로 먼저 정리"
  fi

  if [[ -z ${COMPARTMENT_ID:-} ]]; then
    need TENANCY_OCID "COMPARTMENT_ID 나 TENANCY_OCID 중 하나를 준다"
    step "0 구획 $COMPARTMENT_NAME 의 OCID 찾기"
    capture COMPARTMENT_ID 'data[0].id' iam compartment list \
      --compartment-id "$TENANCY_OCID" --name "$COMPARTMENT_NAME" --lifecycle-state ACTIVE
  fi
  # 환경 변수로 받은 구획도 상태 파일에 남겨 cleanup.sh 가 같은 구획을 보게 한다
  if ((APPLY)); then state_set COMPARTMENT_ID "$COMPARTMENT_ID"; fi

  step "1/9 가용 도메인·Ubuntu $UBUNTU_VERSION 이미지 고르기"
  capture AD 'data[0].name' iam availability-domain list --compartment-id "$COMPARTMENT_ID"
  capture IMAGE_ID 'data[0].id' compute image list --compartment-id "$COMPARTMENT_ID" \
    --operating-system "Canonical Ubuntu" --operating-system-version "$UBUNTU_VERSION" \
    --shape "$SHAPE" --sort-by TIMECREATED --sort-order DESC

  step "2/9 VCN(= AWS VPC) $VCN_CIDR"
  capture VCN_ID data.id network vcn create --compartment-id "$COMPARTMENT_ID" \
    --cidr-blocks "[\"$VCN_CIDR\"]" --display-name b31-vcn --dns-label b31vcn \
    --freeform-tags "$TAGS" --wait-for-state AVAILABLE

  step "3/9 인터넷 게이트웨이(= AWS IGW) — VCN 에 붙인다"
  capture IGW_ID data.id network internet-gateway create --compartment-id "$COMPARTMENT_ID" \
    --vcn-id "$VCN_ID" --is-enabled true --display-name b31-igw \
    --freeform-tags "$TAGS" --wait-for-state AVAILABLE

  step "4/9 라우트 테이블 — 0.0.0.0/0 → IGW"
  capture RT_ID data.id network route-table create --compartment-id "$COMPARTMENT_ID" \
    --vcn-id "$VCN_ID" --display-name b31-rt-public \
    --route-rules "[{\"destination\":\"0.0.0.0/0\",\"destinationType\":\"CIDR_BLOCK\",\"networkEntityId\":\"$IGW_ID\"}]" \
    --freeform-tags "$TAGS" --wait-for-state AVAILABLE

  step "5/9 빈 보안 목록 — 기본 보안 목록(22 를 0.0.0.0/0 에 연다) 대신 붙인다. 규칙은 NSG 한 곳에만"
  capture SL_ID data.id network security-list create --compartment-id "$COMPARTMENT_ID" \
    --vcn-id "$VCN_ID" --display-name b31-sl-empty \
    --ingress-security-rules '[]' --egress-security-rules '[]' \
    --freeform-tags "$TAGS" --wait-for-state AVAILABLE

  step "6/9 퍼블릭 서브넷 $SUBNET_CIDR — 위 라우트 테이블·빈 보안 목록 연결"
  capture SUBNET_ID data.id network subnet create --compartment-id "$COMPARTMENT_ID" \
    --vcn-id "$VCN_ID" --cidr-block "$SUBNET_CIDR" --display-name b31-subnet-public \
    --dns-label pub --route-table-id "$RT_ID" --security-list-ids "[\"$SL_ID\"]" \
    --prohibit-public-ip-on-vnic false --freeform-tags "$TAGS" --wait-for-state AVAILABLE

  step "7/9 NSG(= AWS 보안 그룹) — 80 은 모두, 22 는 $cidr 만, 나가는 건 모두"
  capture NSG_ID data.id network nsg create --compartment-id "$COMPARTMENT_ID" \
    --vcn-id "$VCN_ID" --display-name b31-nsg-web \
    --freeform-tags "$TAGS" --wait-for-state AVAILABLE
  nsg_rules='[{"direction":"INGRESS","protocol":"6","source":"0.0.0.0/0","sourceType":"CIDR_BLOCK",'
  nsg_rules+='"tcpOptions":{"destinationPortRange":{"min":80,"max":80}},"description":"HTTP from anywhere"},'
  nsg_rules+='{"direction":"INGRESS","protocol":"6","source":"'$cidr'","sourceType":"CIDR_BLOCK",'
  nsg_rules+='"tcpOptions":{"destinationPortRange":{"min":22,"max":22}},"description":"SSH from my IP only"},'
  nsg_rules+='{"direction":"EGRESS","protocol":"all","destination":"0.0.0.0/0","destinationType":"CIDR_BLOCK",'
  nsg_rules+='"description":"outbound for apt and curl"}]'
  run network nsg rules add --nsg-id "$NSG_ID" --security-rules "$nsg_rules"

  step "8/9 인스턴스(= AWS EC2) $SHAPE — cloud-init 이 nginx 를 깐다"
  capture INSTANCE_ID data.id compute instance launch --compartment-id "$COMPARTMENT_ID" \
    --availability-domain "$AD" --shape "$SHAPE" --image-id "$IMAGE_ID" \
    --subnet-id "$SUBNET_ID" --nsg-ids "[\"$NSG_ID\"]" --assign-public-ip true \
    --display-name b31-web --hostname-label web \
    --ssh-authorized-keys-file "$SSH_KEY" \
    --user-data-file scripts/cloud-init.yaml \
    --freeform-tags "$TAGS" --wait-for-state RUNNING

  step "9/9 공인 IP 확인"
  capture PUBLIC_IP 'data[0]."public-ip"' compute instance list-vnics --instance-id "$INSTANCE_ID"
  printf '\n다음: 2~5분 뒤(cloud-init 이 nginx 를 까는 시간) bash scripts/verify.sh %s\n' "$PUBLIC_IP"
}

stage_reserve_ip() {
  ((APPLY)) && state_load
  need INSTANCE_ID "infra 를 먼저 --apply 로 돌린다(상태 파일 $STATE_FILE)"
  need COMPARTMENT_ID "infra 를 먼저 --apply 로 돌린다"
  step "1/4 인스턴스의 VNIC → 사설 IP 찾기"
  capture VNIC_ID 'data[0].id' compute instance list-vnics --instance-id "$INSTANCE_ID"
  capture PRIVATE_IP_ID 'data[0].id' network private-ip list --vnic-id "$VNIC_ID"
  step "2/4 지금 붙은 임시(ephemeral) 공인 IP 떼기 — 잠깐 접속이 끊긴다"
  capture EPHEMERAL_IP_ID data.id network public-ip get --private-ip-id "$PRIVATE_IP_ID"
  run network public-ip delete --public-ip-id "$EPHEMERAL_IP_ID" --force
  ((APPLY)) && state_unset EPHEMERAL_IP_ID
  step "3/4 예약 공인 IP(= AWS Elastic IP) 만들어 붙이기 — 정리 대상에 추가된다"
  capture RESERVED_IP_ID data.id network public-ip create --compartment-id "$COMPARTMENT_ID" \
    --lifetime RESERVED --private-ip-id "$PRIVATE_IP_ID" --display-name b31-ip \
    --freeform-tags "$TAGS" --wait-for-state ASSIGNED
  step "4/4 새 공인 IP"
  capture PUBLIC_IP 'data."ip-address"' network public-ip get --public-ip-id "$RESERVED_IP_ID"
  printf '\n다음: bash scripts/verify.sh %s (IP 가 바뀌었다)\n' "$PUBLIC_IP"
}

cd "$B31_REPO"   # 명령에 찍히는 파일 경로(scripts/cloud-init.yaml)를 저장소 기준으로 둔다
require_oci
if ((APPLY)); then
  printf '실행 모드 — 리전 %s 에 실제로 만든다. 상태 파일: %s\n' "$REGION" "$STATE_FILE"
else
  printf '미리보기 — 아무것도 만들지 않는다. 실제로 만들려면 --apply\n'
fi
case $STAGE in
  iam) stage_iam ;;
  infra) stage_infra ;;
  reserve-ip) stage_reserve_ip ;;
esac
