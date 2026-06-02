#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$BASE_DIR/common.sh"

show_main_menu() {
    clear
    echo "=========================================="
    echo "             Linux 运维管理平台"
    echo "=========================================="
    echo " 1. 系统信息与监控"
    echo "------------------------------------------"
    echo " 2. 用户管理"
    echo " 3. 文件管理"
    echo " 4. 进程管理"
    echo " 5. 网络管理"
    echo " 6. 软件管理"
    echo " 7. 定时任务管理"
    echo " 8. 安全管理"
    echo " 9. Docker 管理"
    echo "10. Git 管理"
    echo "------------------------------------------"
    echo " 0. 退出系统"
    echo "=========================================="
}

show_system_menu() {
    clear
    echo "=========================================="
    echo "             系统信息与监控"
    echo "=========================================="
    echo " 1. 项目信息"
    echo " 2. 当前用户信息"
    echo " 3. 系统基础信息"
    echo " 4. 可视化状态总览"
    echo " 5. 系统状态快照"
    echo " 6. 磁盘使用详情"
    echo " 7. 内存使用详情"
    echo " 8. 进程查看"
    echo " 9. 网络信息"
    echo "10. 系统日志查看"
    echo "------------------------------------------"
    echo " 0. 返回主菜单"
    echo "=========================================="
}

show_project_info() {
    clear
    section_title "项目信息"
    echo "项目名称      ：Linux 运维管理平台"
    echo "项目类型      ：Shell 脚本运维工具"
    echo "主要功能      ：系统监控、用户管理、文件管理、进程管理、网络管理等"
    echo "运行方式      ：bash ops_platform.sh"
    echo "日志文件      ：$LOG_FILE"
    log "查看项目信息"
}

show_current_user_info() {
    clear
    section_title "当前用户信息"
    echo "当前用户名    ：$(whoami)"
    echo "当前 UID      ：$(id -u)"
    echo "当前 GID      ：$(id -g)"
    echo "所属用户组    ：$(id -nG)"
    echo "当前目录      ：$(pwd)"
    echo "登录终端      ：$(tty 2>/dev/null || echo '未知')"
    log "查看当前用户信息"
}

show_system_basic_info() {
    clear
    section_title "系统基础信息"
    echo "主机名        ：$(hostname)"
    echo "系统内核      ：$(uname -r)"
    echo "系统架构      ：$(uname -m)"
    if [ -f /etc/os-release ]; then
        echo "操作系统      ：$(grep PRETTY_NAME /etc/os-release | cut -d= -f2 | tr -d '"')"
    else
        echo "操作系统      ：$(uname -o)"
    fi
    echo "运行时间      ：$(uptime -p 2>/dev/null)"
    echo "当前时间      ：$(date '+%F %T')"
    log "查看系统基础信息"
}

get_cpu_usage() {
    local idle
    local usage

    idle=$(top -bn1 | grep "Cpu(s)" | awk -F',' '{print $4}' | awk '{print $1}')

    if [ -z "$idle" ]; then
        idle=$(top -bn1 | grep "%Cpu" | awk -F',' '{print $4}' | awk '{print $1}')
    fi

    if [ -z "$idle" ]; then
        echo 0
        return
    fi

    usage=$(awk "BEGIN {printf \"%.0f\", 100 - $idle}")
    echo "$usage"
}

show_cpu_bar() {
    local cpu_usage
    cpu_usage=$(get_cpu_usage)
    printf "%-14s ：" "CPU 使用率"
    show_percent_bar "$cpu_usage"
}

show_memory_bar() {
    local total
    local used
    local percent

    total=$(free -m | awk '/^Mem:/ {print $2}')
    used=$(free -m | awk '/^Mem:/ {print $3}')

    if [ -z "$total" ] || [ "$total" -eq 0 ]; then
        printf "%-14s ：无法获取\n" "内存使用率"
        return
    fi

    percent=$((used * 100 / total))
    printf "%-14s ：" "内存使用率"
    show_percent_bar "$percent"
}

