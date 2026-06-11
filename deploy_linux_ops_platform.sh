#!/bin/bash

set -euo pipefail

SOURCE_DIR="$(cd "$(dirname "$0")" && pwd)"
TARGET_DIR="${1:-$SOURCE_DIR/dist/linux-ops-platform}"

if [ "$TARGET_DIR" = "$SOURCE_DIR" ]; then
    echo "错误：目标目录不能与当前源码目录相同。"
    exit 1
fi

echo "正在部署 Linux 运维管理平台..."
echo "源目录：$SOURCE_DIR"
echo "目标目录：$TARGET_DIR"

mkdir -p "$TARGET_DIR/modules" "$TARGET_DIR/logs"

copy_file() {
    local src="$1"
    local dst="$2"

    if [ ! -f "$src" ]; then
        echo "错误：缺少源文件 $src"
        exit 1
    fi

    cp "$src" "$dst"
}

copy_file "$SOURCE_DIR/ops_platform.sh" "$TARGET_DIR/ops_platform.sh"
copy_file "$SOURCE_DIR/common.sh" "$TARGET_DIR/common.sh"

for module in "$SOURCE_DIR/modules/"*.sh; do
    copy_file "$module" "$TARGET_DIR/modules/$(basename "$module")"
done

touch "$TARGET_DIR/logs/ops.log"
chmod +x "$TARGET_DIR/ops_platform.sh" "$TARGET_DIR/common.sh" "$TARGET_DIR/modules/"*.sh

cat > "$TARGET_DIR/README.md" <<'README'
# Linux 运维管理平台

运行方式：

```bash
bash ops_platform.sh
```

建议在 Linux Bash 环境运行。涉及用户、软件、定时任务、Docker 等操作时，脚本会在需要权限时提示是否使用 sudo；删除、杀进程、卸载等高风险操作会再次确认。
README

echo
echo "Linux 运维管理平台部署完成"
echo "进入目录：cd \"$TARGET_DIR\""
echo "启动命令：bash ops_platform.sh"
