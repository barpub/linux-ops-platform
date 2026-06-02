#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

show_menu() {
    clear
    echo "========== 进程管理模块 =========="
    echo "1. 查看进程列表"
    echo "2. 按 CPU 排序"
    echo "3. 按内存排序"
    echo "4. 搜索进程"
    echo "5. 结束进程"
    echo "6. 查看进程树"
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
            ps aux | less
            log "查看进程列表"
            ;;
        2)
            clear
            ps aux --sort=-%cpu | head -n 30
            log "按 CPU 查看进程"
            pause
            ;;
        3)
            clear
            ps aux --sort=-%mem | head -n 30
            log "按内存查看进程"
            pause
            ;;
        4)
            read -p "请输入进程关键字: " keyword
            clear
            ps aux | grep "$keyword" | grep -v grep
            log "搜索进程: $keyword"
            pause
            ;;
        5)
            require_root || { pause; continue; }
            read -p "请输入 PID: " pid
            kill "$pid" && success "已结束进程：$pid"
            log "结束进程: $pid"
            pause
            ;;
        6)
            clear
            if command_exists pstree; then
                pstree -p | less
            else
                ps -ejH | less
            fi
            log "查看进程树"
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
