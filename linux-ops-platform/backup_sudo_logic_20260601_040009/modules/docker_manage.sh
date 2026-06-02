#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

check_docker() {
    if ! command_exists docker; then
        error "未安装 docker"
        return 1
    fi
    return 0
}

show_menu() {
    clear
    echo "========== Docker 管理模块 =========="
    echo "1. 查看 Docker 版本"
    echo "2. 查看容器列表"
    echo "3. 查看镜像列表"
    echo "4. 启动容器"
    echo "5. 停止容器"
    echo "6. 重启容器"
    echo "7. 查看容器日志"
    echo "8. 删除容器"
    echo "9. 删除镜像"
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
            check_docker && docker version
            log "查看 Docker 版本"
            pause
            ;;
        2)
            clear
            check_docker && docker ps -a
            log "查看 Docker 容器"
            pause
            ;;
        3)
            clear
            check_docker && docker images
            log "查看 Docker 镜像"
            pause
            ;;
        4)
            check_docker || { pause; continue; }
            read -p "请输入容器名或 ID: " name
            docker start "$name"
            log "启动容器: $name"
            pause
            ;;
        5)
            check_docker || { pause; continue; }
            read -p "请输入容器名或 ID: " name
            docker stop "$name"
            log "停止容器: $name"
            pause
            ;;
        6)
            check_docker || { pause; continue; }
            read -p "请输入容器名或 ID: " name
            docker restart "$name"
            log "重启容器: $name"
            pause
            ;;
        7)
            check_docker || { pause; continue; }
            read -p "请输入容器名或 ID: " name
            docker logs --tail=100 "$name"
            log "查看容器日志: $name"
            pause
            ;;
        8)
            check_docker || { pause; continue; }
            read -p "请输入容器名或 ID: " name
            docker rm "$name"
            log "删除容器: $name"
            pause
            ;;
        9)
            check_docker || { pause; continue; }
            read -p "请输入镜像名或 ID: " name
            docker rmi "$name"
            log "删除镜像: $name"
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
