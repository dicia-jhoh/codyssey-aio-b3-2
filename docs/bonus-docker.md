# 보너스 2 — 인스턴스 위에서 Docker 컨테이너로 웹 서비스 (OCI)

> [!IMPORTANT]
> **실측 전 절차서다.** 아래 명령은 아직 인스턴스에서 돌려 보지 않았다. 👀 칸과 스크린샷 2장(`docker ps`, 외부 접속)은 ⏳ —
> 실제로 돌린 뒤 그 출력을 붙인다. 이 PC 에서 Docker 로 미리 돌려 보지도 않았다(브리프: 로컬 리허설은 Docker 없이).

> 🧒 지금까지는 인스턴스에 nginx 를 「직접 설치」했다. 보너스 2는 nginx 를 **도시락통(컨테이너)** 에 담아 실행한다 —
> 통째로 옮기고, 버리고, 다시 꺼내기 쉽다. 손님(외부 요청)은 똑같이 80번 문으로 들어오고, 문 안쪽에서 도시락통으로 넘겨진다.

| 항목 | 값 |
|---|---|
| 컨테이너 이미지 | `nginx:1.27-alpine` (Docker Hub 공개 이미지) |
| 실행 방식 | `docker run -d --restart unless-stopped` (인스턴스가 재부팅돼도 다시 뜬다) |
| 포트 매핑 | 인스턴스 `0.0.0.0:80` → 컨테이너 `80` (`-p 80:80`) |
| 설정 | `/opt/b31/default.conf` → 컨테이너 `/etc/nginx/conf.d/default.conf` (읽기 전용) — `/health` 는 그대로 200 `OK` |
| 페이지 | cloud-init 이 만든 `/var/www/b31` → 컨테이너 `/usr/share/nginx/html` (읽기 전용) |
| 바뀌지 않는 것 | NSG(80·22), VM iptables 80 허용, verify.sh — 바깥에서 보면 똑같다 |

## 절차

1. **SSH 로 인스턴스에 들어간다.** 내 PC 에서(키와 IP 는 README 따라 하기 10단계와 같다):

   ```bash
   # 내 PC 에서
   ssh -i ~/.ssh/b31 ubuntu@<공인IP>
   ```

2. **Docker 를 설치하고 켠다.** Ubuntu 저장소의 `docker.io` 패키지를 쓴다:

   ```bash
   # 인스턴스 안에서
   sudo apt-get update
   sudo apt-get install -y docker.io
   sudo systemctl enable --now docker
   ```

   👀 ⏳ 실측 후 이 자리에 — `sudo docker version` 출력

3. **80번 문을 컨테이너에 넘긴다.** 호스트 nginx 가 80 을 쥐고 있으면 컨테이너가 같은 포트를 못 연다:

   ```bash
   # 인스턴스 안에서 — 호스트 nginx 를 끄고 부팅 때도 안 뜨게
   sudo systemctl disable --now nginx
   ```

4. **컨테이너용 nginx 설정을 만든다.** 내용은 cloud-init 의 사이트 설정과 같다(`/health` = 200 `OK`):

   ```bash
   # 인스턴스 안에서
   sudo mkdir -p /opt/b31
   sudo tee /opt/b31/default.conf >/dev/null <<'EOF'
   server {
       listen 80;
       server_name _;
       root /usr/share/nginx/html;
       index index.html;
       location = /health {
           default_type text/plain;
           return 200 "OK\n";
       }
       location / {
           try_files $uri $uri/ =404;
       }
   }
   EOF
   ```

5. **컨테이너를 띄운다.** 이미지는 처음 한 번 인터넷(IGW 경유 아웃바운드)에서 받아 온다:

   ```bash
   # 인스턴스 안에서
   sudo docker run -d --name b31-web --restart unless-stopped -p 80:80 \
     -v /opt/b31/default.conf:/etc/nginx/conf.d/default.conf:ro \
     -v /var/www/b31:/usr/share/nginx/html:ro \
     nginx:1.27-alpine
   ```

6. **인스턴스 안에서 확인한다** — `STATUS` 가 `Up …`, `PORTS` 가 `0.0.0.0:80->80/tcp` 여야 하고, localhost 가 200 이어야 한다:

   ```bash
   # 인스턴스 안에서
   sudo docker ps
   curl -s -o /dev/null -w '%{http_code}\n' http://localhost/
   curl -s http://localhost/health
   ```

   👀 ⏳ 실측 후 이 자리에 — 스크린샷 1: `docker ps` (컨테이너 Up)

7. **밖에서 확인한다.** 내 PC 에서 같은 검증 스크립트를 돌린다:

   ```bash
   # 내 PC 에서, 저장소 폴더 안에서
   bash scripts/verify.sh <공인IP>
   ```

   👀 ⏳ 실측 후 이 자리에 — 스크린샷 2: 외부 `/health` 결과. (`--ssh` 점검의 「nginx 상태」는 호스트 nginx 를 껐으므로 `inactive` 로 FAIL 이 나는 게 맞다 — 보너스 2에서는 `--ssh` 없이 돌린다.)

## 예상 함정 (⏳ 실측 때 확인)

- **FORWARD 체인의 REJECT** — Oracle Ubuntu 이미지의 `/etc/iptables/rules.v4` 에는 INPUT 뿐 아니라 `-A FORWARD -j REJECT` 도 있다.
  컨테이너로 가는 요청은 INPUT 이 아니라 FORWARD 를 지난다. Docker 는 자기 규칙을 FORWARD **맨 위**에 넣어 보통은 문제없지만,
  `netfilter-persistent` 가 나중에 규칙을 다시 읽으면 순서가 바뀔 수 있다. 밖에서 안 열리면 이것부터 본다:

  ```bash
  # 인스턴스 안에서 — DOCKER 관련 줄이 REJECT 줄보다 위(번호가 작음)에 있어야 한다
  sudo iptables -L FORWARD -n --line-numbers
  ```

- **정리** — 보너스 2를 했어도 클라우드 쪽 정리 대상은 늘지 않는다(컨테이너는 인스턴스 안에 있다). 인스턴스를 종료하면 함께 사라진다.
