#!/bin/bash
cd "$(dirname "$0")" || exit 1

PORT=7788
URL="http://127.0.0.1:${PORT}"

# 若已有旧版 Vault 服务占用 7788 端口，自动平滑重启为最新版本
OLD_PIDS=$(lsof -tiTCP:${PORT} -sTCP:LISTEN 2>/dev/null)
if [ -n "${OLD_PIDS}" ]; then
  echo "检测到旧版服务占用端口 ${PORT} (PID: ${OLD_PIDS})，正在平滑重启..."
  kill ${OLD_PIDS} 2>/dev/null || true
  sleep 0.6
fi

echo "========================================"
echo "  Vault 本地文件库正在启动..."
echo "  地址: ${URL}"
echo "  按 Ctrl+C 停止服务"
echo "========================================"

(
  sleep 1
  open "${URL}" >/dev/null 2>&1
) &

node server.js
