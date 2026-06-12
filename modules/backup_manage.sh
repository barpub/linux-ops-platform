#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

BACKUP_DIR="$BASE_DIR/backups"

ensure_backup_dir() {
    mkdir -p "$BACKUP_DIR" || {
        error "无法创建备份目录：$BACKUP_DIR"
        return 1
    }
    return 0
}

backup_timestamp() {
    date '+%Y%m%d%H%M%S'
}

list_backup_files() {
    find "$BACKUP_DIR" -maxdepth 1 -type f -name '*.tar.gz' 2>/dev/null | sort
}

select_backup_file() {
    local files=()
    local file
    local idx

    while IFS= read -r file; do
        [ -n "$file" ] && files+=("$file")
    done < <(list_backup_files)

    if [ "${#files[@]}" -eq 0 ]; then
        warning "当前没有任何备份文件。" >&2
        return 1
    fi

    echo "可用备份列表：" >&2
    for idx in "${!files[@]}"; do
        printf "%3s) %s\n" "$((idx + 1))" "$(basename "${files[$idx]}")" >&2
    done

    read -r -p "请输入备份编号: " idx
    if ! is_positive_integer "$idx" || [ "$idx" -gt "${#files[@]}" ]; then
        error "编号无效。" >&2
        return 1
    fi

    echo "${files[$((idx - 1))]}"
    return 0
}

create_backup() {
    local src="$1"
    local label="$2"
    local archive

    if [ ! -e "$src" ]; then
        error "源路径不存在：$src"
        return 1
    fi

    ensure_backup_dir || return 1
    archive="$BACKUP_DIR/${label}_$(backup_timestamp).tar.gz"

    if run_or_ask_sudo tar -czf "$archive" -C "$(dirname "$src")" "$(basename "$src")"; then
        success "备份完成：$archive"
        log "创建备份: $src -> $archive"
        return 0
    fi

    error "备份失败：$src"
    rm -f "$archive"
    return 1
}

backup_path_flow() {
    local src
    local label

    section_title "备份指定文件或目录"
    read -r -p "请输入要备份的文件或目录路径: " src
    input_not_empty "$src" || return 1

    label="$(basename "${src%/}")"
    [ -z "$label" ] && label="backup"
    label="${label// /_}"

    create_backup "$src" "$label"
}

lazy_backup_flow() {
    local targets=("/etc" "/home" "/var/spool/cron")
    local total="${#targets[@]}"
    local idx=0
    local target
    local label

    section_title "懒人一键备份常用配置"
    task_begin "一键备份系统常用目录"

    for target in "${targets[@]}"; do
        idx=$((idx + 1))
        label="$(basename "$target")"
        if [ ! -e "$target" ]; then
            task_step "$idx" "$total" "跳过不存在的目录：$target"
            continue
        fi
        task_step "$idx" "$total" "备份 $target"
        create_backup "$target" "$label" || warning "跳过失败项：$target"
    done

    task_done "常用目录备份流程结束"
}

show_backup_list() {
    local file
    local count=0

    section_title "已有备份列表"
    ensure_backup_dir || return 1

    while IFS= read -r file; do
        [ -z "$file" ] && continue
        count=$((count + 1))
        printf "%3s) %-40s %s\n" "$count" "$(basename "$file")" "$(du -h "$file" | cut -f1)"
    done < <(list_backup_files)

    [ "$count" -eq 0 ] && warning "当前没有任何备份文件。"
    log "查看备份列表"
}

restore_backup_flow() {
    local archive
    local dest

    section_title "恢复备份"
    archive="$(select_backup_file)" || return 1

    echo "说明：恢复会把备份内容解压到目标目录，可能覆盖同名文件。"
    read -r -p "请输入恢复到的目标目录（默认 /）: " dest
    dest="${dest:-/}"

    if is_dangerous_path "$dest" && [ "$dest" != "/" ]; then
        warning "目标目录属于敏感路径：$dest"
    fi

    task_begin "恢复备份：$(basename "$archive")"
    task_step 1 2 "解压备份到 $dest"
    if run_root_high_risk tar -xzf "$archive" -C "$dest"; then
        task_step 2 2 "恢复完成"
        task_done "已恢复到 $dest"
        log "恢复备份: $archive -> $dest"
        return 0
    fi

    task_fail "恢复失败"
    return 1
}

delete_backup_flow() {
    local archive
    local confirm

    section_title "删除备份"
    archive="$(select_backup_file)" || return 1

    read -r -p "确认删除 $(basename "$archive")？[y/N]: " confirm
    if _confirm_yes "$confirm"; then
        rm -f "$archive" && success "已删除：$(basename "$archive")"
        log "删除备份: $archive"
    else
        warning "已取消删除。"
    fi
}

show_menu() {
    clear
    echo "========== 备份与恢复模块 =========="
    echo "1. 备份指定文件或目录"
    echo "2. 懒人一键备份常用配置"
    echo "3. 查看已有备份"
    echo "4. 恢复备份"
    echo "5. 删除备份"
    echo "0. 返回主菜单"
    echo "=================================="
}

while true
do
    show_menu
    read -p "请输入功能编号: " choice

    case "$choice" in
        1) clear; backup_path_flow; pause ;;
        2) clear; lazy_backup_flow; pause ;;
        3) clear; show_backup_list; pause ;;
        4) clear; restore_backup_flow; pause ;;
        5) clear; delete_backup_flow; pause ;;
        0) exit 0 ;;
        *) error "输入错误，请重新选择！"; pause ;;
    esac
done
