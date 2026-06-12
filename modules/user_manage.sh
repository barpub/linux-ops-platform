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
            echo "说明："
            echo "用户名      ：系统账号名称"
            echo "UID         ：用户编号，0 是 root，1000 以上通常是普通用户"
            echo "家目录      ：用户默认目录"
            echo "登录Shell   ：nologin 或 false 通常表示不能登录"
            echo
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
            read -p "请输入新用户名: " username
            input_not_empty "$username" || { pause; continue; }
            if ! is_valid_name "$username"; then
                error "用户名格式错误。请使用小写字母、数字、下划线或短横线，并以字母或下划线开头。"
                pause
                continue
            fi
            if id "$username" >/dev/null 2>&1; then
                error "用户已存在！"
            else
                run_root_high_risk useradd -m "$username" && success "用户创建成功：$username"
                log "添加用户: $username"
            fi
            pause
            ;;
        3)
            read -p "请输入要删除的用户名: " username
            input_not_empty "$username" || { pause; continue; }
            if [ "$username" = "root" ] || [ "$username" = "$(whoami)" ]; then
                error "拒绝删除 root 或当前登录用户。"
                pause
                continue
            fi
            if id "$username" >/dev/null 2>&1; then
                read -p "是否同时删除家目录？[y/N]: " yn
                if [[ "$yn" == "y" || "$yn" == "Y" ]]; then
                    run_root_high_risk userdel -r "$username"
                else
                    run_root_high_risk userdel "$username"
                fi
                if [ "$?" -eq 0 ]; then
                    success "用户已删除：$username"
                    log "删除用户: $username"
                fi
            else
                error "用户不存在！"
            fi
            pause
            ;;
        4)
            read -p "请输入用户名: " username
            input_not_empty "$username" || { pause; continue; }
            if id "$username" >/dev/null 2>&1; then
                run_root_high_risk passwd "$username"
                log "修改用户密码: $username"
            else
                error "用户不存在！"
            fi
            pause
            ;;
        5)
            read -p "请输入用户组名: " groupname
            input_not_empty "$groupname" || { pause; continue; }
            if ! is_valid_name "$groupname"; then
                error "用户组名格式错误。请使用小写字母、数字、下划线或短横线，并以字母或下划线开头。"
                pause
                continue
            fi
            if getent group "$groupname" >/dev/null; then
                error "用户组已存在！"
            else
                run_root_high_risk groupadd "$groupname" && success "用户组创建成功：$groupname"
                log "创建用户组: $groupname"
            fi
            pause
            ;;
        6)
            read -p "请输入用户名: " username
            read -p "请输入用户组名: " groupname
            input_not_empty "$username" || { pause; continue; }
            input_not_empty "$groupname" || { pause; continue; }
            if ! is_valid_name "$username" || ! is_valid_name "$groupname"; then
                error "用户名或用户组名格式错误。"
                pause
                continue
            fi
            if id "$username" >/dev/null 2>&1 && getent group "$groupname" >/dev/null; then
                if run_root_high_risk usermod -aG "$groupname" "$username"; then
                    success "已将 $username 加入 $groupname"
                    log "用户加入用户组: $username -> $groupname"
                fi
            else
                error "用户或用户组不存在！"
            fi
            pause
            ;;
        7)
            clear
            read -p "请输入用户名: " username
            input_not_empty "$username" || { pause; continue; }

            if id "$username" >/dev/null 2>&1; then
                section_title "用户详细信息"

                uid=$(id -u "$username")
                gid=$(id -g "$username")
                groups=$(id -nG "$username")
                home_dir=$(getent passwd "$username" | cut -d: -f6)
                shell=$(getent passwd "$username" | cut -d: -f7)

                echo "用户名        ：$username"
                echo "用户 UID      ：$uid"
                echo "主组 GID      ：$gid"
                echo "所属用户组    ：$groups"
                echo "家目录        ：$home_dir"
                echo "登录 Shell    ：$shell"

                echo
                echo "---------------- 字段解释 ----------------"
                echo "UID           ：用户唯一编号，0 表示 root 超级管理员"
                echo "GID           ：用户主组编号"
                echo "所属用户组    ：该用户加入的所有用户组"
                echo "登录 Shell    ：用户登录系统后使用的命令解释器"

                echo
                echo "---------------- 权限判断 ----------------"
                if [ "$uid" -eq 0 ]; then
                    echo -e "用户类型      ：${RED}超级管理员 root${RESET}"
                elif [ "$uid" -ge 1000 ] && [ "$uid" -lt 65534 ]; then
                    echo -e "用户类型      ：${GREEN}普通登录用户${RESET}"
                else
                    echo -e "用户类型      ：${YELLOW}系统服务用户${RESET}"
                fi

                if echo "$groups" | grep -qw "sudo"; then
                    echo -e "sudo 权限     ：${RED}有 sudo 管理权限${RESET}"
                else
                    echo -e "sudo 权限     ：${GREEN}无 sudo 管理权限${RESET}"
                fi

                if [[ "$shell" == *nologin ]] || [[ "$shell" == "/bin/false" ]]; then
                    echo -e "登录状态      ：${YELLOW}禁止正常登录${RESET}"
                else
                    echo -e "登录状态      ：${GREEN}允许登录系统${RESET}"
                fi

                echo
                echo "原始 id 信息  ：$(id "$username")"
                log "查看用户信息: $username"
            else
                error "用户不存在！"
            fi
            pause
            ;;
        8)
            clear
            section_title "当前登录用户"
            echo "说明：显示当前正在登录系统的用户、终端、登录时间和来源地址。"
            echo
            who
            log "查看当前登录用户"
            pause
            ;;
        9)
            clear
            section_title "最近登录记录"
            echo "说明：显示最近登录系统的用户记录。"
            echo
            last -n 20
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
