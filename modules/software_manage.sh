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

show_menu() {
    clear
    echo "========== 软件管理模块 =========="
    echo "1. 检测包管理器"
    echo "2. 更新软件源"
    echo "3. 安装软件"
    echo "4. 卸载软件"
    echo "5. 查询软件是否安装"
    echo "6. 查看已安装软件"
    echo "0. 返回主菜单"
    echo "================================="
}

paginate_file() {
    local file="$1"
    local title="$2"
    local page_size="${3:-30}"
    local total_lines
    local total_pages
    local page=1
    local start
    local end
    local input

    total_lines=$(wc -l < "$file")
    total_lines=${total_lines//[[:space:]]/}

    if [ "$total_lines" -eq 0 ]; then
        warning "没有可显示的内容。"
        return
    fi

    total_pages=$(((total_lines + page_size - 1) / page_size))

    while true; do
        clear
        section_title "$title"
        echo "共 ${total_lines} 行，第 ${page}/${total_pages} 页，每页 ${page_size} 行。"
        echo

        start=$(((page - 1) * page_size + 1))
        end=$((page * page_size))
        sed -n "${start},${end}p" "$file"

        echo
        read -r -p "回车下一页，p 上一页，q 返回: " input
        case "$input" in
            q|Q) break ;;
            p|P)
                if [ "$page" -gt 1 ]; then
                    page=$((page - 1))
                fi
                ;;
            *)
                if [ "$page" -lt "$total_pages" ]; then
                    page=$((page + 1))
                else
                    warning "已经是最后一页。"
                    read -r -p "按回车返回: " input
                    break
                fi
                ;;
        esac
    done
}

while true
do
    show_menu
    read -p "请输入功能编号: " choice
    pm=$(detect_pkg_manager)

    case "$choice" in
        1)
            clear
            section_title "包管理器检测"
            echo "当前包管理器：$pm"
            echo "说明：apt 常见于 Ubuntu/Debian，yum/dnf 常见于 CentOS/RHEL/Fedora。"
            log "检测包管理器: $pm"
            pause
            ;;
        2)
            clear
            section_title "更新软件源"
            case "$pm" in
                apt) run_or_ask_sudo apt update ;;
                yum) run_or_ask_sudo yum makecache ;;
                dnf) run_or_ask_sudo dnf makecache ;;
                *) error "未知包管理器" ;;
            esac
            log "更新软件源"
            pause
            ;;
        3)
            read -p "请输入软件包名: " pkg
            input_not_empty "$pkg" || { pause; continue; }
            case "$pm" in
                apt) run_or_ask_sudo apt install -y "$pkg" ;;
                yum) run_or_ask_sudo yum install -y "$pkg" ;;
                dnf) run_or_ask_sudo dnf install -y "$pkg" ;;
                *) error "未知包管理器" ;;
            esac
            log "安装软件: $pkg"
            pause
            ;;
        4)
            read -p "请输入软件包名: " pkg
            input_not_empty "$pkg" || { pause; continue; }
            case "$pm" in
                apt) run_high_risk apt remove -y "$pkg" ;;
                yum) run_high_risk yum remove -y "$pkg" ;;
                dnf) run_high_risk dnf remove -y "$pkg" ;;
                *) error "未知包管理器" ;;
            esac
            log "卸载软件: $pkg"
            pause
            ;;
        5)
            read -p "请输入软件包名: " pkg
            clear
            section_title "查询软件"
            if command_exists "$pkg"; then
                success "$pkg 已安装，路径：$(command -v "$pkg")"
            else
                warning "$pkg 未在 PATH 中找到"
            fi
            log "查询软件: $pkg"
            pause
            ;;
        6)
            clear
            tmp_file="$(mktemp)" || { error "无法创建临时文件"; pause; continue; }
            case "$pm" in
                apt) dpkg -l > "$tmp_file" ;;
                yum|dnf) rpm -qa | sort > "$tmp_file" ;;
                *) error "未知包管理器" ;;
            esac
            if [ -s "$tmp_file" ]; then
                paginate_file "$tmp_file" "已安装软件" 30
            fi
            rm -f "$tmp_file"
            log "查看已安装软件"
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
