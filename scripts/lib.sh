# shellcheck shell=bash
# provision.sh·cleanup.sh 공용 — 미리보기/실행 전환, OCID 상태 파일.
# 이 파일은 직접 실행하지 않고 source 한다.

B31_REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
REGION=${REGION:-ap-seoul-1}               # 원문 "서울 리전" = OCI ap-seoul-1
STATE_FILE=${STATE_FILE:-$B31_REPO/.b31-state.env}
APPLY=0                                     # 0 = 미리보기(기본), 1 = 실제 실행(--apply)

# 실습 이름 — iam/policy.txt 의 문장이 이 이름을 그대로 쓰므로 바꾸지 않는다
COMPARTMENT_NAME=codyssey-aio-b31
GROUP_NAME=b31-operators
TAGS='{"project":"codyssey-aio-b31"}'           # 만든 것마다 붙여 "정리 대상"으로 추적한다

die() { printf '오류: %s\n' "$*" >&2; exit "${DIE_CODE:-1}"; }
step() { printf '\n== %s\n' "$*"; }

# 사람이 복사해 쓸 수 있게 인자를 셸 따옴표로 감싸 찍는다
quote_arg() {
  # 홈 경로는 ~ 로 줄여 찍는다(붙여 넣으면 셸이 다시 펼친다 — 사람마다 다른 경로를 안 남긴다)
  if [[ $1 == "$HOME"/* && ${1#"$HOME"/} =~ ^[A-Za-z0-9_./-]+$ ]]; then
    printf '~/%s' "${1#"$HOME"/}"
  elif [[ $1 =~ ^[A-Za-z0-9_./:=@,+%-]+$ ]]; then
    printf '%s' "$1"
  else
    printf "'%s'" "${1//\'/\'\\\'\'}"
  fi
}
show_cmd() {
  local line="+ oci --region $REGION" a
  for a in "$@"; do line+=" $(quote_arg "$a")"; done
  printf '%s\n' "$line"
}

require_oci() {
  ((APPLY)) || return 0
  command -v oci >/dev/null 2>&1 ||
    die "oci CLI 가 없다 — OCI 콘솔의 Cloud Shell 에서 돌리거나 oci CLI 를 설치한 뒤 다시 실행"
}

# run ARGS... — 결과를 저장할 필요가 없는 명령(규칙 추가·삭제·점검)
run() {
  show_cmd "$@"
  ((APPLY)) || return 0
  oci --region "$REGION" "$@"
}

# capture VAR QUERY ARGS... — 명령을 돌려 QUERY 로 뽑은 값(대개 OCID)을 VAR 와 상태 파일에 남긴다.
# 미리보기에서는 VAR 에 <VAR> 자리표시를 넣어 다음 명령이 어디서 값을 받는지 보이게 한다.
capture() {
  local var=$1 query=$2 val
  shift 2
  show_cmd "$@" --query "$query" --raw-output
  if ((APPLY)); then
    val=$(oci --region "$REGION" "$@" --query "$query" --raw-output) ||
      die "$var 를 얻는 명령이 실패했다(위 + 줄)"
    [[ -n $val && $val != null ]] || die "$var 결과가 비었다 — 조회 조건을 확인"
    printf -v "$var" '%s' "$val"
    state_set "$var" "$val"
    printf '  → %s=%s\n' "$var" "$val"
  else
    printf -v "$var" '<%s>' "$var"
  fi
}

# find_id VAR QUERY ARGS... — capture 와 같지만 결과가 비면 멈추지 않고 VAR 를 비워 둔다.
# 정리할 때 "이미 지워져서 없음"을 실패로 보지 않기 위해 쓴다.
find_id() {
  local var=$1 query=$2 val
  shift 2
  show_cmd "$@" --query "$query" --raw-output
  if ((APPLY)); then
    val=$(oci --region "$REGION" "$@" --query "$query" --raw-output) ||
      die "$var 조회가 실패했다(위 + 줄)"
    if [[ -z $val || $val == null ]]; then
      printf '  → %s 없음\n' "$var"
      return 0
    fi
    printf -v "$var" '%s' "$val"
    printf '  → %s=%s\n' "$var" "$val"
  else
    printf -v "$var" '<%s>' "$var"
  fi
}

# 상태 파일: KEY=값 한 줄씩. source 하지 않고 형식이 맞는 줄만 읽는다(코드 실행 방지).
state_set() {
  local key=$1 val=$2 tmp
  tmp=$(mktemp "$STATE_FILE.XXXX")
  if [[ -f $STATE_FILE ]]; then grep -v "^$key=" "$STATE_FILE" >"$tmp" || true; fi
  printf '%s=%s\n' "$key" "$val" >>"$tmp"
  mv "$tmp" "$STATE_FILE"
}
state_unset() {
  local key=$1 tmp
  [[ -f $STATE_FILE ]] || return 0
  tmp=$(mktemp "$STATE_FILE.XXXX")
  grep -v "^$key=" "$STATE_FILE" >"$tmp" || true
  mv "$tmp" "$STATE_FILE"
}
# 상태 파일이 채울 수 있는 이름은 이 목록뿐이다 — PATH·REGION 같은 셸 변수를 덮지 못하게 한다
STATE_KEYS=" COMPARTMENT_ID POLICY_ID AD IMAGE_ID VCN_ID IGW_ID RT_ID SL_ID SUBNET_ID NSG_ID
  INSTANCE_ID PUBLIC_IP VNIC_ID PRIVATE_IP_ID EPHEMERAL_IP_ID RESERVED_IP_ID "
state_load() {
  local line key val
  [[ -f $STATE_FILE ]] || return 0
  while IFS= read -r line || [[ -n $line ]]; do
    [[ $line =~ ^([A-Z][A-Z0-9_]*)=([A-Za-z0-9._:@/-]+)$ ]] || continue
    key=${BASH_REMATCH[1]} val=${BASH_REMATCH[2]}   # 다음 =~ 가 BASH_REMATCH 를 덮기 전에 꺼낸다
    if [[ $STATE_KEYS =~ [[:space:]]$key[[:space:]] ]]; then
      printf -v "$key" '%s' "$val"
    else
      printf '경고: 상태 파일의 모르는 이름 %s 는 무시한다\n' "$key" >&2
    fi
  done <"$STATE_FILE"
}

# need VAR — 실행 모드에서 값이 없으면 멈춘다. 미리보기면 <VAR> 자리표시로 채운다.
need() {
  local var=$1 hint=$2
  [[ -n ${!var:-} ]] && return 0
  if ((APPLY)); then die "$var 가 없다 — $hint"; fi
  printf -v "$var" '<%s>' "$var"
}
