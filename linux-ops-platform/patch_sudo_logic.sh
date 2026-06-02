#!/usr/bin/env bash
set -e

PROJECT_DIR="$(pwd)"
BACKUP_DIR="${PROJECT_DIR}/backup_sudo_logic_$(date +%Y%m%d_%H%M%S)"

echo "======================================"
echo " 权限不足询问 sudo + 高危确认 一键补丁"
echo "======================================"
echo
echo "当前目录：$PROJECT_DIR"
echo "备份目录：$BACKUP_DIR"
echo

if [ ! -f "$PROJECT_DIR/common.sh" ]; then
    echo "错误：当前目录下未找到 common.sh"
    echo "请进入 linux-ops-platform 目录后再执行本脚本"
    exit 1
fi

mkdir -p "$BACKUP_DIR"

echo "[1/3] 备份 .sh 文件..."
find "$PROJECT_DIR" -maxdepth 2 -type f -name "*.sh" | while read -r file; do
    rel="${file#$PROJECT_DIR/}"
    mkdir -p "$BACKUP_DIR/$(dirname "$rel")"
    cp "$file" "$BACKUP_DIR/$rel"
done

echo "备份完成。"
echo

echo "[2/3] 写入 common.sh 权限函数..."

COMMON_FILE="$PROJECT_DIR/common.sh"

# 删除旧补丁块，避免重复追加
sed -i '/# ===== sudo ask logic begin =====/,/# ===== sudo ask logic end =====/d' "$COMMON_FILE"

cat >> "$COMMON_FILE" <<'EOF'

# ===== sudo ask logic begin =====

_has_command() {
    command -v "$1" >/dev/null 2>&1
}

_confirm_yes() {
    case "$1" in
        y|Y|yes|YES|Yes) return 0 ;;
        *) return 1 ;;
    esac
}

run_or_ask_sudo() {
    "$@"
    local ret=$?

    if [ $ret -eq 0 ]; then
        return 0
    fi

    echo

    if declare -F warning >/dev/null 2>&1; then
        warning "命令执行失败，可能是权限不足：$*"
    else
        echo "警告：命令执行失败，可能是权限不足：$*"
    fi

    if [ "$(id -u)" -eq 0 ]; then
        if declare -F error >/dev/null 2>&1; then
            error "当前已经是 root 用户，但命令仍然执行失败。"
        else
            echo "错误：当前已经是 root 用户，但命令仍然执行失败。"
        fi
        return $ret
    fi

    if ! _has_command sudo; then
        if declare -F error >/dev/null 2>&1; then
            error "当前用户权限不足，并且系统未安装 sudo。"
        else
            echo "错误：当前用户权限不足，并且系统未安装 sudo。"
        fi
        return $ret
    fi

    read -r -p "是否使用 sudo 重新执行该命令？[y/N]: " confirm

    if _confirm_yes "$confirm"; then
        sudo -k
        sudo "$@"
        local sudo_ret=$?
        sudo -k
        return $sudo_ret
    else
        if declare -F warning >/dev/null 2>&1; then
            warning "已取消使用 sudo 执行。"
        else
            echo "已取消使用 sudo 执行。"
        fi
        return $ret
    fi
}

run_high_risk() {
    if declare -F warning >/dev/null 2>&1; then
        warning "即将执行高危命令：$*"
    else
        echo "警告：即将执行高危命令：$*"
    fi

    read -r -p "确认继续执行？[y/N]: " confirm

    if _confirm_yes "$confirm"; then
        run_or_ask_sudo "$@"
        return $?
    else
        if declare -F warning >/dev/null 2>&1; then
            warning "已取消操作。"
        else
            echo "已取消操作。"
        fi
        return 1
    fi
}

# ===== sudo ask logic end =====
EOF

echo "common.sh 写入完成。"
echo

echo "[3/3] 批量调整脚本逻辑..."

python3 <<'PY'
import os
import re

project = os.getcwd()

