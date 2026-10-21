#!/usr/bin/env bash
# B3-1 외부 접속 검증 — 내 PC(인스턴스 밖)에서 돌린다.
#   (B) GET http://<공인IP>/health → 200 + 본문 "OK"   ← 이 저장소가 고른 제출 방식
#   (A) GET http://<공인IP>/        → 200 (브라우저로 여는 것과 같은 요청)
# --ssh KEY 를 주면 SSH 로 들어가 인스턴스 안 점검도 한다:
#   nginx 실행 중 · curl http://localhost 200 · 아웃바운드 https://example.com · iptables 80 허용
set -uo pipefail

usage() {
  cat <<'EOF'
사용법: bash scripts/verify.sh HOST[:PORT] [--ssh KEYFILE] [--user NAME]

  HOST[:PORT]     인스턴스 공인 IP(예: 203.0.113.10). 포트는 로컬 리허설용(기본 80)
  --ssh KEYFILE   SSH 개인키 — 주면 인스턴스 안 점검 4가지를 더 한다
  --user NAME     SSH 사용자(기본 ubuntu — OCI Ubuntu 이미지 기본 계정)

종료 코드: 0 = 전부 통과, 1 = 하나라도 실패, 2 = 사용법 오류
EOF
}

TARGET="" KEY="" SSH_USER=ubuntu
while (($#)); do
  case $1 in
    --ssh | --user)
      # 값 없이 끝나면 SSH 점검을 조용히 건너뛰게 되므로 사용법 오류로 멈춘다
      [[ $# -ge 2 && -n $2 && $2 != -* ]] || { usage >&2; echo "오류: $1 뒤에 값이 필요하다" >&2; exit 2; }
      if [[ $1 == --ssh ]]; then KEY=$2; else SSH_USER=$2; fi
      shift ;;
    -h | --help) usage; exit 0 ;;
    -*) usage >&2; echo "오류: 모르는 옵션: $1" >&2; exit 2 ;;
    *) [[ -z $TARGET ]] || { usage >&2; echo "오류: HOST 는 하나만" >&2; exit 2; }; TARGET=$1 ;;
  esac
  shift
done
[[ -n $TARGET ]] || { usage >&2; echo "오류: HOST(공인 IP)가 필요하다" >&2; exit 2; }
[[ $TARGET =~ ^[A-Za-z0-9.-]+(:[0-9]{1,5})?$ ]] ||
  { echo "오류: HOST 형식이 아니다: $TARGET (예: 203.0.113.10)" >&2; exit 2; }
if [[ -n $KEY && ! -f $KEY ]]; then echo "오류: SSH 키 파일이 없다: $KEY" >&2; exit 2; fi

BASE="http://$TARGET"
passed=0 total=0
report() { # report OK? 설명
  total=$((total + 1))
  if [[ $1 == 1 ]]; then passed=$((passed + 1)); printf '[PASS] %s\n' "$2"; else printf '[FAIL] %s\n' "$2"; fi
}

BODY=$(mktemp)
trap 'rm -f "$BODY"' EXIT

# get PATH → CODE 변수에 상태 코드, BODY 파일에 본문
get() {
  CODE=$(curl -s -o "$BODY" -w '%{http_code}' --connect-timeout 5 --max-time 10 "$BASE$1")
  [[ -n $CODE ]] || CODE=000
}

printf '검증 대상: %s (%s)\n' "$BASE" "$(date '+%Y-%m-%d %H:%M:%S %Z')"

get /health
body=$(tr -d '\r' <"$BODY")
if [[ $CODE == 200 && $body == OK ]]; then
  report 1 "(B) GET /health → 200, 본문 \"OK\""
elif [[ $CODE == 000 ]]; then
  report 0 "(B) GET /health → 연결 실패(타임아웃·거부) — NSG 80·VM iptables·nginx 순으로 본다(docs/troubleshooting.md)"
else
  report 0 "(B) GET /health → $CODE, 본문 \"${body:0:40}\" (기대: 200, \"OK\")"
fi

get /
title=$(grep -o '<title>[^<]*</title>' "$BODY" | head -n 1)
if [[ $CODE == 200 ]]; then
  report 1 "(A) GET / → 200 ${title:-}"
else
  report 0 "(A) GET / → $CODE (기대: 200)"
fi

if [[ -n $KEY ]]; then
  host=${TARGET%%:*}
  printf -- '-- SSH %s@%s 로 인스턴스 안 점검\n' "$SSH_USER" "$host"
  # 원격에서는 key=value 줄만 찍고, 판정은 여기서 한다
  remote=$(ssh -i "$KEY" -o BatchMode=yes -o ConnectTimeout=10 \
    -o StrictHostKeyChecking=accept-new "$SSH_USER@$host" 'bash -s' <<'REMOTE'
echo "nginx=$(systemctl is-active nginx)"
echo "localhost=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 http://localhost/)"
echo "outbound=$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 https://example.com)"
if sudo -n iptables -C INPUT -p tcp --dport 80 -m conntrack --ctstate NEW -j ACCEPT 2>/dev/null; then
  echo "iptables80=yes"; else echo "iptables80=no"; fi
REMOTE
  )
  rc=$?
  # 출력이 일부 왔어도 ssh 가 0 이 아니면 점검을 믿지 않는다(중간에 끊긴 연결 등)
  if ((rc != 0)); then
    report 0 "SSH 접속 실패(exit $rc) — NSG 22 출발지가 지금 내 IP 인지, 키·사용자 이름을 본다"
  else
    report 1 "SSH 접속 성공 ($SSH_USER@$host)"
    val() { sed -n "s/^$1=//p" <<<"$remote" | head -n 1; }
    v=$(val nginx);      report "$([[ $v == active ]] && echo 1)" "인스턴스 nginx 상태: ${v:-?} (기대: active)"
    v=$(val localhost);  report "$([[ $v == 200 ]] && echo 1)" "인스턴스 curl http://localhost → ${v:-?} (기대: 200)"
    v=$(val outbound);   report "$([[ $v =~ ^[23][0-9][0-9]$ ]] && echo 1)" "아웃바운드 curl https://example.com → ${v:-?} (기대: 2xx/3xx)"
    v=$(val iptables80); report "$([[ $v == yes ]] && echo 1)" "VM iptables 80 허용 규칙: ${v:-?} (기대: yes)"
  fi
fi

printf '결과: %d/%d 통과\n' "$passed" "$total"
((passed == total))
