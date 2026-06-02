#!/bin/bash

PROJECT_DIR="linux-ops-platform"

echo "正在部署 Linux 运维管理平台..."

mkdir -p "$PROJECT_DIR/modules"
mkdir -p "$PROJECT_DIR/logs"

cat > "$PROJECT_DIR/common.sh" <<'COMMON'
#!/bin/bash

BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE="$BASE_DIR/logs/ops.log"

RED="\033[31m"
GREEN="\033[32m"
YELLOW="\033[33m"
BLUE="\033[34m"
CYAN="\033[36m"
RESET="\033[0m"

log() {
    mkdir -p "$(dirname "$LOG_FILE")"
    echo "[$(date '+%F %T')] $1" >> "$LOG_FILE"
}

pause() {
    echo
    read -p "按回车键继续..."
}

section_title() {
    echo
    echo "=========================================="
    echo " $1"
    echo "=========================================="
}

success() {
    echo -e "${GREEN}$1${RESET}"
}

warning() {
    echo -e "${YELLOW}$1${RESET}"
}

error() {
    echo -e "${RED}$1${RESET}"
}

info() {
    echo -e "${BLUE}$1${RESET}"
}

input_not_empty() {
    if [ -z "$1" ]; then
        error "输入不能为空！"
        return 1
    fi
    return 0
}

require_root() {
    if [ "$(id -u)" -ne 0 ]; then
        error "该操作需要 root 权限，请使用 sudo 或 root 用户执行。"
        return 1
    fi
    return 0
}

command_exists() {
    command -v "$1" >/dev/null 2>&1
}

show_percent_bar() {
    local percent="$1"
    local width=40
    local filled
    local empty
    local color
    local status

    percent=${percent%.*}

    if ! [[ "$percent" =~ ^[0-9]+$ ]]; then
        percent=0
    fi

    if [ "$percent" -lt 0 ]; then
        percent=0
    fi

    if [ "$percent" -gt 100 ]; then
        percent=100
    fi

    filled=$((percent * width / 100))
    empty=$((width - filled))

    if [ "$percent" -lt 60 ]; then
        color="$GREEN"
        status="正常"
    elif [ "$percent" -lt 80 ]; then
        color="$YELLOW"
        status="警告"
    else
        color="$RED"
        status="危险"
    fi

    printf "["
    printf "${color}"
    for ((i=0; i<filled; i++)); do
        printf "█"
    done
    printf "${RESET}"

    for ((i=0; i<empty; i++)); do
        printf "░"
    done

    printf "] ${color}%3s%% %-4s${RESET}\n" "$percent" "$status"
}

_confirm_yes() {
    case "$1" in
        y|Y|yes|YES|Yes) return 0 ;;
        *) return 1 ;;
    esac
}

_is_permission_error() {
    local err_file="$1"

    [ -f "$err_file" ] || return 1

    grep -Eqi \
        "permission denied|operation not permitted|access denied|must be root|requires root|need root|you need to be root|are you root|you must be root|superuser privileges|administrator privileges|interactive authentication required|authentication is required|polkit|not authorized|not privileged|requires superuser|Operation requires root|Got permission denied while trying to connect to the Docker daemon socket|dial unix /var/run/docker.sock: connect: permission denied|Could not open lock file .*Permission denied|Unable to acquire the dpkg frontend lock|You may not view or modify password information|Authentication token manipulation error|passwd:.*permission|无法获得锁|权限不够|权限不足|拒绝访问|不允许的操作|需要 root|需要超级用户" \
        "$err_file"
}

run_or_ask_sudo() {
    local tmp_err
    local tmp_out
    tmp_err="$(mktemp)" || {
        "$@"
        return $?
    }
    tmp_out="$(mktemp)" || {
        rm -f "$tmp_err"
        "$@"
        return $?
    }

    "$@" > >(tee "$tmp_out") 2> >(tee "$tmp_err" >&2)
    local ret=$?

    if [ $ret -eq 0 ]; then
        rm -f "$tmp_err" "$tmp_out"
        return 0
    fi

    if ! _is_permission_error "$tmp_err" && ! _is_permission_error "$tmp_out"; then
        rm -f "$tmp_err" "$tmp_out"
        return $ret
    fi

    echo
    warning "检测到命令可能因权限不足执行失败：$*"

    if [ "$(id -u)" -eq 0 ]; then
        error "当前已经是 root 用户，但命令仍然执行失败。"
        rm -f "$tmp_err" "$tmp_out"
        return $ret
    fi

    if ! command_exists sudo; then
        error "当前用户权限不足，并且系统未安装 sudo。"
        rm -f "$tmp_err" "$tmp_out"
        return $ret
    fi

    read -r -p "是否使用 sudo 重新执行该命令？[y/N]: " confirm

    if _confirm_yes "$confirm"; then
        sudo -k
        sudo "$@"
        local sudo_ret=$?
        sudo -k
        rm -f "$tmp_err" "$tmp_out"
        return $sudo_ret
    fi

    warning "已取消使用 sudo 执行。"
    rm -f "$tmp_err" "$tmp_out"
    return $ret
}

run_high_risk() {
    warning "即将执行高风险命令：$*"
    read -r -p "确认继续执行？[y/N]: " confirm

    if _confirm_yes "$confirm"; then
        run_or_ask_sudo "$@"
        return $?
    fi

    warning "已取消操作。"
    return 1
}

run_root_high_risk() {
    warning "即将执行需要 root 权限的高风险命令：$*"
    read -r -p "确认继续执行？[y/N]: " confirm

    if ! _confirm_yes "$confirm"; then
        warning "已取消操作。"
        return 1
    fi

    if [ "$(id -u)" -eq 0 ]; then
        "$@"
        return $?
    fi

    if ! command_exists sudo; then
        error "当前用户权限不足，并且系统未安装 sudo。"
        return 1
    fi

    sudo -k
    sudo "$@"
    local sudo_ret=$?
    sudo -k
    return $sudo_ret
}
COMMON

cat > "$PROJECT_DIR/ops_platform.sh" <<'MAIN'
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
    sleep 1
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
MAIN
cat >> deploy_linux_ops_platform.sh <<'EOF'

cat > "$PROJECT_DIR/modules/user_manage.sh" <<'USER'
#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

show_menu() {
    clear
    echo "========== 用户管理模块 =========="
    echo "1. 查看系统用户"
    echo "2. 添加用户"
    echo "3. 删除用户"
    echo "4. 修改用户密码"
    echo "5. 创建用户组"
    echo "6. 将用户加入用户组"
    echo "7. 查看用户信息"
    echo "8. 查看当前登录用户"
    echo "9. 查看最近登录记录"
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
            section_title "系统用户列表"
            printf "%-20s %-10s %-30s %-25s %-12s\n" "用户名" "UID" "家目录" "登录Shell" "用户类型"
            echo "--------------------------------------------------------------------------------"
            awk -F: '{
                if ($3 == 0) type="root";
                else if ($3 >= 1000 && $3 < 65534) type="普通用户";
                else type="系统用户";
                printf "%-20s %-10s %-30s %-25s %-12s\n", $1, $3, $6, $7, type
            }' /etc/passwd
            log "查看系统用户"
            pause
            ;;
        2)
            # 已禁用 root 强制拦截，改为执行时询问 sudo。
            read -p "请输入新用户名: " username
            input_not_empty "$username" || { pause; continue; }
            if id "$username" >/dev/null 2>&1; then
                warning "用户已存在：$username"
            else
                run_root_high_risk useradd -m "$username" && success "用户创建成功：$username"
            fi
            log "添加用户: $username"
            pause
            ;;
        3)
            # 已禁用 root 强制拦截，改为执行时询问 sudo。
            read -p "请输入要删除的用户名: " username
            input_not_empty "$username" || { pause; continue; }
            read -p "是否同时删除家目录？[y/N]: " yn
            if [[ "$yn" == "y" || "$yn" == "Y" ]]; then
                run_root_high_risk userdel -r "$username" && success "用户已删除：$username"
            else
                run_root_high_risk userdel "$username" && success "用户已删除：$username"
            fi
            log "删除用户: $username"
            pause
            ;;
        4)
            # 已禁用 root 强制拦截，改为执行时询问 sudo。
            read -p "请输入用户名: " username
            run_root_high_risk passwd "$username"
            log "修改用户密码: $username"
            pause
            ;;
        5)
            # 已禁用 root 强制拦截，改为执行时询问 sudo。
            read -p "请输入用户组名: " groupname
            input_not_empty "$groupname" || { pause; continue; }
            run_root_high_risk groupadd "$groupname" && success "用户组创建成功：$groupname"
            log "创建用户组: $groupname"
            pause
            ;;
        6)
            # 已禁用 root 强制拦截，改为执行时询问 sudo。
            read -p "请输入用户名: " username
            read -p "请输入用户组名: " groupname
            if run_root_high_risk usermod -aG "$groupname" "$username"; then
                success "已将 $username 加入 $groupname"
                log "用户加入用户组: $username -> $groupname"
            fi
            pause
            ;;
        7)
            clear
            read -p "请输入用户名: " username
            if id "$username" >/dev/null 2>&1; then
                section_title "用户详细信息"
                echo "用户名    ：$username"
                echo "UID       ：$(id -u "$username")"
                echo "GID       ：$(id -g "$username")"
                echo "用户组    ：$(id -nG "$username")"
                echo "家目录    ：$(getent passwd "$username" | cut -d: -f6)"
                echo "Shell     ：$(getent passwd "$username" | cut -d: -f7)"
            else
                error "用户不存在：$username"
            fi
            log "查看用户信息: $username"
            pause
            ;;
        8)
            clear
            section_title "当前登录用户"
            who
            log "查看当前登录用户"
            pause
            ;;
        9)
            clear
            section_title "最近登录记录"
            last | head -n 30
            log "查看最近登录记录"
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
USER

cat > "$PROJECT_DIR/modules/file_manage.sh" <<'FILE'
#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

