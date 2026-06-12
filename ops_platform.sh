#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$BASE_DIR/common.sh"

show_main_menu() {
    ui_header "Linux 运维管理平台" "系统巡检、基础运维、服务排查和常用工具"
    ui_menu_item "1" "系统信息与监控" "主机、CPU、内存、磁盘、日志" "$BG_BLUE"
    ui_line
    ui_menu_item "2" "用户管理" "用户、用户组、登录记录" "$BG_CYAN"
    ui_menu_item "3" "文件管理" "文件、目录、权限、磁盘占用" "$BG_GREEN"
    ui_menu_item "4" "进程管理" "排序、查找、终止、可视化面板" "$BG_MAGENTA"
    ui_menu_item "5" "网络管理" "IP、路由、端口、DNS、下载测试" "$BG_BLUE"
    ui_menu_item "6" "软件管理" "软件源、安装、卸载、查询" "$BG_YELLOW"
    ui_menu_item "7" "定时任务管理" "crontab 和系统 cron" "$BG_CYAN"
    ui_menu_item "8" "安全管理" "登录、端口、防火墙、SSH" "$BG_RED"
    ui_menu_item "9" "Docker 管理" "镜像、容器、日志、磁盘占用" "$BG_BLUE"
    ui_menu_item "10" "Git 管理" "状态、提交、分支、远程仓库" "$BG_GREEN"
    ui_menu_item "11" "备份与恢复" "文件目录备份、一键备份、恢复" "$BG_YELLOW"
    ui_menu_item "12" "系统服务管理" "服务启停、状态、开机自启" "$BG_RED"
    ui_menu_item "13" "任务中心" "查看任务进度历史和完成记录" "$BG_MAGENTA"
    ui_line
    ui_menu_item "0" "退出系统" "" "$BG_WHITE"
}

show_task_center() {
    local choice

    while true; do
        ui_header "任务中心" "查看懒人模式、部署、推送等任务的执行记录"
        ui_menu_item "1" "查看最近任务" "显示最近 80 条任务记录" "$BG_BLUE"
        ui_menu_item "2" "清空任务记录" "清理 logs/task.log" "$BG_RED"
        ui_line
        ui_menu_item "0" "返回主菜单" "" "$BG_WHITE"

        read -r -p "请输入功能编号: " choice
        case "$choice" in
            1)
                clear
                section_title "最近任务记录"
                if [ -s "$TASK_LOG_FILE" ]; then
                    tail -n 80 "$TASK_LOG_FILE"
                else
                    warning "当前还没有任务记录。"
                fi
                pause
                ;;
            2)
                clear
                section_title "清空任务记录"
                read -r -p "确认清空 logs/task.log？[y/N]: " confirm
                if _confirm_yes "$confirm"; then
                    : > "$TASK_LOG_FILE"
                    success "任务记录已清空。"
                else
                    warning "已取消清空。"
                fi
                pause
                ;;
            0)
                return
                ;;
            *)
                error "输入错误，请重新选择！"
                pause
                ;;
        esac
    done
}

show_system_menu() {
    ui_header "系统信息与监控" "快速查看服务器关键状态"
    ui_menu_item "1" "项目信息" "名称、类型、日志路径" "$BG_BLUE"
    ui_menu_item "2" "当前用户信息" "UID、GID、用户组、终端" "$BG_CYAN"
    ui_menu_item "3" "系统基础信息" "主机、内核、架构、发行版" "$BG_GREEN"
    ui_menu_item "4" "实时系统状态" "CPU、内存、磁盘、负载" "$BG_MAGENTA"
    ui_menu_item "5" "磁盘使用详情" "分区、挂载点、占用率" "$BG_YELLOW"
    ui_menu_item "6" "内存使用详情" "总量、已用、可用、状态" "$BG_CYAN"
    ui_menu_item "7" "进程查看" "CPU 排序进程列表" "$BG_BLUE"
    ui_menu_item "8" "网络信息" "地址、路由、监听端口" "$BG_GREEN"
    ui_menu_item "9" "系统日志查看" "syslog/messages/journalctl" "$BG_RED"
    ui_line
    ui_menu_item "0" "返回主菜单" "" "$BG_WHITE"
}

