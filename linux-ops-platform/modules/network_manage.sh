#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

show_menu() {
    clear
    echo "========== 网络管理模块 =========="
    echo "1. 查看 IP 地址"
    echo "2. 查看路由"
    echo "3. 查看监听端口"
    echo "4. Ping 测试"
    echo "5. DNS 解析测试"
    echo "6. 查看网络连接"
    echo "7. 下载测试"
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
            ip addr show 2>/dev/null || ifconfig
            log "查看 IP 地址"
            pause
            ;;
        2)
            clear
            ip route show 2>/dev/null || route -n
            log "查看路由"
            pause
            ;;
        3)
            clear
            ss -tuln 2>/dev/null || netstat -tuln
            log "查看监听端口"
            pause
            ;;
        4)
            read -p "请输入目标地址: " host
            ping -c 4 "$host"
            log "Ping 测试: $host"
            pause
            ;;
        5)
            read -p "请输入域名: " domain
            nslookup "$domain" 2>/dev/null || dig "$domain" 2>/dev/null || host "$domain" 2>/dev/null
            log "DNS 解析测试: $domain"
            pause
            ;;
        6)
            clear
            ss -antp 2>/dev/null || netstat -antp 2>/dev/null
            log "查看网络连接"
            pause
            ;;
        7)
            read -p "请输入下载 URL: " url
            if command_exists curl; then
                curl -O "$url"
            elif command_exists wget; then
                wget "$url"
            else
                error "未安装 curl 或 wget"
            fi
            log "下载测试: $url"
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
