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
    mkdir -p "$(dirname "$LOG_FILE")"
    echo "[$(date '+%F %T')] $1" >> "$LOG_FILE"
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

command_exists() {
    command -v "$1" >/dev/null 2>&1
}

show_percent_bar() {
    local percent="$1"
    local width=40
    local filled
    local empty
    local color
    local status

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
        status="正常"
    elif [ "$percent" -lt 80 ]; then
        color="$YELLOW"
        status="警告"
    else
        color="$RED"
        status="危险"
    fi

    printf "["
    printf "${color}"
    for ((i=0; i<filled; i++)); do
        printf "█"
    done
    printf "${RESET}"

    for ((i=0; i<empty; i++)); do
        printf "░"
    done

    printf "] ${color}%3s%% %-4s${RESET}\n" "$percent" "$status"
}