show_project_info() {
    clear
    section_title "项目信息"
    echo "项目名称      ：Linux 运维管理平台"
    echo "项目类型      ：Shell 脚本运维工具"
    echo "主要功能      ：系统监控、用户管理、文件管理、进程管理、网络管理等"
    echo "运行方式      ：bash ops_platform.sh"
    echo "日志文件      ：$LOG_FILE"
    echo
    echo "说明："
    echo "本平台用于 Linux 基础运维操作，所有重要操作都会写入日志。"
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
    echo
    echo "说明："
    echo "UID 为 0 表示 root 超级管理员。"
    echo "如果用户属于 sudo 组，通常表示具备管理员提权能力。"
    log "查看当前用户信息"
}

show_system_basic_info() {
    clear
    section_title "系统基础信息"
    echo "主机名        ：$(hostname)"
    echo "系统内核      ：$(uname -r)"
    echo "系统架构      ：$(uname -m)"
    echo "操作系统      ：$(grep PRETTY_NAME /etc/os-release 2>/dev/null | cut -d= -f2 | tr -d '"' || uname -o)"
    echo "运行时间      ：$(uptime -p 2>/dev/null)"
    echo "当前时间      ：$(date '+%F %T')"
    echo
    echo "说明："
    echo "系统基础信息用于快速判断服务器环境、内核版本和运行时长。"
    log "查看系统基础信息"
}

get_cpu_usage() {
    local cpu user nice system idle iowait irq softirq steal guest guest_nice
    local idle1 total1 idle2 total2 idle_delta total_delta

    if [ ! -r /proc/stat ]; then
        echo 0
        return
    fi

    read -r cpu user nice system idle iowait irq softirq steal guest guest_nice < /proc/stat
    idle1=$((idle + iowait))
    total1=$((user + nice + system + idle + iowait + irq + softirq + steal))

    sleep 1

    read -r cpu user nice system idle iowait irq softirq steal guest guest_nice < /proc/stat
    idle2=$((idle + iowait))
    total2=$((user + nice + system + idle + iowait + irq + softirq + steal))

    idle_delta=$((idle2 - idle1))
    total_delta=$((total2 - total1))

    if [ "$total_delta" -le 0 ]; then
        echo 0
    else
        echo $(((100 * (total_delta - idle_delta)) / total_delta))
    fi
}

show_realtime_status() {
    local cpu_usage
    local mem_total
    local mem_used
    local mem_percent
    local disk_percent

    clear
    section_title "实时系统状态"
    echo "说明："
    echo "下面显示一次性系统状态快照。"
    echo

    cpu_usage=$(get_cpu_usage)
    mem_total=$(free -m | awk '/^Mem:/ {print $2}')
    mem_used=$(free -m | awk '/^Mem:/ {print $3}')
    if [ -n "$mem_total" ] && [ "$mem_total" -gt 0 ]; then
        mem_percent=$((mem_used * 100 / mem_total))
    else
        mem_percent=0
    fi
    disk_percent=$(df -P / 2>/dev/null | awk 'NR==2 {gsub("%", "", $5); print $5}')
    [ -z "$disk_percent" ] && disk_percent=0

    printf "%-14s ：" "CPU 使用率"
    show_percent_bar "$cpu_usage"
    printf "%-14s ：" "内存使用率"
    show_percent_bar "$mem_percent"
    printf "%-14s ：" "根分区使用率"
    show_percent_bar "$disk_percent"
    echo "系统负载      ：$(uptime 2>/dev/null | awk -F'load average:' '{print $2}' | sed 's/^ *//')"
    echo "运行时间      ：$(uptime -p 2>/dev/null || uptime)"
    echo
    section_title "进程快照"
    log "查看实时系统状态"
    top -bn1 | head -n 20
}

