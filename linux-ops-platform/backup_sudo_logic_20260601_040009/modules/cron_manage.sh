#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

show_menu() {
    clear
    echo "========== 定时任务管理模块 =========="
    echo "1. 查看当前用户定时任务"
    echo "2. 编辑当前用户定时任务"
    echo "3. 查看系统定时任务目录"
    echo "4. 查看 cron 服务状态"
    echo "0. 返回主菜单"
    echo "====================================="
}

while true
do
    show_menu
    read -p "请输入功能编号: " choice

    case "$choice" in
        1)
            clear
            crontab -l 2>/dev/null || warning "当前用户没有定时任务"
            log "查看当前用户定时任务"
            pause
            ;;
        2)
            crontab -e
            log "编辑当前用户定时任务"
            ;;
        3)
            clear
            section_title "/etc/crontab"
            cat /etc/crontab 2>/dev/null
            section_title "/etc/cron.d"
            ls -lah /etc/cron.d 2>/dev/null
            section_title "/etc/cron.daily"
            ls -lah /etc/cron.daily 2>/dev/null
            log "查看系统定时任务目录"
            pause
            ;;
        4)
            clear
            systemctl status cron 2>/dev/null || systemctl status crond 2>/dev/null || service cron status 2>/dev/null || service crond status 2>/dev/null
            log "查看 cron 服务状态"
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
