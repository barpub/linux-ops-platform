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

rebase_in_progress() {
    [ -d "$(git rev-parse --git-path rebase-merge 2>/dev/null)" ] || [ -d "$(git rev-parse --git-path rebase-apply 2>/dev/null)" ]
}

continue_rebase_keep_local() {
    local conflicts
    local file
    local ret

    while rebase_in_progress; do
        conflicts=$(git diff --name-only --diff-filter=U)

        if [ -n "$conflicts" ]; then
            echo "将对以下冲突文件保留本地版本："
            echo "$conflicts"
            echo

            while IFS= read -r file; do
                [ -z "$file" ] && continue
                git checkout --theirs -- "$file" 2>/dev/null || git checkout --ours -- "$file" 2>/dev/null || return 1
                git add -- "$file" || return 1
            done <<EOF
$conflicts
EOF
        fi

        GIT_EDITOR=true git rebase --continue
        ret=$?
        if [ "$ret" -ne 0 ]; then
            if [ -z "$(git diff --name-only --diff-filter=U)" ]; then
                return "$ret"
            fi
        fi
    done

    return 0
}

handle_rebase_conflicts() {
    local choice

    if ! rebase_in_progress; then
        return 1
    fi

    warning "当前处于 rebase 冲突状态。"
    echo "冲突文件："
    git diff --name-only --diff-filter=U
    echo
    echo "1. 保留本地版本并继续 rebase（适合用本地项目覆盖 GitHub 初始文件）"
    echo "2. 放弃本次 rebase，回到拉取前状态"
    echo "3. 我手动处理"
    read -r -p "请选择处理方式 [1/2/3]: " choice

    case "$choice" in
        1)
            continue_rebase_keep_local
            return $?
            ;;
        2)
            git rebase --abort
            warning "已放弃本次 rebase。"
            return 1
            ;;
        *)
            echo "请手动处理冲突后执行："
            echo "git add ."
            echo "git rebase --continue"
            echo "git push -u origin master"
            return 1
            ;;
    esac
}

pull_rebase_branch() {
    local remote="$1"
    local branch="$2"
    local confirm
    local stash_created=0
    local stash_name

    ensure_git_repo || return 1

    if ! git diff --quiet || ! git diff --cached --quiet || [ -n "$(git ls-files --others --exclude-standard)" ] || [ -n "$(git ls-files --others --ignored --exclude-standard)" ]; then
        stash_name="ops-platform-auto-stash-$(date '+%Y%m%d%H%M%S')"
        warning "检测到工作区有未提交或未跟踪内容，将先临时保存，避免 pull --rebase 被阻塞。"
        git stash push --all -m "$stash_name" >/dev/null 2>&1
        if [ "$?" -eq 0 ]; then
            stash_created=1
        else
            error "临时保存工作区失败，请先手动处理未提交文件后再重试。"
            return 1
        fi
    fi

    info "执行：git pull --rebase $remote $branch"
    git pull --rebase "$remote" "$branch"
    local ret=$?

    if [ "$ret" -ne 0 ]; then
        error "拉取并变基失败。"
        if rebase_in_progress; then
            handle_rebase_conflicts
            ret=$?
        fi
    fi

    if [ "$ret" -ne 0 ] && ! rebase_in_progress; then
        echo "如果上方提示 unrelated histories，说明本地仓库和远程仓库是分别初始化的。"
        read -r -p "是否使用 --allow-unrelated-histories 重试？[y/N]: " confirm
        if _confirm_yes "$confirm"; then
            git pull --rebase --allow-unrelated-histories "$remote" "$branch"
            ret=$?
            if [ "$ret" -ne 0 ] && rebase_in_progress; then
                handle_rebase_conflicts
                ret=$?
            fi
        fi
    fi

    if [ "$stash_created" -eq 1 ]; then
        if [ "$ret" -eq 0 ]; then
            info "正在恢复 pull 前临时保存的工作区内容。"
            git stash pop >/dev/null 2>&1
            if [ "$?" -ne 0 ]; then
                warning "临时内容恢复时出现冲突或被远程文件覆盖，已保留在 stash 中。"
                echo "可稍后执行：git stash list"
                echo "再按需执行：git stash pop"
            fi
        else
            warning "pull --rebase 未成功，临时保存内容仍保留在 stash 中。"
            echo "可稍后执行：git stash list"
            echo "再按需执行：git stash pop"
        fi
    fi

    if [ "$ret" -ne 0 ]; then
        echo "如果提示冲突，请按下面步骤处理："
        echo "1. 打开冲突文件，手动保留正确内容"
        echo "2. 执行：git add ."
        echo "3. 执行：git rebase --continue"
        echo "4. 完成后重新推送"
    fi

    log "Git pull --rebase: $remote $branch"
    return "$ret"
}

