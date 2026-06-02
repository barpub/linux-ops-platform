#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

show_menu() {
    clear
    echo "========== 安全管理模块 =========="
    echo "1. 查看登录用户"
    echo "2. 查看最近登录记录"
    echo "3. 查看失败登录记录"
    echo "4. 查看开放端口"
    echo "5. 查看防火墙状态"
    echo "6. 查看 SSH 配置"
    echo "7. 查看 sudo 权限"
    echo "0. 返回主菜单"
    echo "================================="
}

while true
do
    show_menu
    read -p "请输入功能编号: " choice

    case "$choice" in
        1)
            clear
            who
            log "安全模块查看登录用户"
            pause
            ;;
        2)
            clear
            last | head -n 30
            log "安全模块查看最近登录"
            pause
            ;;
        3)
            clear
            run_or_ask_sudo lastb | head -n 30 || warning "无法读取失败登录记录，可能需要 root 权限"
            log "安全模块查看失败登录"
            pause
            ;;
        4)
            clear
            run_or_ask_sudo ss -tulnp || run_or_ask_sudo netstat -tulnp
            log "安全模块查看开放端口"
            pause
            ;;
        5)
            clear
            run_or_ask_sudo systemctl status firewalld || run_or_ask_sudo ufw status || run_or_ask_sudo iptables -L -n
            log "安全模块查看防火墙"
            pause
            ;;
        6)
            clear
            run_or_ask_sudo grep -Ev '^\s*#|^\s*$' /etc/ssh/sshd_config || warning "无法读取 SSH 配置"
            log "安全模块查看 SSH 配置"
            pause
            ;;
        7)
            clear
            section_title "/etc/sudoers"
            run_or_ask_sudo grep -Ev '^\s*#|^\s*$' /etc/sudoers
            section_title "/etc/sudoers.d"
            run_or_ask_sudo ls -lah /etc/sudoers.d
            log "安全模块查看 sudo 权限"
            pause
            ;;
        0)
            exit 0
            ;;
        *)
            error "输入错误，请重新选择！"
            pause
            ;;
    esac
done