show_menu() {
    clear
    echo "========== 文件管理模块 =========="
    echo "1. 查看当前目录"
    echo "2. 列出目录文件"
    echo "3. 创建目录"
    echo "4. 创建文件"
    echo "5. 删除文件或目录"
    echo "6. 复制文件或目录"
    echo "7. 移动或重命名"
    echo "8. 查看文件内容"
    echo "9. 搜索文件"
    echo "10. 查看磁盘占用"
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
            pwd
            log "查看当前目录"
            pause
            ;;
        2)
            read -p "请输入目录路径，默认当前目录: " dir
            dir=${dir:-.}
            clear
            section_title "目录文件列表：$dir"
            ls -lah "$dir"
            log "列出目录: $dir"
            pause
            ;;
        3)
            read -p "请输入目录路径: " dir
            input_not_empty "$dir" || { pause; continue; }
            mkdir -p "$dir" && success "目录创建成功：$dir"
            log "创建目录: $dir"
            pause
            ;;
        4)
            read -p "请输入文件路径: " file
            input_not_empty "$file" || { pause; continue; }
            touch "$file" && success "文件创建成功：$file"
            log "创建文件: $file"
            pause
            ;;
        5)
            read -p "请输入要删除的路径: " path
            input_not_empty "$path" || { pause; continue; }
            read -p "确认删除 $path ? [y/N]: " yn
            if [[ "$yn" == "y" || "$yn" == "Y" ]]; then
                rm -rf "$path" && success "删除成功：$path"
                log "删除路径: $path"
            else
                warning "已取消"
            fi
            pause
            ;;
        6)
            read -p "源路径: " src
            read -p "目标路径: " dst
            cp -a "$src" "$dst" && success "复制成功"
            log "复制: $src -> $dst"
            pause
            ;;
        7)
            read -p "源路径: " src
            read -p "目标路径: " dst
            mv "$src" "$dst" && success "移动/重命名成功"
            log "移动: $src -> $dst"
            pause
            ;;
        8)
            read -p "请输入文件路径: " file
            clear
            section_title "文件内容：$file"
            if [ -f "$file" ]; then
                echo "下面显示文件前 100 行。"
            else
                error "文件不存在：$file"
                pause
            fi
            log "查看文件: $file"
            ;;
        9)
            read -p "搜索目录，默认当前目录: " dir
            read -p "文件名关键字: " keyword
            dir=${dir:-.}
            clear
            find "$dir" -name "*$keyword*" 2>/dev/null
            log "搜索文件: $dir $keyword"
            pause
            ;;
        10)
            read -p "请输入路径，默认当前目录: " path
            path=${path:-.}
            clear
            section_title "磁盘占用：$path"
            du -sh "$path" 2>/dev/null
            echo
            du -h --max-depth=1 "$path" 2>/dev/null | sort -hr | head -n 20
            log "查看磁盘占用: $path"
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
FILE

cat > "$PROJECT_DIR/modules/process_manage.sh" <<'PROCESS'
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
            # 已禁用 root 强制拦截，改为执行时询问 sudo。
            read -p "请输入 PID: " pid
            run_high_risk kill "$pid" && success "已结束进程：$pid"
            log "结束进程: $pid"
            pause
            ;;
        6)
            clear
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
PROCESS

cat > "$PROJECT_DIR/modules/network_manage.sh" <<'NETWORK'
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
NETWORK
cat >> deploy_linux_ops_platform.sh <<'EOF'

cat > "$PROJECT_DIR/modules/software_manage.sh" <<'SOFTWARE'
#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

detect_pkg() {
    if command_exists apt; then
        echo "apt"
    elif command_exists yum; then
        echo "yum"
    elif command_exists dnf; then
        echo "dnf"
    else
        echo "unknown"
    fi
}

show_menu() {
    clear
    echo "========== 软件管理模块 =========="
    echo "1. 检测包管理器"
    echo "2. 更新软件源"
    echo "3. 安装软件"
    echo "4. 卸载软件"
    echo "5. 查询软件"
    echo "6. 查看已安装软件"
    echo "0. 返回主菜单"
    echo "================================="
}

while true
do
    show_menu
    read -p "请输入功能编号: " choice
    pkg=$(detect_pkg)

    case "$choice" in
        1)
            clear
            echo "当前包管理器：$pkg"
            log "检测包管理器: $pkg"
            pause
            ;;
        2)
            # 已禁用 root 强制拦截，改为执行时询问 sudo。
            case "$pkg" in
                apt) run_or_ask_sudo apt update ;;
                yum) run_or_ask_sudo yum makecache ;;
                dnf) run_or_ask_sudo dnf makecache ;;
                *) error "未知包管理器" ;;
            esac
            log "更新软件源"
            pause
            ;;
        3)
            # 已禁用 root 强制拦截，改为执行时询问 sudo。
            read -p "请输入软件包名: " name
            input_not_empty "$name" || { pause; continue; }
            case "$pkg" in
                apt) run_or_ask_sudo apt install -y "$name" ;;
                yum) run_or_ask_sudo yum install -y "$name" ;;
                dnf) run_or_ask_sudo dnf install -y "$name" ;;
                *) error "未知包管理器" ;;
            esac
            log "安装软件: $name"
            pause
            ;;
        4)
            # 已禁用 root 强制拦截，改为执行时询问 sudo。
            read -p "请输入软件包名: " name
            input_not_empty "$name" || { pause; continue; }
            case "$pkg" in
                apt) run_high_risk apt remove -y "$name" ;;
                yum) run_high_risk yum remove -y "$name" ;;
                dnf) run_high_risk dnf remove -y "$name" ;;
                *) error "未知包管理器" ;;
            esac
            log "卸载软件: $name"
            pause
            ;;
        5)
            read -p "请输入软件包名: " name
            input_not_empty "$name" || { pause; continue; }
            case "$pkg" in
                apt) apt-cache policy "$name" ;;
                yum) yum info "$name" ;;
                dnf) dnf info "$name" ;;
                *) error "未知包管理器" ;;
            esac
            log "查询软件: $name"
            pause
            ;;
        6)
            clear
            case "$pkg" in
                apt) dpkg -l | head -n 100 ;;
                yum|dnf) rpm -qa | head -n 100 ;;
                *) error "未知包管理器"; pause ;;
            esac
            log "查看已安装软件"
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
SOFTWARE

cat > "$PROJECT_DIR/modules/cron_manage.sh" <<'CRON'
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
            clear
            section_title "/etc/crontab"
            run_or_ask_sudo cat /etc/crontab
            section_title "/etc/cron.d"
            ls -lah /etc/cron.d 2>/dev/null
            section_title "/etc/cron.daily"
            ls -lah /etc/cron.daily 2>/dev/null
            log "查看系统定时任务目录"
            pause
            ;;
        4)
            clear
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
CRON

cat > "$PROJECT_DIR/modules/security_manage.sh" <<'SECURITY'
#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

show_menu() {
    clear
    echo "========== 安全管理模块 =========="
    echo "1. 查看登录用户"
    echo "2. 查看最近登录记录"
    echo "3. 查看失败登录记录"
    echo "4. 查看开放端口"
    echo "5. 查看防火墙状态"
    echo "6. 查看 SSH 配置"
    echo "7. 查看 sudo 权限"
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
            who
            log "安全模块查看登录用户"
            pause
            ;;
        2)
            clear
            last | head -n 30
            log "安全模块查看最近登录"
            pause
            ;;
        3)
            clear
            run_or_ask_sudo lastb | head -n 30 || warning "无法读取失败登录记录，可能需要 root 权限"
            log "安全模块查看失败登录"
            pause
            ;;
        4)
            clear
            ss -tulnp 2>/dev/null || netstat -tulnp 2>/dev/null
            log "安全模块查看开放端口"
            pause
            ;;
        5)
            clear
            run_or_ask_sudo systemctl status firewalld || run_or_ask_sudo ufw status || run_or_ask_sudo iptables -L -n
            log "安全模块查看防火墙"
            pause
            ;;
        6)
            clear
            run_or_ask_sudo grep -Ev '^\s*#|^\s*$' /etc/ssh/sshd_config || warning "无法读取 SSH 配置"
            log "安全模块查看 SSH 配置"
            pause
            ;;
        7)
            clear
            section_title "/etc/sudoers"
            run_or_ask_sudo grep -Ev '^\s*#|^\s*$' /etc/sudoers
            section_title "/etc/sudoers.d"
            run_or_ask_sudo ls -lah /etc/sudoers.d
            log "安全模块查看 sudo 权限"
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
SECURITY

cat > "$PROJECT_DIR/modules/docker_manage.sh" <<'DOCKER'
#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

detect_pkg_manager() {
    if command_exists apt; then
        echo "apt"
    elif command_exists yum; then
        echo "yum"
    elif command_exists dnf; then
        echo "dnf"
    else
        echo "unknown"
    fi
}

install_docker_if_needed() {
    local pm

    if command_exists docker; then
        return 0
    fi

    warning "未检测到 Docker。"
    read -r -p "是否现在尝试自动安装 Docker？[y/N]: " confirm
    if ! _confirm_yes "$confirm"; then
        warning "已取消安装 Docker。"
        return 1
    fi

    pm=$(detect_pkg_manager)
    case "$pm" in
        apt) run_or_ask_sudo apt install -y docker.io ;;
        yum) run_or_ask_sudo yum install -y docker ;;
        dnf) run_or_ask_sudo dnf install -y docker ;;
        *) error "未检测到支持的包管理器，无法自动安装 Docker。"; return 1 ;;
    esac

    if command_exists docker; then
        success "Docker 安装完成。"
        if command_exists systemctl; then
            run_or_ask_sudo systemctl enable --now docker
        fi
        return 0
    fi

    error "Docker 安装后仍不可用，请检查软件源或手动安装。"
    return 1
}

check_docker() {
    install_docker_if_needed
}

