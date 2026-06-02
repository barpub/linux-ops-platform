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
    echo "4. 查看提交记录"
    echo "5. 添加全部文件"
    echo "6. 提交代码"
    echo "7. 推送代码"
    echo "8. 查看远程仓库"
    echo "9. 添加远程仓库"
    echo "10. 删除远程仓库"
    echo "11. 初始化 Git 仓库"
    echo "12. 克隆仓库"
    echo "0. 返回主菜单"
    echo "================================"
}

while true
do
    show_menu
    read -p "请输入功能编号: " choice

    case "$choice" in
        1)
            clear
            section_title "Git 版本"
            check_git && git --version
            log "查看 Git 版本"
            pause
            ;;
        2)
            clear
            section_title "当前仓库状态"
            echo "说明："
            echo "modified 表示已修改，untracked 表示未跟踪，clean 表示工作区干净。"
            echo
            ensure_git_repo && git status
            log "查看 Git 状态"
            pause
            ;;
        3)
            ensure_git_repo && git pull
            log "Git pull"
            pause
            ;;
        4)
            clear
            section_title "提交记录"
            ensure_git_repo && git --no-pager log --oneline --graph --decorate -n 20
            log "查看 Git 提交记录"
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
            read -r -p "请输入仓库地址: " repo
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