show_swap_bar() {
    local total
    local used
    local percent

    total=$(free -m | awk '/^Swap:/ {print $2}')
    used=$(free -m | awk '/^Swap:/ {print $3}')

    if [ -z "$total" ] || [ "$total" -eq 0 ]; then
        percent=0
    else
        percent=$((used * 100 / total))
    fi

    printf "%-14s ：" "Swap 使用率"
    show_percent_bar "$percent"
}

show_root_disk_bar() {
    local percent
    percent=$(df -h / | awk 'NR==2 {print $5}' | tr -d '%')

    if [ -z "$percent" ]; then
        percent=0
    fi

    printf "%-14s ：" "根分区使用率"
    show_percent_bar "$percent"
}

show_visual_status() {
    clear
    section_title "系统可视化状态总览"

    echo "说明："
    echo "绿色：正常，使用率低于 60%"
    echo "黄色：警告，使用率 60% 到 79%"
    echo "红色：危险，使用率 80% 及以上"
    echo

    show_cpu_bar
    show_memory_bar
    show_swap_bar
    show_root_disk_bar

    section_title "系统负载"
    echo "当前负载      ：$(uptime | awk -F'load average:' '{print $2}')"
    echo "运行时间      ：$(uptime -p 2>/dev/null)"
    echo "当前时间      ：$(date '+%F %T')"

    section_title "进程和登录信息"
    echo "进程总数      ：$(ps aux | wc -l)"
    echo "当前登录用户数：$(who | wc -l)"

    log "查看系统可视化状态总览"
}

show_realtime_status() {
    clear
    section_title "实时系统状态"
    echo "说明：下面显示一次性系统状态快照。"
    echo
    log "查看实时系统状态"
    top -bn1 | head -n 20
}

show_disk_info() {
    clear
    section_title "磁盘使用详情"

    printf "%-25s %-10s %-10s %-10s %-10s %-20s\n" "文件系统" "总大小" "已用" "可用" "使用率" "挂载点"
    echo "--------------------------------------------------------------------------------"
    df -h | awk 'NR>1 {
        printf "%-25s %-10s %-10s %-10s %-10s %-20s\n", $1, $2, $3, $4, $5, $6
    }'

    section_title "磁盘使用率彩色进度条"

    df -h | awk 'NR>1 {print $1, $5, $6}' | while read fs use mount; do
        percent=${use%\%}
        printf "%-25s %-20s " "$fs" "$mount"
        show_percent_bar "$percent"
    done

    section_title "磁盘分区信息"
    lsblk 2>/dev/null || warning "当前系统不支持 lsblk"

    log "查看磁盘使用详情"
}

show_memory_info() {
    clear
    section_title "内存使用详情"

    total=$(free -m | awk '/^Mem:/ {print $2}')
    used=$(free -m | awk '/^Mem:/ {print $3}')
    free_mem=$(free -m | awk '/^Mem:/ {print $4}')
    available=$(free -m | awk '/^Mem:/ {print $7}')
    swap_total=$(free -m | awk '/^Swap:/ {print $2}')
    swap_used=$(free -m | awk '/^Swap:/ {print $3}')

    if [ -z "$total" ] || [ "$total" -eq 0 ]; then
        error "无法获取内存信息"
        return
    fi

    used_percent=$((used * 100 / total))

    if [ -z "$swap_total" ] || [ "$swap_total" -eq 0 ]; then
        swap_percent=0
    else
        swap_percent=$((swap_used * 100 / swap_total))
    fi

    echo "总内存      ：${total} MB"
    echo "已使用      ：${used} MB"
    echo "空闲内存    ：${free_mem} MB"
    echo "可用内存    ：${available} MB"
    echo

    printf "%-14s ：" "内存使用率"
    show_percent_bar "$used_percent"

    printf "%-14s ：" "Swap 使用率"
    show_percent_bar "$swap_percent"

    section_title "free 原始信息"
    free -h

    log "查看内存使用详情"
}

show_process_info() {
    clear
    section_title "进程查看"
    echo "按 CPU 占用率排序，显示前 20 个进程："
    echo
    ps aux --sort=-%cpu | head -n 20
    log "查看进程信息"
}

