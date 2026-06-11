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
    echo "7. 下载测试"
    echo "0. 返回主菜单"
    echo "================================="
}

while true
do
    show_menu
    read -r -p "请输入功能编号: " choice

    case "$choice" in
        1)
            clear
            section_title "IP 地址"
            echo "说明：inet 是 IPv4，inet6 是 IPv6，state UP 表示网卡启用。"
            echo
            if command_exists ip; then
                ip addr show
            elif command_exists ifconfig; then
                ifconfig
            else
                error "未检测到 ip 或 ifconfig。"
            fi
            log "查看 IP 地址"
            pause
            ;;
        2)
            clear
            section_title "路由信息"
            echo "说明：default 表示默认网关。"
            echo
            if command_exists ip; then
                ip route show
            elif command_exists route; then
                route -n
            else
                error "未检测到 ip 或 route。"
            fi
            log "查看路由信息"
            pause
            ;;
        3)
            clear
            section_title "监听端口"
            echo "说明：LISTEN 表示服务正在监听端口。"
            echo "0.0.0.0 表示所有网卡可访问，127.0.0.1 表示仅本机访问。"
            echo
            if command_exists ss; then
                run_or_ask_sudo ss -tulnp
            elif command_exists netstat; then
                run_or_ask_sudo netstat -tulnp
            else
                error "未检测到 ss 或 netstat。"
            fi
            log "查看监听端口"
            pause
            ;;
        4)
            read -r -p "请输入目标地址: " host
            input_not_empty "$host" || { pause; continue; }
            clear
            section_title "Ping 测试"
            if command_exists ping; then
                ping -c 4 "$host"
            else
                error "未检测到 ping。"
            fi
            log "Ping 测试: $host"
            pause
            ;;
        5)
            read -r -p "请输入域名: " domain
            input_not_empty "$domain" || { pause; continue; }
            clear
            section_title "DNS 解析测试"
            if command_exists dig; then
                dig "$domain"
            elif command_exists nslookup; then
                nslookup "$domain"
            else
                error "未检测到 dig 或 nslookup。"
            fi
            log "DNS 解析测试: $domain"
            pause
            ;;
        6)
            clear
            section_title "网络连接"
            echo "说明：ESTABLISHED 表示已建立连接。"
            echo
            if command_exists ss; then
                run_or_ask_sudo ss -tunap
            elif command_exists netstat; then
                run_or_ask_sudo netstat -tunap
            else
                error "未检测到 ss 或 netstat。"
            fi
            log "查看网络连接"
            pause
            ;;
        7)
            read -r -p "请输入下载测试 URL: " url
            input_not_empty "$url" || { pause; continue; }
            clear
            section_title "下载测试"
            if command_exists curl; then
                curl -L --connect-timeout 5 -o /dev/null -w "HTTP状态: %{http_code}\n总耗时: %{time_total}s\n下载速度: %{speed_download} bytes/s\n" "$url"
            elif command_exists wget; then
                wget --spider --timeout=5 "$url"
            else
                error "未检测到 curl 或 wget。"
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