configure_docker_registry() {
    local mirror
    local tmp_file

    read -r -p "请输入镜像源地址，例如 https://docker.1ms.run: " mirror
    input_not_empty "$mirror" || return 1

    tmp_file="$(mktemp)" || return 1
    cat > "$tmp_file" <<EOF
{
  "registry-mirrors": ["$mirror"]
}
EOF

    run_or_ask_sudo mkdir -p /etc/docker &&
    run_or_ask_sudo cp "$tmp_file" /etc/docker/daemon.json &&
    rm -f "$tmp_file" &&
    success "Docker 镜像源已写入 /etc/docker/daemon.json"

    if command_exists systemctl; then
        run_or_ask_sudo systemctl restart docker
    else
        run_or_ask_sudo service docker restart
    fi
}

show_menu() {
    clear
    echo "========== Docker 管理模块 =========="
    echo "1. 查看 Docker 版本"
    echo "2. 查看容器列表"
    echo "3. 查看镜像列表"
    echo "4. 拉取镜像"
    echo "5. 创建并运行容器"
    echo "6. 启动容器"
    echo "7. 停止容器"
    echo "8. 重启容器"
    echo "9. 查看容器日志"
    echo "10. 删除容器"
    echo "11. 删除镜像"
    echo "12. 配置 Docker 镜像源"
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
            check_docker && run_or_ask_sudo docker version
            log "查看 Docker 版本"
            pause
            ;;
        2)
            clear
            check_docker && run_or_ask_sudo docker ps -a
            log "查看 Docker 容器"
            pause
            ;;
        3)
            clear
            check_docker && run_or_ask_sudo docker images
            log "查看 Docker 镜像"
            pause
            ;;
        4)
            check_docker || { pause; continue; }
            read -r -p "请输入镜像名，例如 nginx:latest: " image
            input_not_empty "$image" || { pause; continue; }
            run_or_ask_sudo docker pull "$image"
            log "拉取 Docker 镜像: $image"
            pause
            ;;
        5)
            check_docker || { pause; continue; }
            read -r -p "请输入镜像名，例如 nginx:latest: " image
            input_not_empty "$image" || { pause; continue; }
            read -r -p "请输入容器名称: " name
            input_not_empty "$name" || { pause; continue; }
            read -r -p "请输入端口映射，留空则不映射，例如 8080:80: " ports
            read -r -p "请输入启动命令，留空使用镜像默认命令: " cmd
            if [ -n "$ports" ] && [ -n "$cmd" ]; then
                run_or_ask_sudo docker run -d --name "$name" -p "$ports" "$image" $cmd
            elif [ -n "$ports" ]; then
                run_or_ask_sudo docker run -d --name "$name" -p "$ports" "$image"
            elif [ -n "$cmd" ]; then
                run_or_ask_sudo docker run -d --name "$name" "$image" $cmd
            else
                run_or_ask_sudo docker run -d --name "$name" "$image"
            fi
            log "创建并运行 Docker 容器: $name ($image)"
            pause
            ;;
        6)
            check_docker || { pause; continue; }
            read -p "请输入容器名或 ID: " name
            run_or_ask_sudo docker start "$name"
            log "启动容器: $name"
            pause
            ;;
        7)
            check_docker || { pause; continue; }
            read -p "请输入容器名或 ID: " name
            run_or_ask_sudo docker stop "$name"
            log "停止容器: $name"
            pause
            ;;
        8)
            check_docker || { pause; continue; }
            read -p "请输入容器名或 ID: " name
            run_or_ask_sudo docker restart "$name"
            log "重启容器: $name"
            pause
            ;;
        9)
            check_docker || { pause; continue; }
            read -p "请输入容器名或 ID: " name
            run_or_ask_sudo docker logs --tail=100 "$name"
            log "查看容器日志: $name"
            pause
            ;;
        10)
            check_docker || { pause; continue; }
            read -p "请输入容器名或 ID: " name
            run_high_risk docker rm "$name"
            log "删除容器: $name"
            pause
            ;;
        11)
            check_docker || { pause; continue; }
            read -p "请输入镜像名或 ID: " name
            run_high_risk docker rmi "$name"
            log "删除镜像: $name"
            pause
            ;;
        12)
            clear
            section_title "配置 Docker 镜像源"
            check_docker || { pause; continue; }
            configure_docker_registry
            log "配置 Docker 镜像源"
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

DOCKER

cat > "$PROJECT_DIR/modules/git_manage.sh" <<'GIT'
#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

detect_pkg_manager() {
    if command_exists apt; then
        echo "apt"
    elif command_exists yum; then
        echo "yum"
    elif command_exists dnf; then
        echo "dnf"
    else
        echo "unknown"
    fi
}

install_git_if_needed() {
    local pm

    if command_exists git; then
        return 0
    fi

    warning "未检测到 Git。"
    read -r -p "是否现在尝试自动安装 Git？[y/N]: " confirm
    if ! _confirm_yes "$confirm"; then
        warning "已取消安装 Git。"
        return 1
    fi

    pm=$(detect_pkg_manager)
    case "$pm" in
        apt) run_or_ask_sudo apt install -y git ;;
        yum) run_or_ask_sudo yum install -y git ;;
        dnf) run_or_ask_sudo dnf install -y git ;;
        *) error "未检测到支持的包管理器，无法自动安装 Git。"; return 1 ;;
    esac

    if command_exists git; then
        success "Git 安装完成。"
        return 0
    fi

    error "Git 安装后仍不可用，请检查软件源或手动安装。"
    return 1
}

check_git() {
    install_git_if_needed
}

is_git_repo() {
    git rev-parse --is-inside-work-tree >/dev/null 2>&1
}

ensure_git_repo() {
    check_git || return 1

    if is_git_repo; then
        return 0
    fi

    warning "当前目录不是 Git 仓库。"
    read -r -p "是否在当前目录初始化 Git 仓库？[y/N]: " confirm
    if _confirm_yes "$confirm"; then
        git init && success "Git 仓库初始化完成。"
        return $?
    fi

    warning "请先初始化仓库，或进入已有 Git 仓库目录。"
    return 1
}

add_or_update_remote() {
    local remote
    local url
    local confirm

    ensure_git_repo || return 1
    read -r -p "请输入远程名，默认 origin: " remote
    remote=${remote:-origin}
    read -r -p "请输入远程仓库地址: " url
    input_not_empty "$url" || return 1
    if git remote get-url "$remote" >/dev/null 2>&1; then
        warning "远程仓库 $remote 已存在。"
        read -r -p "是否覆盖该远程地址？[y/N]: " confirm
        if _confirm_yes "$confirm"; then
            git remote set-url "$remote" "$url" && success "远程仓库已更新：$remote -> $url"
        else
            warning "已取消添加远程仓库。"
            return 1
        fi
    else
        git remote add "$remote" "$url" && success "远程仓库已添加：$remote -> $url"
    fi
    log "添加/更新 Git 远程仓库: $remote -> $url"
}

handle_push_failure() {
    local err_file="$1"
    local remote="$2"
    local confirm

    if grep -Eqi "does not appear to be a git repository|No such remote|Repository not found" "$err_file"; then
        warning "推送失败：远程仓库未配置、地址错误或仓库不存在。"
        read -r -p "是否现在进入添加/更新远程仓库？[y/N]: " confirm
        if _confirm_yes "$confirm"; then
            add_or_update_remote
        fi
    elif grep -Eqi "Authentication failed|Invalid username or token|Password authentication is not supported|403|Permission to .* denied" "$err_file"; then
        warning "推送失败：GitHub 认证或权限不足。"
        echo "HTTPS 推送需要使用 Personal Access Token，不能使用 GitHub 登录密码。"
        echo "也可以把远程地址改为 SSH，例如 git@github.com:用户名/仓库名.git。"
        read -r -p "是否现在更新远程仓库 $remote 的地址？[y/N]: " confirm
        if _confirm_yes "$confirm"; then
            add_or_update_remote
        fi
    else
        warning "推送失败，请根据上方 Git 输出检查原因。"
    fi
}

push_with_guidance() {
    local remote
    local branch
    local current_branch
    local tmp_err
    local ret

    ensure_git_repo || return 1
    read -r -p "请输入远程名，默认 origin: " remote
    remote=${remote:-origin}
    current_branch=$(git branch --show-current 2>/dev/null)
    read -r -p "请输入分支名，默认当前分支 ${current_branch:-master}: " branch
    branch=${branch:-${current_branch:-master}}

    tmp_err="$(mktemp)" || {
        git push -u "$remote" "$branch"
        return $?
    }

    git push -u "$remote" "$branch" 2> >(tee "$tmp_err" >&2)
    ret=$?
    if [ "$ret" -ne 0 ]; then
        handle_push_failure "$tmp_err" "$remote"
    fi
    rm -f "$tmp_err"
    log "Git push: $remote $branch"
    return "$ret"
}

commit_with_auto_add() {
    local msg
    local confirm

    ensure_git_repo || return 1
    read -p "请输入提交说明: " msg
    input_not_empty "$msg" || return 1

    if ! git diff --quiet || [ -n "$(git ls-files --others --exclude-standard)" ]; then
        warning "检测到有未暂存的修改或未跟踪文件。"
        read -r -p "是否先自动执行 git add .？[Y/n]: " confirm
        if [ -z "$confirm" ] || _confirm_yes "$confirm"; then
            git add . || return 1
            success "已执行 git add ."
        else
            warning "已跳过 git add .，将只提交已暂存内容。"
        fi
    fi

    if git diff --cached --quiet; then
        warning "没有可提交的暂存内容。"
        return 1
    fi

    git commit -m "$msg"
    log "Git commit: $msg"
}

