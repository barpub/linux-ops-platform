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
            require_root || { pause; continue; }
            read -p "请输入新用户名: " username
            input_not_empty "$username" || { pause; continue; }
            if id "$username" >/dev/null 2>&1; then
                warning "用户已存在：$username"
            else
                useradd -m "$username" && success "用户创建成功：$username"
            fi
            log "添加用户: $username"
            pause
            ;;
        3)
            require_root || { pause; continue; }
            read -p "请输入要删除的用户名: " username
            input_not_empty "$username" || { pause; continue; }
            read -p "是否同时删除家目录？[y/N]: " yn
            if [[ "$yn" == "y" || "$yn" == "Y" ]]; then
                userdel -r "$username" && success "用户已删除：$username"
            else
                userdel "$username" && success "用户已删除：$username"
            fi
            log "删除用户: $username"
            pause
            ;;
        4)
            require_root || { pause; continue; }
            read -p "请输入用户名: " username
            passwd "$username"
            log "修改用户密码: $username"
            pause
            ;;
        5)
            require_root || { pause; continue; }
            read -p "请输入用户组名: " groupname
            input_not_empty "$groupname" || { pause; continue; }
            groupadd "$groupname" && success "用户组创建成功：$groupname"
            log "创建用户组: $groupname"
            pause
            ;;
        6)
            require_root || { pause; continue; }
            read -p "请输入用户名: " username
            read -p "请输入用户组名: " groupname
            usermod -aG "$groupname" "$username" && success "已将 $username 加入 $groupname"
            log "用户加入用户组: $username -> $groupname"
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