show_disk_info() {
    clear
    section_title "磁盘使用详情"
    echo "说明："
    echo "文件系统    ：磁盘分区或挂载设备"
    echo "总大小      ：该分区总容量"
    echo "已用        ：已经使用的空间"
    echo "可用        ：剩余可用空间"
    echo "使用率      ：磁盘空间使用百分比"
    echo "挂载点      ：该分区挂载到系统中的位置"
    echo
    printf "%-25s %-10s %-10s %-10s %-10s %-20s\n" "文件系统" "总大小" "已用" "可用" "使用率" "挂载点"
    echo "--------------------------------------------------------------------------------"

    df -h | awk 'NR>1 {
        printf "%-25s %-10s %-10s %-10s %-10s %-20s\n", $1, $2, $3, $4, $5, $6
    }'

    section_title "磁盘使用率彩色百分比条"
    df -h | awk 'NR>1 {print $1, $5, $6}' | while read fs use mount; do
        percent=${use%\%}
        printf "%-25s %-20s " "$fs" "$mount"
        show_percent_bar "$percent"
    done

    section_title "磁盘分区信息"
    echo "说明：显示块设备、分区、挂载点等信息。"
    echo
    lsblk
    log "查看磁盘使用详情"
}

show_memory_info() {
    clear
    section_title "内存使用详情"

    total=$(free -m | awk '/^Mem:/ {print $2}')
    used=$(free -m | awk '/^Mem:/ {print $3}')
    free_mem=$(free -m | awk '/^Mem:/ {print $4}')
    available=$(free -m | awk '/^Mem:/ {print $7}')

    if [ -z "$total" ] || [ "$total" -eq 0 ]; then
        error "无法获取内存信息"
        return
    fi

    used_percent=$((used * 100 / total))

    echo "说明："
    echo "总内存      ：系统物理内存总量"
    echo "已使用      ：当前已经使用的内存"
    echo "空闲内存    ：完全未使用的内存"
    echo "可用内存    ：系统可立即分配给程序使用的内存"
    echo "使用率      ：已使用内存占总内存的比例"
    echo
    echo "总内存      ：${total} MB"
    echo "已使用      ：${used} MB"
    echo "空闲内存    ：${free_mem} MB"
    echo "可用内存    ：${available} MB"
    echo -n "使用率      ："
    show_percent_bar "$used_percent"
    echo -n "状态        ："
    show_percent_status "$used_percent"

    section_title "free 原始信息"
    free -h
    log "查看内存使用详情"
}

show_process_info() {
    clear
    section_title "进程查看"
    echo "说明："
    echo "USER     ：进程所属用户"
    echo "PID      ：进程编号"
    echo "%CPU     ：CPU 占用率"
    echo "%MEM     ：内存占用率"
    echo "VSZ      ：虚拟内存大小"
    echo "RSS      ：实际占用物理内存"
    echo "STAT     ：进程状态"
    echo "COMMAND  ：启动进程的命令"
    echo
    echo "按 CPU 占用率排序，显示前 20 个进程："
    echo
    ps aux --sort=-%cpu | head -n 20
    log "查看进程信息"
}

show_network_info() {
    clear
    section_title "网络信息"
    echo "说明："
    echo "inet        ：IPv4 地址"
    echo "inet6       ：IPv6 地址"
    echo "state UP    ：网卡已启用"
    echo "LISTEN      ：服务正在监听端口"
    echo "0.0.0.0     ：监听所有网卡"
    echo "127.0.0.1   ：只允许本机访问"
    echo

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
            4) show_realtime_status; pause ;;
            5) show_disk_info; pause ;;
            6) show_memory_info; pause ;;
            7) show_process_info; pause ;;
            8) show_network_info; pause ;;
            9) show_system_log; pause ;;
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
        11) run_module "backup_manage.sh" ;;
        12) run_module "service_manage.sh" ;;
        13) show_task_center ;;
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
