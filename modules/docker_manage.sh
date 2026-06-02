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

install_docker_if_needed() {
    local pm

    if command_exists docker; then
        return 0
    fi

    warning "未检测到 Docker。"
    read -r -p "是否现在尝试自动安装 Docker？[y/N]: " confirm
    if ! _confirm_yes "$confirm"; then
        warning "已取消安装 Docker。"
        return 1
    fi

    pm=$(detect_pkg_manager)
    case "$pm" in
        apt) run_or_ask_sudo apt install -y docker.io ;;
        yum) run_or_ask_sudo yum install -y docker ;;
        dnf) run_or_ask_sudo dnf install -y docker ;;
        *) error "未检测到支持的包管理器，无法自动安装 Docker。"; return 1 ;;
    esac

    if command_exists docker; then
        success "Docker 安装完成。"
        if command_exists systemctl; then
            run_or_ask_sudo systemctl enable --now docker
        fi
        return 0
    fi

    error "Docker 安装后仍不可用，请检查软件源或手动安装。"
    return 1
}

check_docker() {
    install_docker_if_needed
}

show_menu() {
    clear
    echo "========== Docker 管理模块 =========="
    echo "1. 查看 Docker 版本"
    echo "2. 查看容器列表"
    echo "3. 查看镜像列表"
    echo "4. 启动容器"
    echo "5. 停止容器"
    echo "6. 删除容器"
    echo "7. 查看容器日志"
    echo "8. 查看 Docker 磁盘占用"
    echo "0. 返回主菜单"
    echo "===================================="
}

while true
do
    show_menu
    read -p "请输入功能编号: " choice

    case "$choice" in
        1)
            clear
            section_title "Docker 版本"
            check_docker && run_or_ask_sudo docker version
            log "查看 Docker 版本"
            pause
            ;;
        2)
            clear
            section_title "容器列表"
            echo "说明：STATUS 表示容器状态，PORTS 表示端口映射。"
            echo
            check_docker && run_or_ask_sudo docker ps -a
            log "查看容器列表"
            pause
            ;;
        3)
            clear
            section_title "镜像列表"
            check_docker && run_or_ask_sudo docker images
            log "查看镜像列表"
            pause
            ;;
        4)
            check_docker || { pause; continue; }
            read -p "请输入容器 ID 或名称: " name
            run_or_ask_sudo docker start "$name"
            log "启动容器: $name"
            pause
            ;;
        5)
            check_docker || { pause; continue; }
            read -p "请输入容器 ID 或名称: " name
            run_or_ask_sudo docker stop "$name"
            log "停止容器: $name"
            pause
            ;;
        6)
            check_docker || { pause; continue; }
            read -p "请输入容器 ID 或名称: " name
            read -p "确认删除容器 $name ? [y/N]: " yn
            if [[ "$yn" == "y" || "$yn" == "Y" ]]; then
                run_high_risk docker rm "$name"
                log "删除容器: $name"
            fi
            pause
            ;;
        7)
            check_docker || { pause; continue; }
            read -p "请输入容器 ID 或名称: " name
            run_or_ask_sudo docker logs --tail 100 "$name"
            log "查看容器日志: $name"
            pause
            ;;
        8)
            clear
            section_title "Docker 磁盘占用"
            check_docker && run_or_ask_sudo docker system df
            log "查看 Docker 磁盘占用"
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