show_menu() {
    clear
    echo "========== Git 管理模块 =========="
    echo "1. 查看 Git 版本"
    echo "2. 查看当前仓库状态"
    echo "3. 拉取代码"
    echo "4. 查看提交日志"
    echo "5. 添加全部文件"
    echo "6. 提交代码"
    echo "7. 推送代码"
    echo "8. 查看远程仓库"
    echo "9. 添加远程仓库"
    echo "10. 删除远程仓库"
    echo "11. 初始化 Git 仓库"
    echo "12. 克隆仓库"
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
            check_git && git --version
            log "查看 Git 版本"
            pause
            ;;
        2)
            clear
            ensure_git_repo && git status
            log "查看 Git 状态"
            pause
            ;;
        3)
            ensure_git_repo || { pause; continue; }
            git pull
            log "Git pull"
            pause
            ;;
        4)
            clear
            section_title "提交记录"
            ensure_git_repo && git --no-pager log --oneline --graph --decorate -n 30
            log "查看 Git 日志"
            pause
            ;;
        5)
            ensure_git_repo && git add . && success "已执行 git add ."
            log "Git add"
            pause
            ;;
        6)
            commit_with_auto_add
            pause
            ;;
        7)
            push_with_guidance
            pause
            ;;
        8)
            clear
            section_title "远程仓库"
            ensure_git_repo && git remote -v
            log "查看 Git 远程仓库"
            pause
            ;;
        9)
            clear
            section_title "添加远程仓库"
            add_or_update_remote
            pause
            ;;
        10)
            clear
            section_title "删除远程仓库"
            ensure_git_repo || { pause; continue; }
            git remote -v
            echo
            read -r -p "请输入要删除的远程名: " remote
            input_not_empty "$remote" || { pause; continue; }
            read -r -p "确认删除远程仓库 $remote？[y/N]: " confirm
            if _confirm_yes "$confirm"; then
                git remote remove "$remote" && success "远程仓库已删除：$remote"
                log "删除 Git 远程仓库: $remote"
            else
                warning "已取消删除远程仓库。"
            fi
            pause
            ;;
        11)
            clear
            section_title "初始化 Git 仓库"
            check_git || { pause; continue; }
            if is_git_repo; then
                warning "当前目录已经是 Git 仓库。"
            else
                git init && success "Git 仓库初始化完成。"
                log "初始化 Git 仓库"
            fi
            pause
            ;;
        12)
            clear
            section_title "克隆仓库"
            check_git || { pause; continue; }
            read -p "请输入仓库地址: " repo
            input_not_empty "$repo" || { pause; continue; }
            read -r -p "请输入目标目录，留空使用默认目录: " dst
            if [ -n "$dst" ]; then
                git clone "$repo" "$dst"
            else
                git clone "$repo"
            fi
            log "克隆 Git 仓库: $repo"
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

GIT

chmod +x "$PROJECT_DIR/ops_platform.sh"
chmod +x "$PROJECT_DIR/common.sh"
chmod +x "$PROJECT_DIR/modules/"*.sh
touch "$PROJECT_DIR/logs/ops.log"

echo
echo "=========================================="
echo " Linux 运维管理平台部署完成"
echo "=========================================="
echo "项目目录：$PROJECT_DIR"
echo
echo "启动方式："
echo "cd $PROJECT_DIR"
echo "bash ops_platform.sh"
echo
echo "可视化进度条入口："
echo "1. 系统信息与监控 -> 4. 可视化状态总览"
echo "=========================================="


cat > "$PROJECT_DIR/modules/user_manage.sh" <<'USER'
#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

show_menu() {
    clear
    echo "========== 用户管理模块 =========="
    echo "1. 查看系统用户"
    echo "2. 添加用户"
    echo "3. 删除用户"
    echo "4. 修改用户密码"
    echo "5. 创建用户组"
    echo "6. 将用户加入用户组"
    echo "7. 查看用户信息"
    echo "8. 查看当前登录用户"
    echo "9. 查看最近登录记录"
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
            section_title "系统用户列表"
            printf "%-20s %-10s %-30s %-25s %-12s\n" "用户名" "UID" "家目录" "登录Shell" "用户类型"
            echo "--------------------------------------------------------------------------------"
            awk -F: '{
                if ($3 == 0) type="root";
                else if ($3 >= 1000 && $3 < 65534) type="普通用户";
                else type="系统用户";
                printf "%-20s %-10s %-30s %-25s %-12s\n", $1, $3, $6, $7, type
            }' /etc/passwd
            log "查看系统用户"
            pause
            ;;
        2)
            # 已禁用 root 强制拦截，改为执行时询问 sudo。
            read -p "请输入新用户名: " username
            input_not_empty "$username" || { pause; continue; }
            if id "$username" >/dev/null 2>&1; then
                warning "用户已存在：$username"
            else
                run_root_high_risk useradd -m "$username" && success "用户创建成功：$username"
            fi
            log "添加用户: $username"
            pause
            ;;
        3)
            # 已禁用 root 强制拦截，改为执行时询问 sudo。
            read -p "请输入要删除的用户名: " username
            input_not_empty "$username" || { pause; continue; }
            read -p "是否同时删除家目录？[y/N]: " yn
            if [[ "$yn" == "y" || "$yn" == "Y" ]]; then
                run_root_high_risk userdel -r "$username" && success "用户已删除：$username"
            else
                run_root_high_risk userdel "$username" && success "用户已删除：$username"
            fi
            log "删除用户: $username"
            pause
            ;;
        4)
            # 已禁用 root 强制拦截，改为执行时询问 sudo。
            read -p "请输入用户名: " username
            run_root_high_risk passwd "$username"
            log "修改用户密码: $username"
            pause
            ;;
        5)
            # 已禁用 root 强制拦截，改为执行时询问 sudo。
            read -p "请输入用户组名: " groupname
            input_not_empty "$groupname" || { pause; continue; }
            run_root_high_risk groupadd "$groupname" && success "用户组创建成功：$groupname"
            log "创建用户组: $groupname"
            pause
            ;;
        6)
            # 已禁用 root 强制拦截，改为执行时询问 sudo。
            read -p "请输入用户名: " username
            read -p "请输入用户组名: " groupname
            if run_root_high_risk usermod -aG "$groupname" "$username"; then
                success "已将 $username 加入 $groupname"
                log "用户加入用户组: $username -> $groupname"
            fi
            pause
            ;;
        7)
            clear
            read -p "请输入用户名: " username
            if id "$username" >/dev/null 2>&1; then
                section_title "用户详细信息"
                echo "用户名    ：$username"
                echo "UID       ：$(id -u "$username")"
                echo "GID       ：$(id -g "$username")"
                echo "用户组    ：$(id -nG "$username")"
                echo "家目录    ：$(getent passwd "$username" | cut -d: -f6)"
                echo "Shell     ：$(getent passwd "$username" | cut -d: -f7)"
            else
                error "用户不存在：$username"
            fi
            log "查看用户信息: $username"
            pause
            ;;
        8)
            clear
            section_title "当前登录用户"
            who
            log "查看当前登录用户"
            pause
            ;;
        9)
            clear
            section_title "最近登录记录"
            last | head -n 30
            log "查看最近登录记录"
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
USER

cat > "$PROJECT_DIR/modules/file_manage.sh" <<'FILE'
#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

show_menu() {
    clear
    echo "========== 文件管理模块 =========="
    echo "1. 查看当前目录"
    echo "2. 列出目录文件"
    echo "3. 创建目录"
    echo "4. 创建文件"
    echo "5. 删除文件或目录"
    echo "6. 复制文件或目录"
    echo "7. 移动或重命名"
    echo "8. 查看文件内容"
    echo "9. 搜索文件"
    echo "10. 查看磁盘占用"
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
            pwd
            log "查看当前目录"
            pause
            ;;
        2)
            read -p "请输入目录路径，默认当前目录: " dir
            dir=${dir:-.}
            clear
            section_title "目录文件列表：$dir"
            ls -lah "$dir"
            log "列出目录: $dir"
            pause
            ;;
        3)
            read -p "请输入目录路径: " dir
            input_not_empty "$dir" || { pause; continue; }
            mkdir -p "$dir" && success "目录创建成功：$dir"
            log "创建目录: $dir"
            pause
            ;;
        4)
            read -p "请输入文件路径: " file
            input_not_empty "$file" || { pause; continue; }
            touch "$file" && success "文件创建成功：$file"
            log "创建文件: $file"
            pause
            ;;
        5)
            read -p "请输入要删除的路径: " path
            input_not_empty "$path" || { pause; continue; }
            read -p "确认删除 $path ? [y/N]: " yn
            if [[ "$yn" == "y" || "$yn" == "Y" ]]; then
                rm -rf "$path" && success "删除成功：$path"
                log "删除路径: $path"
            else
                warning "已取消"
            fi
            pause
            ;;
        6)
            read -p "源路径: " src
            read -p "目标路径: " dst
            cp -a "$src" "$dst" && success "复制成功"
            log "复制: $src -> $dst"
            pause
            ;;
        7)
            read -p "源路径: " src
            read -p "目标路径: " dst
            mv "$src" "$dst" && success "移动/重命名成功"
            log "移动: $src -> $dst"
            pause
            ;;
        8)
            read -p "请输入文件路径: " file
            clear
            section_title "文件内容：$file"
            if [ -f "$file" ]; then
                echo "下面显示文件前 100 行。"
            else
                error "文件不存在：$file"
                pause
            fi
            log "查看文件: $file"
            ;;
        9)
            read -p "搜索目录，默认当前目录: " dir
            read -p "文件名关键字: " keyword
            dir=${dir:-.}
            clear
            find "$dir" -name "*$keyword*" 2>/dev/null
            log "搜索文件: $dir $keyword"
            pause
            ;;
        10)
            read -p "请输入路径，默认当前目录: " path
            path=${path:-.}
            clear
            section_title "磁盘占用：$path"
            du -sh "$path" 2>/dev/null
            echo
            du -h --max-depth=1 "$path" 2>/dev/null | sort -hr | head -n 20
            log "查看磁盘占用: $path"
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
FILE

