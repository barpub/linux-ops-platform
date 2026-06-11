#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

show_menu() {
    clear
    echo "========== 文件管理模块 =========="
    echo "1. 查看目录内容"
    echo "2. 创建文件"
    echo "3. 创建目录"
    echo "4. 删除文件或目录"
    echo "5. 复制文件或目录"
    echo "6. 移动或重命名"
    echo "7. 查看文件内容"
    echo "8. 查看文件权限"
    echo "9. 修改文件权限"
    echo "10. 查找文件"
    echo "11. 查看磁盘占用"
    echo "0. 返回主菜单"
    echo "================================="
}

while true
do
    show_menu
    read -r -p "请输入功能编号: " choice

    case "$choice" in
        1)
            read -r -p "请输入目录路径，留空表示当前目录: " path
            [ -z "$path" ] && path="."
            clear
            section_title "目录内容"
            echo "说明：权限、属主、属组、大小、修改时间、文件名会依次显示。"
            echo
            run_or_ask_sudo ls -alh "$path"
            log "查看目录内容: $path"
            pause
            ;;
        2)
            read -r -p "请输入文件路径: " file
            input_not_empty "$file" || { pause; continue; }
            if [ -e "$file" ]; then
                warning "目标已存在：$file"
            else
                run_or_ask_sudo touch "$file" && success "文件创建成功：$file"
                log "创建文件: $file"
            fi
            pause
            ;;
        3)
            read -r -p "请输入目录路径: " dir
            input_not_empty "$dir" || { pause; continue; }
            run_or_ask_sudo mkdir -p "$dir" && success "目录创建成功：$dir"
            log "创建目录: $dir"
            pause
            ;;
        4)
            read -r -p "请输入要删除的文件或目录: " target
            input_not_empty "$target" || { pause; continue; }
            if is_dangerous_path "$target"; then
                error "拒绝删除高风险路径：$target"
                pause
                continue
            fi
            if [ ! -e "$target" ]; then
                error "目标不存在：$target"
                pause
                continue
            fi
            read -r -p "确认删除 $target ? [y/N]: " yn
            if [[ "$yn" == "y" || "$yn" == "Y" ]]; then
                run_high_risk rm -rf -- "$target" && success "删除成功：$target"
                log "删除文件或目录: $target"
            else
                warning "已取消删除"
            fi
            pause
            ;;
        5)
            read -r -p "请输入源路径: " src
            read -r -p "请输入目标路径: " dst
            input_not_empty "$src" || { pause; continue; }
            input_not_empty "$dst" || { pause; continue; }
            if [ ! -e "$src" ]; then
                error "源路径不存在：$src"
            else
                run_or_ask_sudo cp -a -- "$src" "$dst" && success "复制成功"
                log "复制: $src -> $dst"
            fi
            pause
            ;;
        6)
            read -r -p "请输入源路径: " src
            read -r -p "请输入目标路径: " dst
            input_not_empty "$src" || { pause; continue; }
            input_not_empty "$dst" || { pause; continue; }
            if [ ! -e "$src" ]; then
                error "源路径不存在：$src"
            else
                run_or_ask_sudo mv -- "$src" "$dst" && success "移动或重命名成功"
                log "移动或重命名: $src -> $dst"
            fi
            pause
            ;;
        7)
            read -r -p "请输入文件路径: " file
            input_not_empty "$file" || { pause; continue; }
            clear
            section_title "文件内容"
            echo "说明：默认显示文件前 100 行，避免大文件刷屏。"
            echo
            if [ ! -f "$file" ]; then
                error "文件不存在或不是普通文件：$file"
            else
                run_or_ask_sudo sed -n '1,100p' "$file"
                log "查看文件内容: $file"
            fi
            pause
            ;;
        8)
            read -r -p "请输入文件路径: " file
            input_not_empty "$file" || { pause; continue; }
            clear
            section_title "文件权限"
            echo "说明：r 表示读权限，w 表示写权限，x 表示执行权限。"
            echo "前三位是属主权限，中间三位是属组权限，后三位是其他用户权限。"
            echo
            if [ ! -e "$file" ]; then
                error "目标不存在：$file"
            else
                run_or_ask_sudo ls -ld "$file"
                run_or_ask_sudo stat "$file"
                log "查看文件权限: $file"
            fi
            pause
            ;;
        9)
            read -r -p "请输入文件路径: " file
            read -r -p "请输入权限，例如 755: " mode
            input_not_empty "$file" || { pause; continue; }
            input_not_empty "$mode" || { pause; continue; }
            if [ ! -e "$file" ]; then
                error "目标不存在：$file"
            elif ! is_valid_mode "$mode"; then
                error "权限格式错误，只允许 3 或 4 位八进制数字，例如 755 或 0644。"
            else
                run_or_ask_sudo chmod "$mode" "$file" && success "权限修改成功"
                log "修改文件权限: $file -> $mode"
            fi
            pause
            ;;
        10)
            read -r -p "请输入查找目录，留空表示当前目录: " dir
            read -r -p "请输入文件名关键字: " keyword
            [ -z "$dir" ] && dir="."
            input_not_empty "$keyword" || { pause; continue; }
            clear
            section_title "查找文件"
            run_or_ask_sudo find "$dir" -name "*$keyword*"
            log "查找文件: $dir / $keyword"
            pause
            ;;
        11)
            read -r -p "请输入路径，留空表示当前目录: " path
            [ -z "$path" ] && path="."
            clear
            section_title "磁盘占用：$path"
            run_or_ask_sudo du -sh "$path"
            echo
            run_or_ask_sudo du -h --max-depth=1 "$path" 2>/dev/null | sort -hr | head -n 20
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
