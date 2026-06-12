#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

has_systemctl() {
    command_exists systemctl
}

read_service_name() {
    local prompt="$1"
    local name

    read -r -p "$prompt" name
    input_not_empty "$name" || return 1
    if ! [[ "$name" =~ ^[a-zA-Z0-9@._-]+$ ]]; then
        error "服务名格式非法：$name"
        return 1
    fi
    echo "$name"
    return 0
}

show_service_status() {
    local name

    section_title "查看服务状态"
    name="$(read_service_name "请输入服务名，例如 sshd: ")" || return 1

    if has_systemctl; then
        run_or_ask_sudo systemctl status "$name" --no-pager
    else
        run_or_ask_sudo service "$name" status
    fi
    log "查看服务状态: $name"
}

list_services() {
    section_title "服务列表"
    if has_systemctl; then
        echo "说明：显示已加载的 service 单元及其运行状态。"
        echo
        run_or_ask_sudo systemctl list-units --type=service --no-pager
    else
        run_or_ask_sudo service --status-all
    fi
    log "查看服务列表"
}

service_action() {
    local action="$1"
    local label="$2"
    local name

    section_title "$label 服务"
    name="$(read_service_name "请输入服务名: ")" || return 1

    if has_systemctl; then
        run_root_high_risk systemctl "$action" "$name"
    else
        run_root_high_risk service "$name" "$action"
    fi
    log "$label 服务: $name"
}

toggle_boot() {
    local action="$1"
    local label="$2"
    local name

    section_title "$label"
    if ! has_systemctl; then
        warning "当前系统未使用 systemd，无法管理开机自启。"
        return 1
    fi

    name="$(read_service_name "请输入服务名: ")" || return 1
    run_root_high_risk systemctl "$action" "$name"
    log "$label: $name"
}

show_menu() {
    clear
    echo "========== 系统服务管理模块 =========="
    echo "1. 查看服务列表"
    echo "2. 查看服务状态"
    echo "3. 启动服务"
    echo "4. 停止服务"
    echo "5. 重启服务"
    echo "6. 重载服务配置"
    echo "7. 设置开机自启"
    echo "8. 取消开机自启"
    echo "0. 返回主菜单"
    echo "===================================="
}

while true
do
    show_menu
    read -p "请输入功能编号: " choice

    case "$choice" in
        1) clear; list_services; pause ;;
        2) clear; show_service_status; pause ;;
        3) clear; service_action start "启动"; pause ;;
        4) clear; service_action stop "停止"; pause ;;
        5) clear; service_action restart "重启"; pause ;;
        6) clear; service_action reload "重载"; pause ;;
        7) clear; toggle_boot enable "设置开机自启"; pause ;;
        8) clear; toggle_boot disable "取消开机自启"; pause ;;
        0) exit 0 ;;
        *) error "输入错误，请重新选择！"; pause ;;
    esac
done
