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

configure_docker_registry() {
    local mirror
    local tmp_file

    read -r -p "请输入镜像源地址，例如 https://docker.1ms.run: " mirror
    input_not_empty "$mirror" || return 1

    tmp_file="$(mktemp)" || return 1
    cat > "$tmp_file" <<EOF
{
  "registry-mirrors": ["$mirror"]
}
EOF

    run_or_ask_sudo mkdir -p /etc/docker &&
    run_or_ask_sudo cp "$tmp_file" /etc/docker/daemon.json &&
    rm -f "$tmp_file" &&
    success "Docker 镜像源已写入 /etc/docker/daemon.json"

    if command_exists systemctl; then
        run_or_ask_sudo systemctl restart docker
    else
        run_or_ask_sudo service docker restart
    fi
}

show_menu() {
    clear
    echo "========== Docker 管理模块 =========="
    echo "1. 查看 Docker 版本"
    echo "2. 查看容器列表"
    echo "3. 查看镜像列表"
    echo "4. 拉取镜像"
    echo "5. 创建并运行容器"
    echo "6. 启动容器"
    echo "7. 停止容器"
    echo "8. 删除容器"
    echo "9. 查看容器日志"
    echo "10. 查看 Docker 磁盘占用"
    echo "11. 配置 Docker 镜像源"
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
            read -r -p "请输入镜像名，例如 nginx:latest: " image
            input_not_empty "$image" || { pause; continue; }
            run_or_ask_sudo docker pull "$image"
            log "拉取 Docker 镜像: $image"
            pause
            ;;
        5)
            check_docker || { pause; continue; }
            read -r -p "请输入镜像名，例如 nginx:latest: " image
            input_not_empty "$image" || { pause; continue; }
            read -r -p "请输入容器名称: " name
            input_not_empty "$name" || { pause; continue; }
            read -r -p "请输入端口映射，留空则不映射，例如 8080:80: " ports
            read -r -p "请输入启动命令，留空使用镜像默认命令: " cmd
            if [ -n "$ports" ] && [ -n "$cmd" ]; then
                run_or_ask_sudo docker run -d --name "$name" -p "$ports" "$image" $cmd
            elif [ -n "$ports" ]; then
                run_or_ask_sudo docker run -d --name "$name" -p "$ports" "$image"
            elif [ -n "$cmd" ]; then
                run_or_ask_sudo docker run -d --name "$name" "$image" $cmd
            else
                run_or_ask_sudo docker run -d --name "$name" "$image"
            fi
            log "创建并运行 Docker 容器: $name ($image)"
            pause
            ;;
        6)
            check_docker || { pause; continue; }
            read -p "请输入容器 ID 或名称: " name
            run_or_ask_sudo docker start "$name"
            log "启动容器: $name"
            pause
            ;;
        7)
            check_docker || { pause; continue; }
            read -p "请输入容器 ID 或名称: " name
            run_or_ask_sudo docker stop "$name"
            log "停止容器: $name"
            pause
            ;;
        8)
            check_docker || { pause; continue; }
            read -p "请输入容器 ID 或名称: " name
            read -p "确认删除容器 $name ? [y/N]: " yn
            if [[ "$yn" == "y" || "$yn" == "Y" ]]; then
                run_high_risk docker rm "$name"
                log "删除容器: $name"
            fi
            pause
            ;;
        9)
            check_docker || { pause; continue; }
            read -p "请输入容器 ID 或名称: " name
            run_or_ask_sudo docker logs --tail 100 "$name"
            log "查看容器日志: $name"
            pause
            ;;
        10)
            clear
            section_title "Docker 磁盘占用"
            check_docker && run_or_ask_sudo docker system df
            log "查看 Docker 磁盘占用"
            pause
            ;;
        11)
            clear
            section_title "配置 Docker 镜像源"
            check_docker || { pause; continue; }
            configure_docker_registry
            log "配置 Docker 镜像源"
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
