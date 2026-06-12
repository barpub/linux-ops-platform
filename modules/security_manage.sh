#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

show_menu() {
    clear
    echo "========== 安全管理模块 =========="
    echo "1. 查看登录失败记录"
    echo "2. 查看最近登录成功记录"
    echo "3. 查看开放端口"
    echo "4. 查看防火墙状态"
    echo "5. 查看 sudo 用户"
    echo "6. 查看 SSH 配置"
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
            section_title "登录失败记录"
            echo "说明：用于排查暴力破解、异常登录等安全问题。"
            echo
            if command_exists lastb; then
                run_or_ask_sudo lastb -n 20
            else
                run_or_ask_sudo grep "Failed password" /var/log/auth.log | tail -n 20
            fi
            log "查看登录失败记录"
            pause
            ;;
        2)
            clear
            section_title "最近登录成功记录"
            last -n 20
            log "查看最近登录成功记录"
            pause
            ;;
        3)
            clear
            section_title "开放端口"
            run_or_ask_sudo ss -tulnp || run_or_ask_sudo netstat -tulnp
            log "查看开放端口"
            pause
            ;;
        4)
            clear
            section_title "防火墙状态"
            if command_exists ufw; then
                run_or_ask_sudo ufw status verbose
            elif command_exists firewall-cmd; then
                run_or_ask_sudo firewall-cmd --state
                run_or_ask_sudo firewall-cmd --list-all
            else
                warning "未检测到 ufw 或 firewalld"
            fi
            log "查看防火墙状态"
            pause
            ;;
        5)
            clear
            section_title "sudo 用户"
            echo "说明：属于 sudo 或 wheel 组的用户通常具备管理员权限。"
            echo
            getent group sudo
            getent group wheel
            log "查看 sudo 用户"
            pause
            ;;
        6)
            clear
            section_title "SSH 配置"
            echo "说明：重点关注 PermitRootLogin、PasswordAuthentication、Port。"
            echo
            run_or_ask_sudo grep -E "^(Port|PermitRootLogin|PasswordAuthentication|PubkeyAuthentication)" /etc/ssh/sshd_config
            log "查看 SSH 配置"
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
