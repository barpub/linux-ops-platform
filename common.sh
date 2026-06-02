#!/bin/bash

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE="$BASE_DIR/logs/ops.log"

RED="\033[31m"
GREEN="\033[32m"
YELLOW="\033[33m"
BLUE="\033[34m"
CYAN="\033[36m"
RESET="\033[0m"

log() {
    local msg="$1"
    mkdir -p "$(dirname "$LOG_FILE")"
    echo "[$(date '+%F %T')] $msg" >> "$LOG_FILE"
}

pause() {
    echo
    read -p "按回车键继续..."
}

section_title() {
    echo
    echo "=========================================="
    echo " $1"
    echo "=========================================="
}

success() {
    echo -e "${GREEN}$1${RESET}"
}

warning() {
    echo -e "${YELLOW}$1${RESET}"
}

error() {
    echo -e "${RED}$1${RESET}"
}

info() {
    echo -e "${BLUE}$1${RESET}"
}

input_not_empty() {
    if [ -z "$1" ]; then
        error "输入不能为空！"
        return 1
    fi
    return 0
}

require_root() {
    if [ "$(id -u)" -ne 0 ]; then
        error "该操作需要 root 权限，请使用 sudo 或 root 用户执行。"
        return 1
    fi
    return 0
}

show_percent_bar() {
    local percent="$1"
    local width=30
    local filled
    local empty
    local color

    percent=${percent%.*}

    if ! [[ "$percent" =~ ^[0-9]+$ ]]; then
        percent=0
    fi

    if [ "$percent" -lt 0 ]; then
        percent=0
    fi

    if [ "$percent" -gt 100 ]; then
        percent=100
    fi

    filled=$((percent * width / 100))
    empty=$((width - filled))

    if [ "$percent" -lt 60 ]; then
        color="$GREEN"
    elif [ "$percent" -lt 80 ]; then
        color="$YELLOW"
    else
        color="$RED"
    fi

    printf "["
    printf "${color}"
    for ((i=0; i<filled; i++)); do
        printf "#"
    done
    printf "${RESET}"
    for ((i=0; i<empty; i++)); do
        printf "-"
    done
    printf "] %3s%%\n" "$percent"
}

show_percent_status() {
    local percent="$1"
    percent=${percent%.*}

    if ! [[ "$percent" =~ ^[0-9]+$ ]]; then
        percent=0
    fi

    if [ "$percent" -lt 60 ]; then
        echo -e "${GREEN}正常${RESET}"
    elif [ "$percent" -lt 80 ]; then
        echo -e "${YELLOW}警告${RESET}"
    else
        echo -e "${RED}危险${RESET}"
    fi
}

command_exists() {
    command -v "$1" >/dev/null 2>&1
}

_confirm_yes() {
    case "$1" in
        y|Y|yes|YES|Yes) return 0 ;;
        *) return 1 ;;
    esac
}

_is_permission_error() {
    local err_file="$1"

    [ -f "$err_file" ] || return 1

    grep -Eqi \
        "permission denied|operation not permitted|access denied|must be root|requires root|need root|you need to be root|are you root|you must be root|superuser privileges|administrator privileges|interactive authentication required|authentication is required|polkit|not authorized|not privileged|requires superuser|Operation requires root|Got permission denied while trying to connect to the Docker daemon socket|dial unix /var/run/docker.sock: connect: permission denied|Could not open lock file .*Permission denied|Unable to acquire the dpkg frontend lock|You may not view or modify password information|Authentication token manipulation error|passwd:.*permission|无法获得锁|权限不够|权限不足|拒绝访问|不允许的操作|需要 root|需要超级用户" \
        "$err_file"
}

run_or_ask_sudo() {
    local tmp_err
    local tmp_out
    tmp_err="$(mktemp)" || {
        "$@"
        return $?
    }
    tmp_out="$(mktemp)" || {
        rm -f "$tmp_err"
        "$@"
        return $?
    }

    "$@" > >(tee "$tmp_out") 2> >(tee "$tmp_err" >&2)
    local ret=$?

    if [ $ret -eq 0 ]; then
        rm -f "$tmp_err" "$tmp_out"
        return 0
    fi

    if ! _is_permission_error "$tmp_err" && ! _is_permission_error "$tmp_out"; then
        rm -f "$tmp_err" "$tmp_out"
        return $ret
    fi

    echo
    warning "检测到命令可能因权限不足执行失败：$*"

    if [ "$(id -u)" -eq 0 ]; then
        error "当前已经是 root 用户，但命令仍然执行失败。"
        rm -f "$tmp_err" "$tmp_out"
        return $ret
    fi

    if ! command_exists sudo; then
        error "当前用户权限不足，并且系统未安装 sudo。"
        rm -f "$tmp_err" "$tmp_out"
        return $ret
    fi

    read -r -p "是否使用 sudo 重新执行该命令？[y/N]: " confirm

    if _confirm_yes "$confirm"; then
        sudo -k
        sudo "$@"
        local sudo_ret=$?
        sudo -k
        rm -f "$tmp_err" "$tmp_out"
        return $sudo_ret
    fi

    warning "已取消使用 sudo 执行。"
    rm -f "$tmp_err" "$tmp_out"
    return $ret
}

run_high_risk() {
    warning "即将执行高风险命令：$*"
    read -r -p "确认继续执行？[y/N]: " confirm

    if _confirm_yes "$confirm"; then
        run_or_ask_sudo "$@"
        return $?
    fi

    warning "已取消操作。"
    return 1
}

run_root_high_risk() {
    warning "即将执行需要 root 权限的高风险命令：$*"
    read -r -p "确认继续执行？[y/N]: " confirm

    if ! _confirm_yes "$confirm"; then
        warning "已取消操作。"
        return 1
    fi

    if [ "$(id -u)" -eq 0 ]; then
        "$@"
        return $?
    fi

    if ! command_exists sudo; then
        error "当前用户权限不足，并且系统未安装 sudo。"
        return 1
    fi

    sudo -k
    sudo "$@"
    local sudo_ret=$?
    sudo -k
    return $sudo_ret
}
