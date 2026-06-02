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
            run_or_ask_sudo mkdir -p "$dir" && success "目录创建成功：$dir"
            log "创建目录: $dir"
            pause
            ;;
        4)
            read -p "请输入文件路径: " file
            input_not_empty "$file" || { pause; continue; }
            run_or_ask_sudo touch "$file" && success "文件创建成功：$file"
            log "创建文件: $file"
            pause
            ;;
        5)
            read -p "请输入要删除的路径: " path
            input_not_empty "$path" || { pause; continue; }
            read -p "确认删除 $path ? [y/N]: " yn
            if [[ "$yn" == "y" || "$yn" == "Y" ]]; then
                run_high_risk rm -rf "$path" && success "删除成功：$path"
                log "删除路径: $path"
            else
                warning "已取消"
            fi
            pause
            ;;
        6)
            read -p "源路径: " src
            read -p "目标路径: " dst
            run_or_ask_sudo cp -a "$src" "$dst" && success "复制成功"
            log "复制: $src -> $dst"
            pause
            ;;
        7)
            read -p "源路径: " src
            read -p "目标路径: " dst
            run_or_ask_sudo mv "$src" "$dst" && success "移动/重命名成功"
            log "移动: $src -> $dst"
            pause
            ;;
        8)
            read -p "请输入文件路径: " file
            clear
            section_title "文件内容：$file"
            if [ -f "$file" ]; then
                echo "下面显示文件前 100 行。"
                echo
                run_or_ask_sudo sed -n '1,100p' "$file"
                pause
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
            run_or_ask_sudo find "$dir" -name "*$keyword*"
            log "搜索文件: $dir $keyword"
            pause
            ;;
        10)
            read -p "请输入路径，默认当前目录: " path
            path=${path:-.}
            clear
            section_title "磁盘占用：$path"
            run_or_ask_sudo du -sh "$path"
            echo
            run_or_ask_sudo du -h --max-depth=1 "$path" | sort -hr | head -n 20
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