handle_push_failure() {
    local err_file="$1"
    local remote="$2"
    local branch="$3"
    local choice

    if grep -Eqi "fetch first|non-fast-forward|Updates were rejected|failed to push some refs" "$err_file"; then
        warning "推送被拒绝：远程分支包含本地没有的提交。"
        echo "请选择处理方式："
        echo "1. 自动 pull --rebase 后重试推送（保留远程历史）"
        echo "2. 强制覆盖远程分支（用本地当前代码替换远程旧代码）"
        echo "3. 取消"
        read -r -p "请输入选项 [1/2/3]: " choice
        case "$choice" in
            1)
                pull_rebase_branch "$remote" "$branch" || return 1
                return 2
                ;;
            2)
                force_push_branch "$remote" "$branch" 1
                return $?
                ;;
            *)
                warning "已取消推送。"
                return 1
                ;;
        esac
    elif grep -Eqi "does not appear to be a git repository|No such remote|Repository not found" "$err_file"; then
        warning "推送失败：远程仓库未配置、地址错误或仓库不存在。"
        read -r -p "是否现在进入添加/更新远程仓库？[y/N]: " choice
        if _confirm_yes "$choice"; then
            add_or_update_remote
        fi
    elif grep -Eqi "Authentication failed|Invalid username or token|Password authentication is not supported|403|Permission to .* denied" "$err_file"; then
        warning "推送失败：GitHub 认证或权限不足。"
        echo "HTTPS 推送需要使用 Personal Access Token，不能使用 GitHub 登录密码。"
        echo "也可以把远程地址改为 SSH，例如 git@github.com:用户名/仓库名.git。"
        read -r -p "是否现在更新远程仓库 $remote 的地址？[y/N]: " choice
        if _confirm_yes "$choice"; then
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
        handle_push_failure "$tmp_err" "$remote" "$branch"
        case "$?" in
            0)
                ret=0
                ;;
            2)
                info "重新推送：git push -u $remote $branch"
                git push -u "$remote" "$branch"
                ret=$?
                ;;
            *)
                ret=1
                ;;
        esac
    fi
    rm -f "$tmp_err"
    log "Git push: $remote $branch"
    return "$ret"
}

pull_rebase_interactive() {
    local remote
    local branch
    local current_branch

    ensure_git_repo || return 1
    read -r -p "请输入远程名，默认 origin: " remote
    remote=${remote:-origin}
    current_branch=$(git branch --show-current 2>/dev/null)
    read -r -p "请输入分支名，默认当前分支 ${current_branch:-master}: " branch
    branch=${branch:-${current_branch:-master}}
    pull_rebase_branch "$remote" "$branch"
}

force_push_branch() {
    local remote="$1"
    local branch="$2"
    local require_yes="${3:-1}"
    local current_branch
    local confirm
    local backup_branch=""

    ensure_git_repo || return 1

    current_branch=$(git branch --show-current 2>/dev/null)

    if [ -z "$current_branch" ]; then
        backup_branch="backup-before-force-push-$(date '+%Y%m%d%H%M%S')"
        warning "当前处于 detached HEAD，将先保存当前位置到备份分支：$backup_branch"
        git branch "$backup_branch" || return 1
    fi

    if rebase_in_progress; then
        warning "检测到未完成的 rebase，将先执行 git rebase --abort。"
        git rebase --abort || return 1
    fi

    if [ -n "$backup_branch" ]; then
        git switch -C "$branch" "$backup_branch" || return 1
    else
        current_branch=$(git branch --show-current 2>/dev/null)
        if [ "$branch" != "$current_branch" ]; then
            git switch "$branch" 2>/dev/null || git switch -C "$branch" || return 1
        fi
    fi

    if [ "$require_yes" -eq 1 ]; then
        warning "即将执行：git push --force-with-lease $remote $branch"
        read -r -p "确认用本地 $branch 完全覆盖远程 $remote/$branch？请输入 YES 继续: " confirm
        if [ "$confirm" != "YES" ]; then
            warning "已取消强制覆盖。"
            return 1
        fi
    fi

    git push --force-with-lease "$remote" "$branch"
    local ret=$?
    if [ "$ret" -eq 0 ]; then
        success "远程分支已被本地版本覆盖：$remote/$branch"
        log "Git force-with-lease push: $remote $branch"
    else
        error "强制覆盖失败。请检查认证、远程地址或分支保护设置。"
    fi
    return "$ret"
}

