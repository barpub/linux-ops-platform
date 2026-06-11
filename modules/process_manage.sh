#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

show_menu() {
    ui_header "进程管理模块" "查看、搜索、终止进程，并用色块面板观察资源占用"
    ui_menu_item "1" "查看所有进程" "显示前 50 个进程" "$BG_BLUE"
    ui_menu_item "2" "按 CPU 排序查看" "CPU 占用最高的进程" "$BG_MAGENTA"
    ui_menu_item "3" "按内存排序查看" "内存占用最高的进程" "$BG_YELLOW"
    ui_menu_item "4" "查找进程" "按关键字搜索进程" "$BG_CYAN"
    ui_menu_item "5" "杀死进程" "校验 PID 后终止" "$BG_RED"
    ui_menu_item "6" "进程状态快照" "top 一次性快照" "$BG_GREEN"
    ui_menu_item "7" "可视化进程面板" "CPU/内存色块排行" "$BG_BLUE"
    ui_line
    ui_menu_item "0" "返回主菜单" "" "$BG_WHITE"
}

show_visual_process_dashboard() {
    local pid
    local user
    local cpu
    local mem
    local comm

    ui_header "可视化进程面板" "按 CPU 使用率排序，显示前 10 个进程"
    printf "%-8s %-12s %-31s %-25s %s\n" "PID" "USER" "CPU" "MEM" "COMMAND"
    ui_line

    ps -eo pid,user,pcpu,pmem,comm --no-headers --sort=-pcpu 2>/dev/null | head -n 10 | while read -r pid user cpu mem comm; do
        printf "%-8s %-12s " "$pid" "$user"
        show_compact_bar "$cpu" 18
        printf " "
        show_compact_bar "$mem" 12
        printf " %s\n" "$comm"
    done

    echo
    ui_badge "绿色 < 60%" "$BG_GREEN"
    printf "  "
    ui_badge "黄色 60-79%" "$BG_YELLOW"
    printf "  "
    ui_badge "红色 >= 80%" "$BG_RED"
    echo
    log "查看可视化进程面板"
}

while true
do
    show_menu
    read -r -p "请输入功能编号: " choice

    case "$choice" in
        1)
            clear
            section_title "所有进程"
            echo "说明：USER 用户，PID 进程号，%CPU CPU 占用，%MEM 内存占用，COMMAND 启动命令。"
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
            read -r -p "请输入进程关键字: " keyword
            input_not_empty "$keyword" || { pause; continue; }
            clear
            section_title "查找进程"
            if command_exists pgrep; then
                pgrep -af "$keyword" || warning "未找到匹配进程"
            else
                ps aux | grep -F "$keyword" | grep -v grep || warning "未找到匹配进程"
            fi
            log "查找进程: $keyword"
            pause
            ;;
        5)
            read -r -p "请输入要杀死的 PID: " pid
            input_not_empty "$pid" || { pause; continue; }
            if ! is_positive_integer "$pid"; then
                error "PID 必须是正整数。"
                pause
                continue
            fi
            if [ "$pid" -eq 1 ]; then
                error "拒绝终止 PID 1。"
                pause
                continue
            fi
            if ! ps -p "$pid" >/dev/null 2>&1; then
                error "进程不存在：$pid"
                pause
                continue
            fi
            ps -p "$pid" -o pid,user,stat,comm,args
            read -r -p "确认终止 PID=$pid ? [y/N]: " yn
            if [[ "$yn" == "y" || "$yn" == "Y" ]]; then
                run_high_risk kill "$pid" && success "已发送终止信号：$pid"
                log "终止进程: $pid"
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
        7)
            show_visual_process_dashboard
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