cat > "$PROJECT_DIR/modules/process_manage.sh" <<'PROCESS'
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
            # 已禁用 root 强制拦截，改为执行时询问 sudo。
            read -p "请输入 PID: " pid
            run_high_risk kill "$pid" && success "已结束进程：$pid"
            log "结束进程: $pid"
            pause
            ;;
        6)
            clear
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
PROCESS

cat > "$PROJECT_DIR/modules/network_manage.sh" <<'NETWORK'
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
NETWORK
cat >> deploy_linux_ops_platform.sh <<'EOF'

cat > "$PROJECT_DIR/modules/software_manage.sh" <<'SOFTWARE'
#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

detect_pkg() {
    if command_exists apt; then
        echo "apt"
    elif command_exists yum; then
        echo "yum"
    elif command_exists dnf; then
        echo "dnf"
    else
        echo "unknown"
    fi
}

show_menu() {
    clear
    echo "========== 软件管理模块 =========="
    echo "1. 检测包管理器"
    echo "2. 更新软件源"
    echo "3. 安装软件"
    echo "4. 卸载软件"
    echo "5. 查询软件"
    echo "6. 查看已安装软件"
    echo "0. 返回主菜单"
    echo "================================="
}

while true
do
    show_menu
    read -p "请输入功能编号: " choice
    pkg=$(detect_pkg)

    case "$choice" in
        1)
            clear
            echo "当前包管理器：$pkg"
            log "检测包管理器: $pkg"
            pause
            ;;
        2)
            # 已禁用 root 强制拦截，改为执行时询问 sudo。
            case "$pkg" in
                apt) run_or_ask_sudo apt update ;;
                yum) run_or_ask_sudo yum makecache ;;
                dnf) run_or_ask_sudo dnf makecache ;;
                *) error "未知包管理器" ;;
            esac
            log "更新软件源"
            pause
            ;;
        3)
            # 已禁用 root 强制拦截，改为执行时询问 sudo。
            read -p "请输入软件包名: " name
            input_not_empty "$name" || { pause; continue; }
            case "$pkg" in
                apt) run_or_ask_sudo apt install -y "$name" ;;
                yum) run_or_ask_sudo yum install -y "$name" ;;
                dnf) run_or_ask_sudo dnf install -y "$name" ;;
                *) error "未知包管理器" ;;
            esac
            log "安装软件: $name"
            pause
            ;;
        4)
            # 已禁用 root 强制拦截，改为执行时询问 sudo。
            read -p "请输入软件包名: " name
            input_not_empty "$name" || { pause; continue; }
            case "$pkg" in
                apt) run_high_risk apt remove -y "$name" ;;
                yum) run_high_risk yum remove -y "$name" ;;
                dnf) run_high_risk dnf remove -y "$name" ;;
                *) error "未知包管理器" ;;
            esac
            log "卸载软件: $name"
            pause
            ;;
        5)
            read -p "请输入软件包名: " name
            input_not_empty "$name" || { pause; continue; }
            case "$pkg" in
                apt) apt-cache policy "$name" ;;
                yum) yum info "$name" ;;
                dnf) dnf info "$name" ;;
                *) error "未知包管理器" ;;
            esac
            log "查询软件: $name"
            pause
            ;;
        6)
            clear
            case "$pkg" in
                apt) dpkg -l | head -n 100 ;;
                yum|dnf) rpm -qa | head -n 100 ;;
                *) error "未知包管理器"; pause ;;
            esac
            log "查看已安装软件"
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
SOFTWARE

cat > "$PROJECT_DIR/modules/cron_manage.sh" <<'CRON'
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
            clear
            section_title "/etc/crontab"
            run_or_ask_sudo cat /etc/crontab
            section_title "/etc/cron.d"
            ls -lah /etc/cron.d 2>/dev/null
            section_title "/etc/cron.daily"
            ls -lah /etc/cron.daily 2>/dev/null
            log "查看系统定时任务目录"
            pause
            ;;
        4)
            clear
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
CRON

cat > "$PROJECT_DIR/modules/security_manage.sh" <<'SECURITY'
#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

show_menu() {
    clear
    echo "========== 安全管理模块 =========="
    echo "1. 查看登录用户"
    echo "2. 查看最近登录记录"
    echo "3. 查看失败登录记录"
    echo "4. 查看开放端口"
    echo "5. 查看防火墙状态"
    echo "6. 查看 SSH 配置"
    echo "7. 查看 sudo 权限"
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
            who
            log "安全模块查看登录用户"
            pause
            ;;
        2)
            clear
            last | head -n 30
            log "安全模块查看最近登录"
            pause
            ;;
        3)
            clear
            run_or_ask_sudo lastb | head -n 30 || warning "无法读取失败登录记录，可能需要 root 权限"
            log "安全模块查看失败登录"
            pause
            ;;
        4)
            clear
            ss -tulnp 2>/dev/null || netstat -tulnp 2>/dev/null
            log "安全模块查看开放端口"
            pause
            ;;
        5)
            clear
            run_or_ask_sudo systemctl status firewalld || run_or_ask_sudo ufw status || run_or_ask_sudo iptables -L -n
            log "安全模块查看防火墙"
            pause
            ;;
        6)
            clear
            run_or_ask_sudo grep -Ev '^\s*#|^\s*$' /etc/ssh/sshd_config || warning "无法读取 SSH 配置"
            log "安全模块查看 SSH 配置"
            pause
            ;;
        7)
            clear
            section_title "/etc/sudoers"
            run_or_ask_sudo grep -Ev '^\s*#|^\s*$' /etc/sudoers
            section_title "/etc/sudoers.d"
            run_or_ask_sudo ls -lah /etc/sudoers.d
            log "安全模块查看 sudo 权限"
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
SECURITY

cat > "$PROJECT_DIR/modules/docker_manage.sh" <<'DOCKER'
#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

detect_pkg_manager() {
    if command_exists apt; then
        echo "apt"
    elif command_exists yum; then
        echo "yum"
    elif command_exists dnf; then
        echo "dnf"
    else
        echo "unknown"
    fi
}

install_docker_if_needed() {
    local pm

    if command_exists docker; then
        return 0
    fi

    warning "未检测到 Docker。"
    read -r -p "是否现在尝试自动安装 Docker？[y/N]: " confirm
    if ! _confirm_yes "$confirm"; then
        warning "已取消安装 Docker。"
        return 1
    fi

    pm=$(detect_pkg_manager)
    case "$pm" in
        apt) run_or_ask_sudo apt install -y docker.io ;;
        yum) run_or_ask_sudo yum install -y docker ;;
        dnf) run_or_ask_sudo dnf install -y docker ;;
        *) error "未检测到支持的包管理器，无法自动安装 Docker。"; return 1 ;;
    esac

    if command_exists docker; then
        success "Docker 安装完成。"
        if command_exists systemctl; then
            run_or_ask_sudo systemctl enable --now docker
        fi
        return 0
    fi

    error "Docker 安装后仍不可用，请检查软件源或手动安装。"
    return 1
}

check_docker() {
    install_docker_if_needed
}

configure_docker_registry() {
    local mirror
    local tmp_file

    read -r -p "请输入镜像源地址，例如 https://docker.1ms.run: " mirror
    input_not_empty "$mirror" || return 1

    tmp_file="$(mktemp)" || return 1
    cat > "$tmp_file" <<EOF
{
  "registry-mirrors": ["$mirror"]
}
EOF

    run_or_ask_sudo mkdir -p /etc/docker &&
    run_or_ask_sudo cp "$tmp_file" /etc/docker/daemon.json &&
    rm -f "$tmp_file" &&
    success "Docker 镜像源已写入 /etc/docker/daemon.json"

    if command_exists systemctl; then
        run_or_ask_sudo systemctl restart docker
    else
        run_or_ask_sudo service docker restart
    fi
}

show_menu() {
    clear
    echo "========== Docker 管理模块 =========="
    echo "1. 查看 Docker 版本"
    echo "2. 查看容器列表"
    echo "3. 查看镜像列表"
    echo "4. 拉取镜像"
    echo "5. 创建并运行容器"
    echo "6. 启动容器"
    echo "7. 停止容器"
    echo "8. 重启容器"
    echo "9. 查看容器日志"
    echo "10. 删除容器"
    echo "11. 删除镜像"
    echo "12. 配置 Docker 镜像源"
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
            check_docker && run_or_ask_sudo docker version
            log "查看 Docker 版本"
            pause
            ;;
        2)
            clear
            check_docker && run_or_ask_sudo docker ps -a
            log "查看 Docker 容器"
            pause
            ;;
        3)
            clear
            check_docker && run_or_ask_sudo docker images
            log "查看 Docker 镜像"
            pause
            ;;
        4)
            check_docker || { pause; continue; }
            read -r -p "请输入镜像名，例如 nginx:latest: " image
            input_not_empty "$image" || { pause; continue; }
            run_or_ask_sudo docker pull "$image"
            log "拉取 Docker 镜像: $image"
            pause
            ;;
        5)
            check_docker || { pause; continue; }
            read -r -p "请输入镜像名，例如 nginx:latest: " image
            input_not_empty "$image" || { pause; continue; }
            read -r -p "请输入容器名称: " name
            input_not_empty "$name" || { pause; continue; }
            read -r -p "请输入端口映射，留空则不映射，例如 8080:80: " ports
            read -r -p "请输入启动命令，留空使用镜像默认命令: " cmd
            if [ -n "$ports" ] && [ -n "$cmd" ]; then
                run_or_ask_sudo docker run -d --name "$name" -p "$ports" "$image" $cmd
            elif [ -n "$ports" ]; then
                run_or_ask_sudo docker run -d --name "$name" -p "$ports" "$image"
            elif [ -n "$cmd" ]; then
                run_or_ask_sudo docker run -d --name "$name" "$image" $cmd
            else
                run_or_ask_sudo docker run -d --name "$name" "$image"
            fi
            log "创建并运行 Docker 容器: $name ($image)"
            pause
            ;;
        6)
            check_docker || { pause; continue; }
            read -p "请输入容器名或 ID: " name
            run_or_ask_sudo docker start "$name"
            log "启动容器: $name"
            pause
            ;;
        7)
            check_docker || { pause; continue; }
            read -p "请输入容器名或 ID: " name
            run_or_ask_sudo docker stop "$name"
            log "停止容器: $name"
            pause
            ;;
        8)
            check_docker || { pause; continue; }
            read -p "请输入容器名或 ID: " name
            run_or_ask_sudo docker restart "$name"
            log "重启容器: $name"
            pause
            ;;
        9)
            check_docker || { pause; continue; }
            read -p "请输入容器名或 ID: " name
            run_or_ask_sudo docker logs --tail=100 "$name"
            log "查看容器日志: $name"
            pause
            ;;
        10)
            check_docker || { pause; continue; }
            read -p "请输入容器名或 ID: " name
            run_high_risk docker rm "$name"
            log "删除容器: $name"
            pause
            ;;
        11)
            check_docker || { pause; continue; }
            read -p "请输入镜像名或 ID: " name
            run_high_risk docker rmi "$name"
            log "删除镜像: $name"
            pause
            ;;
        12)
            clear
            section_title "配置 Docker 镜像源"
            check_docker || { pause; continue; }
            configure_docker_registry
            log "配置 Docker 镜像源"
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

