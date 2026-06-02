#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

check_git() {
    if ! command_exists git; then
        error "未安装 git"
        return 1
    fi
    return 0
}

show_menu() {
    clear
    echo "========== Git 管理模块 =========="
    echo "1. 查看 Git 版本"
    echo "2. 查看当前仓库状态"
    echo "3. 拉取代码"
    echo "4. 提交代码"
    echo "5. 查看分支"
    echo "6. 切换分支"
    echo "7. 克隆仓库"
    echo "8. 查看提交日志"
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
            check_git && git status
            log "查看 Git 状态"
            pause
            ;;
        3)
            check_git || { pause; continue; }
            git pull
            log "Git pull"
            pause
            ;;
        4)
            check_git || { pause; continue; }
            read -p "请输入提交说明: " msg
            git add .
            git commit -m "$msg"
            log "Git commit: $msg"
            pause
            ;;
        5)
            clear
            check_git && git branch -a
            log "查看 Git 分支"
            pause
            ;;
        6)
            check_git || { pause; continue; }
            read -p "请输入分支名: " branch
            git checkout "$branch"
            log "切换 Git 分支: $branch"
            pause
            ;;
        7)
            check_git || { pause; continue; }
            read -p "请输入仓库地址: " repo
            git clone "$repo"
            log "克隆 Git 仓库: $repo"
            pause
            ;;
        8)
            clear
            check_git && git log --oneline --graph --decorate -n 30
            log "查看 Git 日志"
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
