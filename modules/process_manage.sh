#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

show_menu() {
    clear
    echo "========== 进程管理模块 =========="
    echo "1. 查看所有进程"
    echo "2. 按 CPU 排序查看"
    echo "3. 按内存排序查看"
    echo "4. 查找进程"
    echo "5. 杀死进程"
    echo "6. 进程状态快照"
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
            section_title "所有进程"
            echo "说明：USER 用户，PID 进程号，%CPU CPU占用，%MEM 内存占用，COMMAND 启动命令。"
            echo "下面显示前 50 个进程。"
            echo
            ps aux | head -n 50
            log "查看所有进程"
            pause
            ;;
        2)
            clear
            section_title "CPU 占用最高的进程"
            ps aux --sort=-%cpu | head -n 20
            log "按 CPU 排序查看进程"
            pause
            ;;
        3)
            clear
            section_title "内存占用最高的进程"
            ps aux --sort=-%mem | head -n 20
            log "按内存排序查看进程"
            pause
            ;;
        4)
            read -p "请输入进程关键字: " keyword
            clear
            section_title "查找进程"
            ps aux | grep "$keyword" | grep -v grep
            log "查找进程: $keyword"
            pause
            ;;
        5)
            read -p "请输入要杀死的 PID: " pid
            input_not_empty "$pid" || { pause; continue; }
            read -p "确认杀死 PID=$pid ? [y/N]: " yn
            if [[ "$yn" == "y" || "$yn" == "Y" ]]; then
                run_high_risk kill -9 "$pid" && success "进程已杀死：$pid"
                log "杀死进程: $pid"
            else
                warning "已取消"
            fi
            pause
            ;;
        6)
            clear
            section_title "进程状态快照"
            top -bn1 | head -n 30
            log "查看进程状态快照"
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