DOCKER

cat > "$PROJECT_DIR/modules/git_manage.sh" <<'GIT'
#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

detect_pkg_manager() {
    if command_exists apt; then
        echo "apt"
    elif command_exists yum; then
        echo "yum"
    elif command_exists dnf; then
        echo "dnf"
    else
        echo "unknown"
    fi
}

install_git_if_needed() {
    local pm

    if command_exists git; then
        return 0
    fi

    warning "未检测到 Git。"
    read -r -p "是否现在尝试自动安装 Git？[y/N]: " confirm
    if ! _confirm_yes "$confirm"; then
        warning "已取消安装 Git。"
        return 1
    fi

    pm=$(detect_pkg_manager)
    case "$pm" in
        apt) run_or_ask_sudo apt install -y git ;;
        yum) run_or_ask_sudo yum install -y git ;;
        dnf) run_or_ask_sudo dnf install -y git ;;
        *) error "未检测到支持的包管理器，无法自动安装 Git。"; return 1 ;;
    esac

    if command_exists git; then
        success "Git 安装完成。"
        return 0
    fi

    error "Git 安装后仍不可用，请检查软件源或手动安装。"
    return 1
}

check_git() {
    install_git_if_needed
}

is_git_repo() {
    git rev-parse --is-inside-work-tree >/dev/null 2>&1
}

ensure_git_repo() {
    check_git || return 1

    if is_git_repo; then
        return 0
    fi

    warning "当前目录不是 Git 仓库。"
    read -r -p "是否在当前目录初始化 Git 仓库？[y/N]: " confirm
    if _confirm_yes "$confirm"; then
        git init && success "Git 仓库初始化完成。"
        return $?
    fi

    warning "请先初始化仓库，或进入已有 Git 仓库目录。"
    return 1
}

add_or_update_remote() {
    local remote
    local url
    local confirm

    ensure_git_repo || return 1
    read -r -p "请输入远程名，默认 origin: " remote
    remote=${remote:-origin}
    read -r -p "请输入远程仓库地址: " url
    input_not_empty "$url" || return 1
    if git remote get-url "$remote" >/dev/null 2>&1; then
        warning "远程仓库 $remote 已存在。"
        read -r -p "是否覆盖该远程地址？[y/N]: " confirm
        if _confirm_yes "$confirm"; then
            git remote set-url "$remote" "$url" && success "远程仓库已更新：$remote -> $url"
        else
            warning "已取消添加远程仓库。"
            return 1
        fi
    else
        git remote add "$remote" "$url" && success "远程仓库已添加：$remote -> $url"
    fi
    log "添加/更新 Git 远程仓库: $remote -> $url"
}

handle_push_failure() {
    local err_file="$1"
    local remote="$2"
    local confirm

    if grep -Eqi "does not appear to be a git repository|No such remote|Repository not found" "$err_file"; then
        warning "推送失败：远程仓库未配置、地址错误或仓库不存在。"
        read -r -p "是否现在进入添加/更新远程仓库？[y/N]: " confirm
        if _confirm_yes "$confirm"; then
            add_or_update_remote
        fi
    elif grep -Eqi "Authentication failed|Invalid username or token|Password authentication is not supported|403|Permission to .* denied" "$err_file"; then
        warning "推送失败：GitHub 认证或权限不足。"
        echo "HTTPS 推送需要使用 Personal Access Token，不能使用 GitHub 登录密码。"
        echo "也可以把远程地址改为 SSH，例如 git@github.com:用户名/仓库名.git。"
        read -r -p "是否现在更新远程仓库 $remote 的地址？[y/N]: " confirm
        if _confirm_yes "$confirm"; then
            add_or_update_remote
        fi
    else
        warning "推送失败，请根据上方 Git 输出检查原因。"
    fi
}

push_with_guidance() {
    local remote
    local branch
    local current_branch
    local tmp_err
    local ret

    ensure_git_repo || return 1
    read -r -p "请输入远程名，默认 origin: " remote
    remote=${remote:-origin}
    current_branch=$(git branch --show-current 2>/dev/null)
    read -r -p "请输入分支名，默认当前分支 ${current_branch:-master}: " branch
    branch=${branch:-${current_branch:-master}}

    tmp_err="$(mktemp)" || {
        git push -u "$remote" "$branch"
        return $?
    }

    git push -u "$remote" "$branch" 2> >(tee "$tmp_err" >&2)
    ret=$?
    if [ "$ret" -ne 0 ]; then
        handle_push_failure "$tmp_err" "$remote"
    fi
    rm -f "$tmp_err"
    log "Git push: $remote $branch"
    return "$ret"
}

commit_with_auto_add() {
    local msg
    local confirm

    ensure_git_repo || return 1
    read -p "请输入提交说明: " msg
    input_not_empty "$msg" || return 1

    if ! git diff --quiet || [ -n "$(git ls-files --others --exclude-standard)" ]; then
        warning "检测到有未暂存的修改或未跟踪文件。"
        read -r -p "是否先自动执行 git add .？[Y/n]: " confirm
        if [ -z "$confirm" ] || _confirm_yes "$confirm"; then
            git add . || return 1
            success "已执行 git add ."
        else
            warning "已跳过 git add .，将只提交已暂存内容。"
        fi
    fi

    if git diff --cached --quiet; then
        warning "没有可提交的暂存内容。"
        return 1
    fi

    git commit -m "$msg"
    log "Git commit: $msg"
}

show_menu() {
    clear
    echo "========== Git 管理模块 =========="
    echo "1. 查看 Git 版本"
    echo "2. 查看当前仓库状态"
    echo "3. 拉取代码"
    echo "4. 查看提交日志"
    echo "5. 添加全部文件"
    echo "6. 提交代码"
    echo "7. 推送代码"
    echo "8. 查看远程仓库"
    echo "9. 添加远程仓库"
    echo "10. 删除远程仓库"
    echo "11. 初始化 Git 仓库"
    echo "12. 克隆仓库"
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
            check_git && git --version
            log "查看 Git 版本"
            pause
            ;;
        2)
            clear
            ensure_git_repo && git status
            log "查看 Git 状态"
            pause
            ;;
        3)
            ensure_git_repo || { pause; continue; }
            git pull
            log "Git pull"
            pause
            ;;
        4)
            clear
            section_title "提交记录"
            ensure_git_repo && git --no-pager log --oneline --graph --decorate -n 30
            log "查看 Git 日志"
            pause
            ;;
        5)
            ensure_git_repo && git add . && success "已执行 git add ."
            log "Git add"
            pause
            ;;
        6)
            commit_with_auto_add
            pause
            ;;
        7)
            push_with_guidance
            pause
            ;;
        8)
            clear
            section_title "远程仓库"
            ensure_git_repo && git remote -v
            log "查看 Git 远程仓库"
            pause
            ;;
        9)
            clear
            section_title "添加远程仓库"
            add_or_update_remote
            pause
            ;;
        10)
            clear
            section_title "删除远程仓库"
            ensure_git_repo || { pause; continue; }
            git remote -v
            echo
            read -r -p "请输入要删除的远程名: " remote
            input_not_empty "$remote" || { pause; continue; }
            read -r -p "确认删除远程仓库 $remote？[y/N]: " confirm
            if _confirm_yes "$confirm"; then
                git remote remove "$remote" && success "远程仓库已删除：$remote"
                log "删除 Git 远程仓库: $remote"
            else
                warning "已取消删除远程仓库。"
            fi
            pause
            ;;
        11)
            clear
            section_title "初始化 Git 仓库"
            check_git || { pause; continue; }
            if is_git_repo; then
                warning "当前目录已经是 Git 仓库。"
            else
                git init && success "Git 仓库初始化完成。"
                log "初始化 Git 仓库"
            fi
            pause
            ;;
        12)
            clear
            section_title "克隆仓库"
            check_git || { pause; continue; }
            read -p "请输入仓库地址: " repo
            input_not_empty "$repo" || { pause; continue; }
            read -r -p "请输入目标目录，留空使用默认目录: " dst
            if [ -n "$dst" ]; then
                git clone "$repo" "$dst"
            else
                git clone "$repo"
            fi
            log "克隆 Git 仓库: $repo"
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

GIT

chmod +x "$PROJECT_DIR/ops_platform.sh"
chmod +x "$PROJECT_DIR/common.sh"
chmod +x "$PROJECT_DIR/modules/"*.sh
touch "$PROJECT_DIR/logs/ops.log"

