#!/usr/bin/env bash
# B3-1 리소스 정리 — provision.sh 가 만든 것을 의존 관계의 역순으로 지운다.
# 기본은 미리보기. 실제 삭제는 --apply. 지운 항목은 상태 파일에서 지워 다시 돌려도 안전하다.
set -euo pipefail
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

usage() {
  cat <<'EOF'
사용법: bash scripts/cleanup.sh STAGE [--apply]

STAGE
  infra   (실습 사용자) 인스턴스 → 부트 볼륨 확인 → 예약 IP → NSG → 서브넷
          → 보안 목록 → 라우트 테이블 → IGW → VCN → 남은 것 검색
  iam     (관리자, infra 뒤) 정책 → 구획

옵션
  --apply      실제로 지운다(없으면 미리보기 — oci 를 부르지 않는다)
  -h, --help   이 도움말

지울 OCID 는 상태 파일(.b31-state.env, STATE_FILE 로 바꿀 수 있음)에서 읽는다.
EOF
}

TENANCY_OCID=${TENANCY_OCID:-${OCI_TENANCY:-}}
STAGE=""
while (($#)); do
  case $1 in
    infra | iam) STAGE=$1 ;;
    --apply) APPLY=1 ;;
    -h | --help) usage; exit 0 ;;
    *) usage >&2; DIE_CODE=2 die "모르는 인자: $1" ;;
  esac
  shift
done
[[ -n $STAGE ]] || { usage >&2; DIE_CODE=2 die "STAGE(infra|iam) 를 하나 고른다"; }

# del VAR ARGS... — ARGS 안의 @ID@ 를 VAR 값으로 바꿔 지운다. 성공하면 상태 파일에서 VAR 를 뺀다.
# 기록이 없으면(만들지 않았거나 이미 지움) 실행 모드에선 건너뛴다.
del() {
  local var=$1
  shift
  if [[ -z ${!var:-} ]]; then
    if ((APPLY)); then
      printf '  (건너뜀: %s 기록 없음 — 만들지 않았거나 이미 지웠다)\n' "$var"
      return 0
    fi
    printf -v "$var" '<%s>' "$var"
  fi
  local args=("${@//@ID@/${!var}}")
  run "${args[@]}" || die "$var 삭제가 실패했다 — 위 오류를 해결하고 같은 명령을 다시 돌린다"
  if ((APPLY)); then state_unset "$var"; fi
}

stage_infra() {
  need COMPARTMENT_ID "상태 파일이 없다 — COMPARTMENT_ID=ocid1.compartment... 를 준다"
  # 2단계에 쓸 AD 를 지우기 전에 확인한다 — 인스턴스만 지우고 멈추면 나머지가 남아 과금된다
  need AD "상태 파일에 AD 가 없다 — AD=<가용 도메인 이름> 을 함께 준다(oci iam availability-domain list)"
  step "1/10 인스턴스 종료 — 부트 볼륨도 같이 지운다(--preserve-boot-volume false)"
  del INSTANCE_ID compute instance terminate --instance-id @ID@ \
    --preserve-boot-volume false --force --wait-for-state TERMINATED
  if ((APPLY)); then state_unset PUBLIC_IP; fi

  step "2/10 부트 볼륨(= AWS EBS)이 남지 않았는지 — 결과가 [] 여야 한다"
  run bv boot-volume list --compartment-id "$COMPARTMENT_ID" --availability-domain "$AD" \
    --all --query "data[?\"lifecycle-state\"!='TERMINATED'].\"display-name\""

  step "3/10 예약 공인 IP(= AWS Elastic IP) 해제 — reserve-ip 를 했을 때만"
  del RESERVED_IP_ID network public-ip delete --public-ip-id @ID@ --force

  step "4/10 NSG(= 보안 그룹) 삭제 — 붙어 있던 인스턴스가 없어야 지워진다"
  del NSG_ID network nsg delete --nsg-id @ID@ --force --wait-for-state TERMINATED

  step "5/10 서브넷 삭제"
  del SUBNET_ID network subnet delete --subnet-id @ID@ --force --wait-for-state TERMINATED

  step "6/10 보안 목록 삭제 — 서브넷이 없어져 이제 아무 데도 안 붙어 있다"
  del SL_ID network security-list delete --security-list-id @ID@ --force --wait-for-state TERMINATED

  step "7/10 라우트 테이블 삭제 — IGW 를 가리키는 규칙이 남아 있으면 IGW 가 안 지워진다"
  del RT_ID network route-table delete --rt-id @ID@ --force --wait-for-state TERMINATED

  step "8/10 인터넷 게이트웨이 삭제"
  del IGW_ID network internet-gateway delete --ig-id @ID@ --force --wait-for-state TERMINATED

  step "9/10 VCN(= VPC) 삭제 — 기본 라우트 테이블·보안 목록은 VCN 과 함께 사라진다"
  del VCN_ID network vcn delete --vcn-id @ID@ --force --wait-for-state TERMINATED

  step "10/10 태그 project=codyssey-aio-b31 이 붙은 살아 있는 리소스 검색 — 비어 있어야 한다"
  run search resource structured-search --query-text \
    "query all resources where (freeformTags.key = 'project' && freeformTags.value = 'codyssey-aio-b31') && lifecycleState != 'TERMINATED' && lifecycleState != 'DELETED'" \
    --query 'data.items[]."display-name"'
  if ((APPLY)); then
    # 조회용으로만 적어 둔 값도 비운다(reserve-ip 가 남긴 VNIC·사설 IP 번호 포함)
    for k in AD IMAGE_ID VNIC_ID PRIVATE_IP_ID; do state_unset "$k"; done
  fi
  printf '\n남은 것: 구획·정책(관리자가 cleanup.sh iam), 콘솔에서 만든 사용자·그룹\n'
}

stage_iam() {
  if [[ -z ${POLICY_ID:-} || -z ${COMPARTMENT_ID:-} ]]; then
    need TENANCY_OCID "Cloud Shell 에서 돌리거나 TENANCY_OCID=ocid1.tenancy... 를 준다"
  fi
  step "1/2 정책 b31-least-privilege 삭제"
  if [[ -z ${POLICY_ID:-} ]]; then
    find_id POLICY_ID 'data[0].id' iam policy list --compartment-id "$TENANCY_OCID" \
      --name b31-least-privilege
  fi
  del POLICY_ID iam policy delete --policy-id @ID@ --force --wait-for-state DELETED

  step "2/2 구획 $COMPARTMENT_NAME 삭제 — 안이 비어 있어야 하고, 끝나는 데 수 분~수십 분 걸린다"
  if [[ -z ${COMPARTMENT_ID:-} ]]; then
    find_id COMPARTMENT_ID 'data[0].id' iam compartment list --compartment-id "$TENANCY_OCID" \
      --name "$COMPARTMENT_NAME" --lifecycle-state ACTIVE
  fi
  del COMPARTMENT_ID iam compartment delete --compartment-id @ID@ --force
  printf '\n콘솔에서 마저: 사용자 b31-operator·그룹 %s 삭제, Cost Analysis 확인(docs/cleanup-checklist.md)\n' \
    "$GROUP_NAME"
}

require_oci
if ((APPLY)); then
  printf '실행 모드 — 리전 %s 에서 실제로 지운다. 상태 파일: %s\n' "$REGION" "$STATE_FILE"
else
  printf '미리보기 — 아무것도 지우지 않는다. 실제로 지우려면 --apply\n'
fi
state_load
case $STAGE in
  infra) stage_infra ;;
  iam) stage_iam ;;
esac
