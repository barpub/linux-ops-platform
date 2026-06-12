#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

show_menu() {
    clear
    echo "========== 定时任务管理模块 =========="
    echo "1. 查看当前用户定时任务"
    echo "2. 添加当前用户定时任务"
    echo "3. 删除当前用户所有定时任务"
    echo "4. 查看系统级定时任务目录"
    echo "5. 查看 cron 服务状态"
    echo "0. 返回主菜单"
    echo "===================================="
}

while true
do
    show_menu
    read -p "请输入功能编号: " choice

    case "$choice" in
        1)
            clear
            section_title "当前用户定时任务"
            echo "说明："
            echo "格式：分钟 小时 日期 月份 星期 命令"
            echo "例如：*/5 * * * * echo hello 表示每 5 分钟执行一次。"
            echo
            run_or_ask_sudo crontab -l || warning "当前用户没有定时任务"
            log "查看定时任务"
            pause
            ;;
        2)
            clear
            section_title "添加当前用户定时任务"
            echo "请输入完整 cron 表达式，例如：*/5 * * * * echo hello"
            echo
            read -r -p "任务内容: " cron_line
            input_not_empty "$cron_line" || { pause; continue; }
            (crontab -l 2>/dev/null; echo "$cron_line") | crontab - && success "定时任务添加成功"
            log "添加当前用户定时任务: $cron_line"
            pause
            ;;
        3)
            read -p "确认删除当前用户所有定时任务？[y/N]: " yn
            if [[ "$yn" == "y" || "$yn" == "Y" ]]; then
                run_high_risk crontab -r
                success "已删除当前用户所有定时任务"
                log "删除当前用户定时任务"
            else
                warning "已取消"
            fi
            pause
            ;;
        4)
            clear
            section_title "系统级定时任务"
            echo "/etc/crontab:"
            [ -f /etc/crontab ] && run_or_ask_sudo cat /etc/crontab
            echo
            echo "/etc/cron.d:"
            run_or_ask_sudo ls -al /etc/cron.d
            log "查看系统级定时任务"
            pause
            ;;
        5)
            clear
            section_title "cron 服务状态"
            run_or_ask_sudo systemctl status cron || run_or_ask_sudo systemctl status crond || run_or_ask_sudo service cron status || run_or_ask_sudo service crond status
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