echo
echo "=========================================="
echo " Linux 运维管理平台部署完成"
echo "=========================================="
echo "项目目录：$PROJECT_DIR"
echo
echo "启动方式："
echo "cd $PROJECT_DIR"
echo "bash ops_platform.sh"
echo
echo "可视化进度条入口："
echo "1. 系统信息与监控 -> 4. 可视化状态总览"
echo "=========================================="


cat > "$PROJECT_DIR/modules/software_manage.sh" <<'SOFTWARE'
#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

detect_pkg() {
    if command_exists apt; then
        echo "apt"
    elif command_exists yum; then
        echo "yum"
    elif command_exists dnf; then
        echo "dnf"
    else
        echo "unknown"
    fi
}

show_menu() {
    clear
    echo "========== 软件管理模块 =========="
    echo "1. 检测包管理器"
    echo "2. 更新软件源"
    echo "3. 安装软件"
    echo "4. 卸载软件"
    echo "5. 查询软件"
    echo "6. 查看已安装软件"
    echo "0. 返回主菜单"
    echo "================================="
}

while true
do
    show_menu
    read -p "请输入功能编号: " choice
    pkg=$(detect_pkg)

    case "$choice" in
        1)
            clear
            echo "当前包管理器：$pkg"
            log "检测包管理器: $pkg"
            pause
            ;;
        2)
            # 已禁用 root 强制拦截，改为执行时询问 sudo。
            case "$pkg" in
                apt) run_or_ask_sudo apt update ;;
                yum) run_or_ask_sudo yum makecache ;;
                dnf) run_or_ask_sudo dnf makecache ;;
                *) error "未知包管理器" ;;
            esac
            log "更新软件源"
            pause
            ;;
        3)
            # 已禁用 root 强制拦截，改为执行时询问 sudo。
            read -p "请输入软件包名: " name
            input_not_empty "$name" || { pause; continue; }
            case "$pkg" in
                apt) run_or_ask_sudo apt install -y "$name" ;;
                yum) run_or_ask_sudo yum install -y "$name" ;;
                dnf) run_or_ask_sudo dnf install -y "$name" ;;
                *) error "未知包管理器" ;;
            esac
            log "安装软件: $name"
            pause
            ;;
        4)
            # 已禁用 root 强制拦截，改为执行时询问 sudo。
            read -p "请输入软件包名: " name
            input_not_empty "$name" || { pause; continue; }
            case "$pkg" in
                apt) run_high_risk apt remove -y "$name" ;;
                yum) run_high_risk yum remove -y "$name" ;;
                dnf) run_high_risk dnf remove -y "$name" ;;
                *) error "未知包管理器" ;;
            esac
            log "卸载软件: $name"
            pause
            ;;
        5)
            read -p "请输入软件包名: " name
            input_not_empty "$name" || { pause; continue; }
            case "$pkg" in
                apt) apt-cache policy "$name" ;;
                yum) yum info "$name" ;;
                dnf) dnf info "$name" ;;
                *) error "未知包管理器" ;;
            esac
            log "查询软件: $name"
            pause
            ;;
        6)
            clear
            case "$pkg" in
                apt) dpkg -l | head -n 100 ;;
                yum|dnf) rpm -qa | head -n 100 ;;
                *) error "未知包管理器"; pause ;;
            esac
            log "查看已安装软件"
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
SOFTWARE

cat > "$PROJECT_DIR/modules/cron_manage.sh" <<'CRON'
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
            clear
            section_title "/etc/crontab"
            run_or_ask_sudo cat /etc/crontab
            section_title "/etc/cron.d"
            ls -lah /etc/cron.d 2>/dev/null
            section_title "/etc/cron.daily"
            ls -lah /etc/cron.daily 2>/dev/null
            log "查看系统定时任务目录"
            pause
            ;;
        4)
            clear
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
CRON

cat > "$PROJECT_DIR/modules/security_manage.sh" <<'SECURITY'
#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

show_menu() {
    clear
    echo "========== 安全管理模块 =========="
    echo "1. 查看登录用户"
    echo "2. 查看最近登录记录"
    echo "3. 查看失败登录记录"
    echo "4. 查看开放端口"
    echo "5. 查看防火墙状态"
    echo "6. 查看 SSH 配置"
    echo "7. 查看 sudo 权限"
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
            who
            log "安全模块查看登录用户"
            pause
            ;;
        2)
            clear
            last | head -n 30
            log "安全模块查看最近登录"
            pause
            ;;
        3)
            clear
            run_or_ask_sudo lastb | head -n 30 || warning "无法读取失败登录记录，可能需要 root 权限"
            log "安全模块查看失败登录"
            pause
            ;;
        4)
            clear
            ss -tulnp 2>/dev/null || netstat -tulnp 2>/dev/null
            log "安全模块查看开放端口"
            pause
            ;;
        5)
            clear
            run_or_ask_sudo systemctl status firewalld || run_or_ask_sudo ufw status || run_or_ask_sudo iptables -L -n
            log "安全模块查看防火墙"
            pause
            ;;
        6)
            clear
            run_or_ask_sudo grep -Ev '^\s*#|^\s*$' /etc/ssh/sshd_config || warning "无法读取 SSH 配置"
            log "安全模块查看 SSH 配置"
            pause
            ;;
        7)
            clear
            section_title "/etc/sudoers"
            run_or_ask_sudo grep -Ev '^\s*#|^\s*$' /etc/sudoers
            section_title "/etc/sudoers.d"
            run_or_ask_sudo ls -lah /etc/sudoers.d
            log "安全模块查看 sudo 权限"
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
SECURITY

cat > "$PROJECT_DIR/modules/docker_manage.sh" <<'DOCKER'
#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

detect_pkg_manager() {
    if command_exists apt; then
        echo "apt"
    elif command_exists yum; then
        echo "yum"
    elif command_exists dnf; then
        echo "dnf"
    else
        echo "unknown"
    fi
}

install_docker_if_needed() {
    local pm

    if command_exists docker; then
        return 0
    fi

    warning "未检测到 Docker。"
    read -r -p "是否现在尝试自动安装 Docker？[y/N]: " confirm
    if ! _confirm_yes "$confirm"; then
        warning "已取消安装 Docker。"
        return 1
    fi

    pm=$(detect_pkg_manager)
    case "$pm" in
        apt) run_or_ask_sudo apt install -y docker.io ;;
        yum) run_or_ask_sudo yum install -y docker ;;
        dnf) run_or_ask_sudo dnf install -y docker ;;
        *) error "未检测到支持的包管理器，无法自动安装 Docker。"; return 1 ;;
    esac

    if command_exists docker; then
        success "Docker 安装完成。"
        if command_exists systemctl; then
            run_or_ask_sudo systemctl enable --now docker
        fi
        return 0
    fi

    error "Docker 安装后仍不可用，请检查软件源或手动安装。"
    return 1
}

check_docker() {
    install_docker_if_needed
}

configure_docker_registry() {
    local mirror
    local tmp_file

    read -r -p "请输入镜像源地址，例如 https://docker.1ms.run: " mirror
    input_not_empty "$mirror" || return 1

    tmp_file="$(mktemp)" || return 1
    cat > "$tmp_file" <<EOF
{
  "registry-mirrors": ["$mirror"]
}
EOF

    run_or_ask_sudo mkdir -p /etc/docker &&
    run_or_ask_sudo cp "$tmp_file" /etc/docker/daemon.json &&
    rm -f "$tmp_file" &&
    success "Docker 镜像源已写入 /etc/docker/daemon.json"

    if command_exists systemctl; then
        run_or_ask_sudo systemctl restart docker
    else
        run_or_ask_sudo service docker restart
    fi
}

show_menu() {
    clear
    echo "========== Docker 管理模块 =========="
    echo "1. 查看 Docker 版本"
    echo "2. 查看容器列表"
    echo "3. 查看镜像列表"
    echo "4. 拉取镜像"
    echo "5. 创建并运行容器"
    echo "6. 启动容器"
    echo "7. 停止容器"
    echo "8. 重启容器"
    echo "9. 查看容器日志"
    echo "10. 删除容器"
    echo "11. 删除镜像"
    echo "12. 配置 Docker 镜像源"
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
            check_docker && run_or_ask_sudo docker version
            log "查看 Docker 版本"
            pause
            ;;
        2)
            clear
            check_docker && run_or_ask_sudo docker ps -a
            log "查看 Docker 容器"
            pause
            ;;
        3)
            clear
            check_docker && run_or_ask_sudo docker images
            log "查看 Docker 镜像"
            pause
            ;;
        4)
            check_docker || { pause; continue; }
            read -r -p "请输入镜像名，例如 nginx:latest: " image
            input_not_empty "$image" || { pause; continue; }
            run_or_ask_sudo docker pull "$image"
            log "拉取 Docker 镜像: $image"
            pause
            ;;
        5)
            check_docker || { pause; continue; }
            read -r -p "请输入镜像名，例如 nginx:latest: " image
            input_not_empty "$image" || { pause; continue; }
            read -r -p "请输入容器名称: " name
            input_not_empty "$name" || { pause; continue; }
            read -r -p "请输入端口映射，留空则不映射，例如 8080:80: " ports
            read -r -p "请输入启动命令，留空使用镜像默认命令: " cmd
            if [ -n "$ports" ] && [ -n "$cmd" ]; then
                run_or_ask_sudo docker run -d --name "$name" -p "$ports" "$image" $cmd
            elif [ -n "$ports" ]; then
                run_or_ask_sudo docker run -d --name "$name" -p "$ports" "$image"
            elif [ -n "$cmd" ]; then
                run_or_ask_sudo docker run -d --name "$name" "$image" $cmd
            else
                run_or_ask_sudo docker run -d --name "$name" "$image"
            fi
            log "创建并运行 Docker 容器: $name ($image)"
            pause
            ;;
        6)
            check_docker || { pause; continue; }
            read -p "请输入容器名或 ID: " name
            run_or_ask_sudo docker start "$name"
            log "启动容器: $name"
            pause
            ;;
        7)
            check_docker || { pause; continue; }
            read -p "请输入容器名或 ID: " name
            run_or_ask_sudo docker stop "$name"
            log "停止容器: $name"
            pause
            ;;
        8)
            check_docker || { pause; continue; }
            read -p "请输入容器名或 ID: " name
            run_or_ask_sudo docker restart "$name"
            log "重启容器: $name"
            pause
            ;;
        9)
            check_docker || { pause; continue; }
            read -p "请输入容器名或 ID: " name
            run_or_ask_sudo docker logs --tail=100 "$name"
            log "查看容器日志: $name"
            pause
            ;;
        10)
            check_docker || { pause; continue; }
            read -p "请输入容器名或 ID: " name
            run_high_risk docker rm "$name"
            log "删除容器: $name"
            pause
            ;;
        11)
            check_docker || { pause; continue; }
            read -p "请输入镜像名或 ID: " name
            run_high_risk docker rmi "$name"
            log "删除镜像: $name"
            pause
            ;;
        12)
            clear
            section_title "配置 Docker 镜像源"
            check_docker || { pause; continue; }
            configure_docker_registry
            log "配置 Docker 镜像源"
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

