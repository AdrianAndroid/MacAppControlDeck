#!/bin/sh
# 双击启动：本地起一个静态服务，再用默认浏览器打开原型
cd "$(dirname "$0")" || exit 1
python3 -m http.server 8791 >/dev/null 2>&1 &
sleep 1
open "http://127.0.0.1:8791/index.html"