show_network_info() {
    clear
    section_title "网络信息"

    section_title "IP 地址信息"
    ip addr show 2>/dev/null || ifconfig 2>/dev/null

    section_title "路由信息"
    ip route show 2>/dev/null || route -n 2>/dev/null

    section_title "监听端口"
    ss -tuln 2>/dev/null || netstat -tuln 2>/dev/null

    log "查看网络信息"
}

show_log_output() {
    local source_name="$1"
    local tmp_out
    local ret

    shift
    echo "日志来源：$source_name"
    echo

    tmp_out="$(mktemp)" || {
        run_or_ask_sudo "$@"
        return $?
    }

    run_or_ask_sudo "$@" | tee "$tmp_out"
    ret=${PIPESTATUS[0]}

    if [ "$ret" -eq 0 ] && [ ! -s "$tmp_out" ]; then
        warning "命令执行成功，但当前没有可显示的日志内容。"
    fi

    rm -f "$tmp_out"
    return "$ret"
}

show_system_log() {
    clear
    section_title "系统日志查看"
    echo "说明："
    echo "/var/log/syslog 或 /var/log/messages 是传统系统主要日志文件。"
    echo "如果传统日志不可用，会自动尝试使用 journalctl。"
    echo "下面显示最近 50 行系统日志。"
    echo

    local log_file=""
    local ret=1

    if [ -f /var/log/syslog ]; then
        log_file="/var/log/syslog"
    elif [ -f /var/log/messages ]; then
        log_file="/var/log/messages"
    fi

    if [ -n "$log_file" ]; then
        if [ ! -r "$log_file" ] && [ "$(id -u)" -ne 0 ]; then
            warning "检测到日志文件 $log_file，但当前用户没有读取权限。"
            warning "这通常是权限问题，后续会询问是否使用 sudo 读取。"
            echo
        fi

        show_log_output "$log_file" tail -n 50 "$log_file"
        ret=$?

        if [ "$ret" -ne 0 ] && command_exists journalctl; then
            echo
            warning "文件日志读取失败，尝试使用 journalctl 读取系统日志。"
            echo
            show_log_output "journalctl" journalctl -n 50 --no-pager
            ret=$?
        fi
    elif command_exists journalctl; then
        show_log_output "journalctl" journalctl -n 50 --no-pager
        ret=$?
    fi

    if [ "$ret" -ne 0 ]; then
        warning "未能读取系统日志。请确认系统是否有日志服务，并检查当前用户是否具备日志读取权限。"
    fi

    log "查看系统日志"
}

system_menu_loop() {
    while true
    do
        show_system_menu
        read -p "请输入功能编号: " system_choice

        case "$system_choice" in
            1) show_project_info; pause ;;
            2) show_current_user_info; pause ;;
            3) show_system_basic_info; pause ;;
            4) show_visual_status; pause ;;
            5) show_realtime_status ;;
            6) show_disk_info; pause ;;
            7) show_memory_info; pause ;;
            8) show_process_info; pause ;;
            9) show_network_info; pause ;;
            10) show_system_log; pause ;;
            0) return ;;
            *) error "输入错误，请重新选择！"; pause ;;
        esac
    done
}

run_module() {
    local module="$1"
    local path="$BASE_DIR/modules/$module"

    if [ -f "$path" ]; then
        bash "$path"
    else
        error "模块不存在：$module"
        pause
    fi
}

while true
do
    show_main_menu
    read -p "请输入功能编号: " choice

    case "$choice" in
        1) system_menu_loop ;;
        2) run_module "user_manage.sh" ;;
        3) run_module "file_manage.sh" ;;
        4) run_module "process_manage.sh" ;;
        5) run_module "network_manage.sh" ;;
        6) run_module "software_manage.sh" ;;
        7) run_module "cron_manage.sh" ;;
        8) run_module "security_manage.sh" ;;
        9) run_module "docker_manage.sh" ;;
        10) run_module "git_manage.sh" ;;
        0)
            echo "已退出 Linux 运维管理平台"
            log "退出系统"
            exit 0
            ;;
        *)
            error "输入错误，请重新选择！"
            pause
            ;;
    esac
done
