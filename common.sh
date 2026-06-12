#!/bin/bash

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE="$BASE_DIR/logs/ops.log"
TASK_LOG_FILE="$BASE_DIR/logs/task.log"

RED="\033[31m"
GREEN="\033[32m"
YELLOW="\033[33m"
BLUE="\033[34m"
MAGENTA="\033[35m"
CYAN="\033[36m"
BLACK="\033[30m"
WHITE="\033[37m"
BOLD="\033[1m"
DIM="\033[2m"
BG_RED="\033[41m"
BG_GREEN="\033[42m"
BG_YELLOW="\033[43m"
BG_BLUE="\033[44m"
BG_MAGENTA="\033[45m"
BG_CYAN="\033[46m"
BG_WHITE="\033[47m"
BG_GRAY="\033[100m"
RESET="\033[0m"

log() {
    local msg="$1"
    mkdir -p "$(dirname "$LOG_FILE")"
    echo "[$(date '+%F %T')] $msg" >> "$LOG_FILE"
}

task_record() {
    local level="$1"
    local msg="$2"

    mkdir -p "$(dirname "$TASK_LOG_FILE")"
    echo "[$(date '+%F %T')] [$level] $msg" >> "$TASK_LOG_FILE"
}

pause() {
    echo
    read -p "按回车键继续..."
}

section_title() {
    echo
    echo -e "${BOLD}${CYAN}==========================================${RESET}"
    echo -e " ${BOLD}$1${RESET}"
    echo -e "${BOLD}${CYAN}==========================================${RESET}"
}

ui_line() {
    printf "%b\n" "${DIM}──────────────────────────────────────────${RESET}"
}

ui_header() {
    local title="$1"
    local subtitle="${2:-}"

    clear
    echo -e "${BG_BLUE}${WHITE}${BOLD}  $title  ${RESET}"
    [ -n "$subtitle" ] && echo -e "${DIM}$subtitle${RESET}"
    ui_line
}

ui_menu_item() {
    local number="$1"
    local title="$2"
    local desc="${3:-}"
    local color="${4:-$BG_CYAN}"
    local fg="$WHITE"

    [ "$color" = "$BG_WHITE" ] && fg="$BLACK"
    printf " %b %2s %b %b%-18s%b %s\n" "$color$fg$BOLD" "$number" "$RESET" "$BOLD" "$title" "$RESET" "$desc"
}

ui_badge() {
    local text="$1"
    local color="${2:-$BG_BLUE}"
    local fg="$WHITE"

    [ "$color" = "$BG_WHITE" ] && fg="$BLACK"
    printf "%b %s %b" "$color$fg$BOLD" "$text" "$RESET"
}

bar_color_for_percent() {
    local percent="$1"

    percent=${percent%.*}
    if ! [[ "$percent" =~ ^[0-9]+$ ]]; then
        percent=0
    fi

    if [ "$percent" -lt 60 ]; then
        printf "%b" "$GREEN"
    elif [ "$percent" -lt 80 ]; then
        printf "%b" "$YELLOW"
    else
        printf "%b" "$RED"
    fi
}

show_compact_bar() {
    local percent="$1"
    local width="${2:-24}"
    local filled
    local empty
    local color

    percent=${percent%.*}
    if ! [[ "$percent" =~ ^[0-9]+$ ]]; then
        percent=0
    fi
    [ "$percent" -lt 0 ] && percent=0
    [ "$percent" -gt 100 ] && percent=100

    filled=$((percent * width / 100))
    if [ "$percent" -gt 0 ] && [ "$filled" -eq 0 ]; then
        filled=1
    fi
    empty=$((width - filled))
    color="$(bar_color_for_percent "$percent")"

    printf "["
    for ((i=0; i<filled; i++)); do
        printf "%b█%b" "$color$BOLD" "$RESET"
    done
    for ((i=0; i<empty; i++)); do
        printf "%b░%b" "$DIM" "$RESET"
    done
    printf "] %3s%%" "$percent"
}

task_begin() {
    local title="$1"

    task_record "START" "$title"
    echo
    ui_badge "开始" "$BG_BLUE"
    printf " %b%s%b\n" "$BOLD" "$title" "$RESET"
    ui_line
}

task_step() {
    local current="$1"
    local total="$2"
    local text="$3"
    local percent=0

    if [ "$total" -gt 0 ]; then
        percent=$((current * 100 / total))
    fi

    printf "%b[%2s/%-2s]%b " "$BOLD" "$current" "$total" "$RESET"
    show_compact_bar "$percent" 20
    printf " %s\n" "$text"
    task_record "STEP" "$current/$total $text"
}

task_done() {
    local text="${1:-操作完成}"

    task_record "DONE" "$text"
    ui_line
    ui_badge "完成" "$BG_GREEN"
    printf " %b%s%b\n" "$BOLD" "$text" "$RESET"
}

task_fail() {
    local text="${1:-操作失败}"

    task_record "FAIL" "$text"
    ui_line
    ui_badge "失败" "$BG_RED"
    printf " %b%s%b\n" "$BOLD" "$text" "$RESET"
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

is_positive_integer() {
    [[ "$1" =~ ^[1-9][0-9]*$ ]]
}

is_valid_name() {
    [[ "$1" =~ ^[a-z_][a-z0-9_-]*[$]?$ ]]
}

is_valid_mode() {
    [[ "$1" =~ ^[0-7]{3,4}$ ]]
}

is_dangerous_path() {
    local path="$1"
    local normalized

    normalized="${path%/}"

    case "$normalized" in
        ""|"/"|"."|".."|"~"|"$HOME"|"/home"|"/root"|"/etc"|"/usr"|"/bin"|"/sbin"|"/var"|"/tmp"|"/boot"|"/dev"|"/proc"|"/sys")
            return 0
            ;;
    esac

    case "$path" in
        *".."*|*'*'*|*'?'*)
            return 0
            ;;
    esac

    return 1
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
    if [ "$percent" -gt 0 ] && [ "$filled" -eq 0 ]; then
        filled=1
    fi
    empty=$((width - filled))

    color="$(bar_color_for_percent "$percent")"

    printf "["
    for ((i=0; i<filled; i++)); do
        printf "%b█%b" "$color$BOLD" "$RESET"
    done
    for ((i=0; i<empty; i++)); do
        printf "%b░%b" "$DIM" "$RESET"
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
