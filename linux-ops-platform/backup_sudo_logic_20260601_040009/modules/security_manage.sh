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
            lastb 2>/dev/null | head -n 30 || warning "无法读取失败登录记录，可能需要 root 权限"
            log "安全模块查看失败登录"
            pause
            ;;
        4)
            clear
            ss -tulnp 2>/dev/null || netstat -tulnp 2>/dev/null
            log "安全模块查看开放端口"
            pause
            ;;
        5)
            clear
            systemctl status firewalld 2>/dev/null || ufw status 2>/dev/null || iptables -L -n 2>/dev/null
            log "安全模块查看防火墙"
            pause
            ;;
        6)
            clear
            grep -Ev '^\s*#|^\s*$' /etc/ssh/sshd_config 2>/dev/null || warning "无法读取 SSH 配置"
            log "安全模块查看 SSH 配置"
            pause
            ;;
        7)
            clear
            section_title "/etc/sudoers"
            grep -Ev '^\s*#|^\s*$' /etc/sudoers 2>/dev/null
            section_title "/etc/sudoers.d"
            ls -lah /etc/sudoers.d 2>/dev/null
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