DOCKER

cat > "$PROJECT_DIR/modules/git_manage.sh" <<'GIT'
#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

detect_pkg_manager() {
    if command_exists apt; then
        echo "apt"
    elif command_exists yum; then
        echo "yum"
    elif command_exists dnf; then
        echo "dnf"
    else
        echo "unknown"
    fi
}

install_git_if_needed() {
    local pm

    if command_exists git; then
        return 0
    fi

    warning "未检测到 Git。"
    read -r -p "是否现在尝试自动安装 Git？[y/N]: " confirm
    if ! _confirm_yes "$confirm"; then
        warning "已取消安装 Git。"
        return 1
    fi

    pm=$(detect_pkg_manager)
    case "$pm" in
        apt) run_or_ask_sudo apt install -y git ;;
        yum) run_or_ask_sudo yum install -y git ;;
        dnf) run_or_ask_sudo dnf install -y git ;;
        *) error "未检测到支持的包管理器，无法自动安装 Git。"; return 1 ;;
    esac

    if command_exists git; then
        success "Git 安装完成。"
        return 0
    fi

    error "Git 安装后仍不可用，请检查软件源或手动安装。"
    return 1
}

check_git() {
    install_git_if_needed
}

is_git_repo() {
    git rev-parse --is-inside-work-tree >/dev/null 2>&1
}

ensure_git_repo() {
    check_git || return 1

    if is_git_repo; then
        return 0
    fi

    warning "当前目录不是 Git 仓库。"
    read -r -p "是否在当前目录初始化 Git 仓库？[y/N]: " confirm
    if _confirm_yes "$confirm"; then
        git init && success "Git 仓库初始化完成。"
        return $?
    fi

    warning "请先初始化仓库，或进入已有 Git 仓库目录。"
    return 1
}

add_or_update_remote() {
    local remote
    local url
    local confirm

    ensure_git_repo || return 1
    read -r -p "请输入远程名，默认 origin: " remote
    remote=${remote:-origin}
    read -r -p "请输入远程仓库地址: " url
    input_not_empty "$url" || return 1
    if git remote get-url "$remote" >/dev/null 2>&1; then
        warning "远程仓库 $remote 已存在。"
        read -r -p "是否覆盖该远程地址？[y/N]: " confirm
        if _confirm_yes "$confirm"; then
            git remote set-url "$remote" "$url" && success "远程仓库已更新：$remote -> $url"
        else
            warning "已取消添加远程仓库。"
            return 1
        fi
    else
        git remote add "$remote" "$url" && success "远程仓库已添加：$remote -> $url"
    fi
    log "添加/更新 Git 远程仓库: $remote -> $url"
}

handle_push_failure() {
    local err_file="$1"
    local remote="$2"
    local confirm

    if grep -Eqi "does not appear to be a git repository|No such remote|Repository not found" "$err_file"; then
        warning "推送失败：远程仓库未配置、地址错误或仓库不存在。"
        read -r -p "是否现在进入添加/更新远程仓库？[y/N]: " confirm
        if _confirm_yes "$confirm"; then
            add_or_update_remote
        fi
    elif grep -Eqi "Authentication failed|Invalid username or token|Password authentication is not supported|403|Permission to .* denied" "$err_file"; then
        warning "推送失败：GitHub 认证或权限不足。"
        echo "HTTPS 推送需要使用 Personal Access Token，不能使用 GitHub 登录密码。"
        echo "也可以把远程地址改为 SSH，例如 git@github.com:用户名/仓库名.git。"
        read -r -p "是否现在更新远程仓库 $remote 的地址？[y/N]: " confirm
        if _confirm_yes "$confirm"; then
            add_or_update_remote
        fi
    else
        warning "推送失败，请根据上方 Git 输出检查原因。"
    fi
}

push_with_guidance() {
    local remote
    local branch
    local current_branch
    local tmp_err
    local ret

    ensure_git_repo || return 1
    read -r -p "请输入远程名，默认 origin: " remote
    remote=${remote:-origin}
    current_branch=$(git branch --show-current 2>/dev/null)
    read -r -p "请输入分支名，默认当前分支 ${current_branch:-master}: " branch
    branch=${branch:-${current_branch:-master}}

    tmp_err="$(mktemp)" || {
        git push -u "$remote" "$branch"
        return $?
    }

    git push -u "$remote" "$branch" 2> >(tee "$tmp_err" >&2)
    ret=$?
    if [ "$ret" -ne 0 ]; then
        handle_push_failure "$tmp_err" "$remote"
    fi
    rm -f "$tmp_err"
    log "Git push: $remote $branch"
    return "$ret"
}

commit_with_auto_add() {
    local msg
    local confirm

    ensure_git_repo || return 1
    read -p "请输入提交说明: " msg
    input_not_empty "$msg" || return 1

    if ! git diff --quiet || [ -n "$(git ls-files --others --exclude-standard)" ]; then
        warning "检测到有未暂存的修改或未跟踪文件。"
        read -r -p "是否先自动执行 git add .？[Y/n]: " confirm
        if [ -z "$confirm" ] || _confirm_yes "$confirm"; then
            git add . || return 1
            success "已执行 git add ."
        else
            warning "已跳过 git add .，将只提交已暂存内容。"
        fi
    fi

    if git diff --cached --quiet; then
        warning "没有可提交的暂存内容。"
        return 1
    fi

    git commit -m "$msg"
    log "Git commit: $msg"
}

show_menu() {
    clear
    echo "========== Git 管理模块 =========="
    echo "1. 查看 Git 版本"
    echo "2. 查看当前仓库状态"
    echo "3. 拉取代码"
    echo "4. 查看提交日志"
    echo "5. 添加全部文件"
    echo "6. 提交代码"
    echo "7. 推送代码"
    echo "8. 查看远程仓库"
    echo "9. 添加远程仓库"
    echo "10. 删除远程仓库"
    echo "11. 初始化 Git 仓库"
    echo "12. 克隆仓库"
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
            check_git && git --version
            log "查看 Git 版本"
            pause
            ;;
        2)
            clear
            ensure_git_repo && git status
            log "查看 Git 状态"
            pause
            ;;
        3)
            ensure_git_repo || { pause; continue; }
            git pull
            log "Git pull"
            pause
            ;;
        4)
            clear
            section_title "提交记录"
            ensure_git_repo && git --no-pager log --oneline --graph --decorate -n 30
            log "查看 Git 日志"
            pause
            ;;
        5)
            ensure_git_repo && git add . && success "已执行 git add ."
            log "Git add"
            pause
            ;;
        6)
            commit_with_auto_add
            pause
            ;;
        7)
            push_with_guidance
            pause
            ;;
        8)
            clear
            section_title "远程仓库"
            ensure_git_repo && git remote -v
            log "查看 Git 远程仓库"
            pause
            ;;
        9)
            clear
            section_title "添加远程仓库"
            add_or_update_remote
            pause
            ;;
        10)
            clear
            section_title "删除远程仓库"
            ensure_git_repo || { pause; continue; }
            git remote -v
            echo
            read -r -p "请输入要删除的远程名: " remote
            input_not_empty "$remote" || { pause; continue; }
            read -r -p "确认删除远程仓库 $remote？[y/N]: " confirm
            if _confirm_yes "$confirm"; then
                git remote remove "$remote" && success "远程仓库已删除：$remote"
                log "删除 Git 远程仓库: $remote"
            else
                warning "已取消删除远程仓库。"
            fi
            pause
            ;;
        11)
            clear
            section_title "初始化 Git 仓库"
            check_git || { pause; continue; }
            if is_git_repo; then
                warning "当前目录已经是 Git 仓库。"
            else
                git init && success "Git 仓库初始化完成。"
                log "初始化 Git 仓库"
            fi
            pause
            ;;
        12)
            clear
            section_title "克隆仓库"
            check_git || { pause; continue; }
            read -p "请输入仓库地址: " repo
            input_not_empty "$repo" || { pause; continue; }
            read -r -p "请输入目标目录，留空使用默认目录: " dst
            if [ -n "$dst" ]; then
                git clone "$repo" "$dst"
            else
                git clone "$repo"
            fi
            log "克隆 Git 仓库: $repo"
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

GIT

chmod +x "$PROJECT_DIR/ops_platform.sh"
chmod +x "$PROJECT_DIR/common.sh"
chmod +x "$PROJECT_DIR/modules/"*.sh
touch "$PROJECT_DIR/logs/ops.log"

echo
echo "=========================================="
echo " Linux 运维管理平台部署完成"
echo "=========================================="
echo "项目目录：$PROJECT_DIR"
echo
echo "启动方式："
echo "cd $PROJECT_DIR"
echo "bash ops_platform.sh"
echo
echo "可视化进度条入口："
echo "1. 系统信息与监控 -> 4. 可视化状态总览"
echo "=========================================="



