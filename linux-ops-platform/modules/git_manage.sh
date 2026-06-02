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
    echo "9. 初始化 Git 仓库"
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
            ensure_git_repo || { pause; continue; }
            read -p "请输入提交说明: " msg
            input_not_empty "$msg" || { pause; continue; }
            git add .
            git commit -m "$msg"
            log "Git commit: $msg"
            pause
            ;;
        5)
            clear
            ensure_git_repo && git branch -a
            log "查看 Git 分支"
            pause
            ;;
        6)
            ensure_git_repo || { pause; continue; }
            read -p "请输入分支名: " branch
            input_not_empty "$branch" || { pause; continue; }
            git checkout "$branch"
            log "切换 Git 分支: $branch"
            pause
            ;;
        7)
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
        8)
            clear
            ensure_git_repo && git --no-pager log --oneline --graph --decorate -n 30
            log "查看 Git 日志"
            pause
            ;;
        9)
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
        0)
            exit 0
            ;;
        *)
            error "输入错误，请重新选择！"
            pause
            ;;
    esac
done
