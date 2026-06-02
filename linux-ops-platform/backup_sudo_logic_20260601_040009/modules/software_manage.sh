#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

detect_pkg() {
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
    echo "5. 查询软件"
    echo "6. 查看已安装软件"
    echo "0. 返回主菜单"
    echo "================================="
}

while true
do
    show_menu
    read -p "请输入功能编号: " choice
    pkg=$(detect_pkg)

    case "$choice" in
        1)
            clear
            echo "当前包管理器：$pkg"
            log "检测包管理器: $pkg"
            pause
            ;;
        2)
            require_root || { pause; continue; }
            case "$pkg" in
                apt) apt update ;;
                yum) yum makecache ;;
                dnf) dnf makecache ;;
                *) error "未知包管理器" ;;
            esac
            log "更新软件源"
            pause
            ;;
        3)
            require_root || { pause; continue; }
            read -p "请输入软件包名: " name
            case "$pkg" in
                apt) apt install -y "$name" ;;
                yum) yum install -y "$name" ;;
                dnf) dnf install -y "$name" ;;
                *) error "未知包管理器" ;;
            esac
            log "安装软件: $name"
            pause
            ;;
        4)
            require_root || { pause; continue; }
            read -p "请输入软件包名: " name
            case "$pkg" in
                apt) apt remove -y "$name" ;;
                yum) yum remove -y "$name" ;;
                dnf) dnf remove -y "$name" ;;
                *) error "未知包管理器" ;;
            esac
            log "卸载软件: $name"
            pause
            ;;
        5)
            read -p "请输入软件包名: " name
            case "$pkg" in
                apt) apt-cache policy "$name" ;;
                yum) yum info "$name" ;;
                dnf) dnf info "$name" ;;
                *) error "未知包管理器" ;;
            esac
            log "查询软件: $name"
            pause
            ;;
        6)
            clear
            case "$pkg" in
                apt) dpkg -l | less ;;
                yum|dnf) rpm -qa | less ;;
                *) error "未知包管理器"; pause ;;
            esac
            log "查看已安装软件"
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
