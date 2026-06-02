from pathlib import Path
import re
import shutil
from datetime import datetime

path = Path("common.sh")

if not path.exists():
    raise SystemExit("错误：当前目录未找到 common.sh，请在项目根目录执行。")

src = path.read_text(encoding="utf-8")

backup = path.with_suffix(".sh.bak." + datetime.now().strftime("%Y%m%d%H%M%S"))
shutil.copy2(path, backup)

new_block = r'''_is_permission_error() {
    local err_file="$1"

    [ -f "$err_file" ] || return 1

    grep -Eqi \
        "permission denied|operation not permitted|access denied|must be root|requires root|need root|are you root|you must be root|superuser privileges|administrator privileges|interactive authentication required|authentication is required|polkit|not authorized|not privileged|requires superuser|Operation requires root|Got permission denied while trying to connect to the Docker daemon socket|dial unix /var/run/docker.sock: connect: permission denied|Could not open lock file .*Permission denied|Unable to acquire the dpkg frontend lock|无法获得锁|权限不够|权限不足|拒绝访问|不允许的操作|需要 root|需要超级用户" \
        "$err_file"
}

run_or_ask_sudo() {
    local tmp_err
    tmp_err="$(mktemp)" || {
        "$@"
        return $?
    }

    "$@" 2> >(tee "$tmp_err" >&2)
    local ret=$?

    if [ $ret -eq 0 ]; then
        rm -f "$tmp_err"
        return 0
    fi

    # 关键逻辑：不是权限问题，不询问 sudo
    if ! _is_permission_error "$tmp_err"; then
        rm -f "$tmp_err"
        return $ret
    fi

    echo

    if declare -F warning >/dev/null 2>&1; then
        warning "检测到命令可能因权限不足执行失败：$*"
    else
        echo "警告：检测到命令可能因权限不足执行失败：$*"
    fi

    if [ "$(id -u)" -eq 0 ]; then
        if declare -F error >/dev/null 2>&1; then
            error "当前已经是 root 用户，但命令仍然执行失败。"
        else
            echo "错误：当前已经是 root 用户，但命令仍然执行失败。"
        fi
        rm -f "$tmp_err"
        return $ret
    fi

    if ! _has_command sudo; then
        if declare -F error >/dev/null 2>&1; then
            error "当前用户权限不足，并且系统未安装 sudo。"
        else
            echo "错误：当前用户权限不足，并且系统未安装 sudo。"
        fi
        rm -f "$tmp_err"
        return $ret
    fi

    read -r -p "是否使用 sudo 重新执行该命令？[y/N]: " confirm

    if _confirm_yes "$confirm"; then
        sudo -k
        sudo "$@"
        local sudo_ret=$?
        sudo -k
        rm -f "$tmp_err"
        return $sudo_ret
    else
        if declare -F warning >/dev/null 2>&1; then
            warning "已取消使用 sudo 执行。"
        else
            echo "已取消使用 sudo 执行。"
        fi
        rm -f "$tmp_err"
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

'''

pattern = re.compile(
    r'run_or_ask_sudo\(\)\s*\{.*?\n\}\s*\n\s*run_high_risk\(\)\s*\{.*?\n\}',
    re.S
)

new_src, count = pattern.subn(new_block.rstrip(), src, count=1)

if count != 1:
    # 备用方案：按标记替换
    start_marker = "run_or_ask_sudo() {"
    end_marker = "# ===== sudo ask logic end ====="

    if start_marker not in src or end_marker not in src:
        raise SystemExit(
            "错误：未能定位 run_or_ask_sudo/run_high_risk 代码块，已保留备份：{}".format(backup)
        )

    start = src.index(start_marker)
    end = src.index(end_marker)
    new_src = src[:start] + new_block + src[end:]
    count = 1

path.write_text(new_src, encoding="utf-8")

print("替换完成：common.sh")
print("备份文件：{}".format(backup))