high_risk_cmds = {
    "useradd",
    "userdel",
    "usermod",
    "passwd",
    "groupadd",
    "groupdel",
    "groupmod",
    "apt",
    "apt-get",
    "yum",
    "dnf",
    "systemctl",
    "service",
    "kill",
    "pkill",
    "docker",
    "reboot",
    "shutdown",
    "mount",
    "umount",
    "chmod",
    "chown",
    "chgrp",
    "crontab",
    "iptables",
    "firewall-cmd",
    "ufw",
}

ask_sudo_cmds = {
    "journalctl",
}

def should_skip_line(stripped):
    if not stripped:
        return True
    if stripped.startswith("#"):
        return True
    if "run_or_ask_sudo" in stripped:
        return True
    if "run_high_risk" in stripped:
        return True
    if stripped.startswith("require_root()"):
        return True
    return False

def replace_command_line(line):
    original = line
    newline = "\n" if line.endswith("\n") else ""
    body = line[:-1] if newline else line

    stripped = body.lstrip()
    indent = body[:len(body) - len(stripped)]

    if should_skip_line(stripped):
        return original

    # 注释掉常见 require_root 拦截
    if re.fullmatch(r'require_root\s*\|\|\s*\{\s*pause;\s*continue;\s*\}', stripped):
        return indent + '# 已禁用 root 强制拦截，改为执行时询问 sudo：' + stripped + newline

    if re.fullmatch(r'require_root\s*\|\|\s*\{\s*pause;\s*return;\s*\}', stripped):
        return indent + '# 已禁用 root 强制拦截，改为执行时询问 sudo：' + stripped + newline

    if re.fullmatch(r'require_root\s*\|\|\s*return\s+\d+', stripped):
        return indent + '# 已禁用 root 强制拦截，改为执行时询问 sudo：' + stripped + newline

    # 支持 if useradd ...; then
    m = re.match(r'^(if\s+)([a-zA-Z0-9_.-]+)(\s+.*)$', stripped)
    if m:
        prefix, cmd, rest = m.groups()
        if cmd in high_risk_cmds:
            return indent + prefix + "run_high_risk " + cmd + rest + newline
        if cmd in ask_sudo_cmds:
            return indent + prefix + "run_or_ask_sudo " + cmd + rest + newline

    # 支持普通命令行：useradd ...
    m = re.match(r'^([a-zA-Z0-9_.-]+)(\s+.*)?$', stripped)
    if m:
        cmd = m.group(1)
        rest = m.group(2) or ""

        if cmd in high_risk_cmds:
            return indent + "run_high_risk " + cmd + rest + newline

        if cmd in ask_sudo_cmds:
            return indent + "run_or_ask_sudo " + cmd + rest + newline

    # 日志 tail 特殊处理
    if re.match(r'^tail\s+.*(/var/log/|/var/log)', stripped):
        return indent + "run_or_ask_sudo " + stripped + newline

    return original

for root, dirs, files in os.walk(project):
    # 跳过备份目录和隐藏目录
    dirs[:] = [
        d for d in dirs
        if not d.startswith(".") and not d.startswith("backup_sudo_logic_")
    ]

    for name in files:
        if not name.endswith(".sh"):
            continue

        path = os.path.join(root, name)

        if name == "patch_sudo_logic.sh":
            continue

        with open(path, "r", encoding="utf-8", errors="ignore") as f:
            lines = f.readlines()

        new_lines = [replace_command_line(line) for line in lines]

        if new_lines != lines:
            with open(path, "w", encoding="utf-8") as f:
                f.writelines(new_lines)
            print("已处理：", os.path.relpath(path, project))
PY

echo
echo "======================================"
echo "补丁完成"
echo "======================================"
echo
echo "备份目录：$BACKUP_DIR"
echo
echo "现在逻辑："
echo "1. 普通命令先直接执行"
echo "2. 权限不足时询问是否使用 sudo"
echo "3. 使用 sudo 前会 sudo -k，强制重新输入密码"
echo "4. 高危命令会先要求确认"
echo
echo "建议执行："
echo "bash ops_platform.sh"
echo
