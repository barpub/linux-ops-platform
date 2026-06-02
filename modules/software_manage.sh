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
            section_title "已安装软件"
            echo "说明：显示前 100 个已安装软件包。"
            echo
            case "$pm" in
                apt) dpkg -l | head -n 100 ;;
                yum|dnf) rpm -qa | head -n 100 ;;
                *) error "未知包管理器" ;;
            esac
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
