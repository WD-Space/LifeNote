#!/usr/bin/env bash
# 本地全门禁：分析/测试/反模式/构建/HTTP/可选浏览器走查。
# SKIP_BUILD=1 可跳过构建；E2E=1 追加浏览器走查。
set -euo pipefail
cd "$(dirname "$0")/.."

PORT="${PORT:-8787}"
ROUND="${ROUND:-current}"

echo "== flutter analyze =="
flutter analyze

echo "== flutter test =="
flutter test

echo "== lint patterns =="
python3 tool/lint_patterns.py --json-out e2e/reports/${ROUND}/lint_patterns.json

if [[ "${SKIP_BUILD:-0}" != "1" ]]; then
  echo "== build web =="
  bash tool/build_web.sh
fi

server_pid=""
cleanup() {
  if [[ -n "$server_pid" ]] && kill -0 "$server_pid" 2>/dev/null; then
    kill "$server_pid" 2>/dev/null || true
    wait "$server_pid" 2>/dev/null || true
  fi
}
trap cleanup EXIT

echo "== start local server =="
(
  cd site_publish
  PORT="$PORT" python3 web_server.py
) > e2e/reports/${ROUND}/web_server.log 2>&1 &
server_pid=$!

for _ in $(seq 1 40); do
  if curl -fsS "http://127.0.0.1:${PORT}/" -o /dev/null; then
    break
  fi
  sleep 0.25
done

echo "== verify http =="
python3 tool/verify_http.py --port "$PORT" --json-out "e2e/reports/${ROUND}/verify_http.json"

if [[ "${E2E:-0}" == "1" ]]; then
  echo "== browser walkthrough =="
  python3 e2e/walkthrough.py --url "http://127.0.0.1:${PORT}" --round "$ROUND"
  python3 e2e/compare_shots.py --current "e2e/reports/${ROUND}" --out "e2e/reports/${ROUND}/compare.json"
fi

echo "== finalize report =="
python3 e2e/finalize_report.py --round "$ROUND"

echo "门禁通过"