force_push_overwrite_remote() {
    local remote
    local branch
    local current_branch
    local confirm

    ensure_git_repo || return 1

    warning "该操作会用本地当前代码覆盖远程分支历史。"
    echo "适用场景：远程仓库是旧代码、初始 README，或你确认远程内容都不要了。"
    echo "不适用场景：远程分支上有别人需要保留的提交。"
    echo

    current_branch=$(git branch --show-current 2>/dev/null)
    if [ -z "$current_branch" ]; then
        read -r -p "请输入要覆盖的本地/远程分支名，默认 master: " branch
        branch=${branch:-master}
    else
        read -r -p "请输入要覆盖的分支名，默认当前分支 $current_branch: " branch
        branch=${branch:-$current_branch}
    fi

    read -r -p "请输入远程名，默认 origin: " remote
    remote=${remote:-origin}

    force_push_branch "$remote" "$branch" 1
}

lazy_commit_push() {
    local repo_dir
    local msg
    local default_msg
    local upload_mode
    local remote
    local branch
    local current_branch

    check_git || return 1
    read -r -p "请输入要上传的 Git 仓库路径，留空表示当前目录: " repo_dir
    repo_dir=${repo_dir:-.}
    repo_dir="${repo_dir/#\~/$HOME}"

    if [ ! -d "$repo_dir" ]; then
        error "目录不存在：$repo_dir"
        return 1
    fi

    (
        cd "$repo_dir" || exit 1

        section_title "懒人提交并推送"
        echo "当前目录：$(pwd)"
        echo
        task_begin "Git 懒人提交并推送"
        task_step 1 5 "检查 Git 仓库"

        ensure_git_repo || exit 1

        task_step 2 5 "检查远程仓库"
        if ! git remote | grep -q .; then
            warning "当前仓库还没有配置远程仓库。"
            add_or_update_remote || exit 1
        fi

        task_step 3 5 "扫描本地变更"
        echo "当前变更："
        git status --short
        echo

        if ! git diff --quiet || [ -n "$(git ls-files --others --exclude-standard)" ]; then
            task_step 4 5 "暂存并提交变更"
            git add . || exit 1
            default_msg="update: $(date '+%Y-%m-%d %H:%M:%S')"
            read -r -p "请输入提交说明，留空使用：$default_msg: " msg
            msg=${msg:-$default_msg}

            if git diff --cached --quiet; then
                warning "没有可提交的暂存内容，跳过提交。"
            else
                git commit -m "$msg" || exit 1
            fi
        else
            warning "没有检测到文件变更，跳过 add/commit。"
        fi

        task_step 5 5 "上传到远程仓库"
        echo
        echo "上传方式："
        echo "1. 普通推送（失败后再选择处理方式）"
        echo "2. 强制覆盖远程（本地代码为准，不再 pull/rebase）"
        read -r -p "请选择上传方式，默认 1: " upload_mode

        if [ "$upload_mode" = "2" ]; then
            read -r -p "请输入远程名，默认 origin: " remote
            remote=${remote:-origin}
            current_branch=$(git branch --show-current 2>/dev/null)
            read -r -p "请输入分支名，默认当前分支 ${current_branch:-master}: " branch
            branch=${branch:-${current_branch:-master}}
            if force_push_branch "$remote" "$branch" 1; then
                task_done "Git 强制覆盖远程完成"
            else
                task_fail "Git 强制覆盖远程失败"
                exit 1
            fi
        else
            if push_with_guidance; then
                task_done "Git 推送完成"
            else
                task_fail "Git 推送失败"
                exit 1
            fi
        fi
    )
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
    echo "13. 拉取并变基"
    echo "14. 懒人提交并推送"
    echo "15. 强制覆盖远程分支"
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
        13)
            clear
            section_title "拉取并变基"
            pull_rebase_interactive
            pause
            ;;
        14)
            clear
            lazy_commit_push
            pause
            ;;
        15)
            clear
            section_title "强制覆盖远程分支"
            force_push_overwrite_remote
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
