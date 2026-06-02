#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

show_menu() {
    clear
    echo "========== 网络管理模块 =========="
    echo "1. 查看 IP 地址"
    echo "2. 查看路由信息"
    echo "3. 查看监听端口"
    echo "4. Ping 测试"
    echo "5. DNS 解析测试"
    echo "6. 查看网络连接"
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
            section_title "IP 地址"
            echo "说明：inet 是 IPv4，inet6 是 IPv6，state UP 表示网卡启用。"
            echo
            ip addr show 2>/dev/null || ifconfig
            log "查看 IP 地址"
            pause
            ;;
        2)
            clear
            section_title "路由信息"
            echo "说明：default 表示默认网关。"
            echo
            ip route show 2>/dev/null || route -n
            log "查看路由信息"
            pause
            ;;
        3)
            clear
            section_title "监听端口"
            echo "说明：LISTEN 表示服务正在监听端口。"
            echo "0.0.0.0 表示所有网卡可访问，127.0.0.1 表示仅本机访问。"
            echo
            run_or_ask_sudo ss -tulnp || run_or_ask_sudo netstat -tulnp
            log "查看监听端口"
            pause
            ;;
        4)
            read -p "请输入目标地址: " host
            clear
            section_title "Ping 测试"
            ping -c 4 "$host"
            log "Ping 测试: $host"
            pause
            ;;
        5)
            read -p "请输入域名: " domain
            clear
            section_title "DNS 解析测试"
            if command_exists dig; then
                dig "$domain"
            else
                nslookup "$domain"
            fi
            log "DNS 解析测试: $domain"
            pause
            ;;
        6)
            clear
            section_title "网络连接"
            echo "说明：ESTABLISHED 表示已建立连接。"
            echo
            run_or_ask_sudo ss -tunap || run_or_ask_sudo netstat -tunap
            log "查看网络连接"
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
