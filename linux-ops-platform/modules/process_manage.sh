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
            section_title "进程列表"
            echo "下面显示前 50 个进程。"
            echo
            ps aux | head -n 50
            log "查看进程列表"
            pause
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
            read -p "请输入 PID: " pid
            run_high_risk kill "$pid" && success "已结束进程：$pid"
            log "结束进程: $pid"
            pause
            ;;
        6)
            clear
            section_title "进程树"
            echo "下面显示前 80 行进程树。"
            echo
            if command_exists pstree; then
                pstree -p | head -n 80
            else
                ps -ejH | head -n 80
            fi
            log "查看进程树"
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

