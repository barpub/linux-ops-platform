#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$BASE_DIR/common.sh"

DOCKER_USE_SUDO=0

docker_cmd() {
    if [ "$DOCKER_USE_SUDO" -eq 1 ]; then
        sudo docker "$@"
        return $?
    fi

    docker "$@"
    local ret=$?

    if [ "$ret" -eq 0 ]; then
        return 0
    fi

    if [ "$(id -u)" -ne 0 ] && command_exists sudo; then
        warning "Docker 命令执行失败，可能是当前用户没有访问 Docker daemon 的权限。" >&2
        read -r -p "是否本次 Docker 模块操作都使用 sudo？[y/N]: " confirm
        if _confirm_yes "$confirm"; then
            sudo -v || return $ret
            DOCKER_USE_SUDO=1
            sudo docker "$@"
            return $?
        fi
    fi

    return $ret
}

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

is_valid_container_name() {
    [[ "$1" =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]*$ ]]
}

is_valid_port_mapping() {
    [[ "$1" =~ ^[0-9]+:[0-9]+(/[a-zA-Z]+)?$ ]]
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

paginate_table_file() {
    local file="$1"
    local page_size="${2:-20}"
    local total_lines
    local total_rows
    local total_pages
    local page=1
    local offset=0
    local start
    local end
    local input

    total_lines=$(wc -l < "$file")
    total_lines=${total_lines//[[:space:]]/}
    total_rows=$((total_lines - 1))

    if [ "$total_rows" -le "$page_size" ]; then
        cat "$file"
        return 0
    fi

    total_pages=$(((total_rows + page_size - 1) / page_size))

    while [ "$offset" -lt "$total_rows" ]; do
        clear
        section_title "容器列表"
        echo "说明：STATUS 表示容器状态，PORTS 表示端口映射。"
        echo "共 ${total_rows} 个容器，第 ${page}/${total_pages} 页，每页 ${page_size} 条。"
        echo

        sed -n '1p' "$file"
        start=$((2 + offset))
        end=$((start + page_size - 1))
        sed -n "${start},${end}p" "$file"

        if [ "$page" -ge "$total_pages" ]; then
            read -r -p "已到最后一页，按回车返回: " input
            break
        fi

        read -r -p "按回车查看下一页，输入 q 返回: " input
        case "$input" in
            q|Q) return 2 ;;
        esac

        offset=$((offset + page_size))
        page=$((page + 1))
    done
}

show_container_list() {
    local tmp_file
    local ret

    tmp_file="$(mktemp)" || return 1
    docker_cmd ps -a --format 'table {{.ID}}\t{{.Image}}\t{{.Status}}\t{{.Names}}\t{{.Ports}}' > "$tmp_file"
    ret=$?

    if [ "$ret" -ne 0 ]; then
        rm -f "$tmp_file"
        return "$ret"
    fi

    if [ ! -s "$tmp_file" ]; then
        warning "当前没有容器。"
        rm -f "$tmp_file"
        return 2
    fi

    if [ "$(wc -l < "$tmp_file" | tr -d '[:space:]')" -le 1 ]; then
        warning "当前没有容器。"
        rm -f "$tmp_file"
        return 2
    fi

    paginate_table_file "$tmp_file" 20
    rm -f "$tmp_file"
}

show_image_list() {
    local tmp_file
    local ret

    tmp_file="$(mktemp)" || return 1
    docker_cmd images --format 'table {{.Repository}}\t{{.Tag}}\t{{.ID}}\t{{.Size}}\t{{.CreatedSince}}' > "$tmp_file"
    ret=$?

    if [ "$ret" -ne 0 ]; then
        rm -f "$tmp_file"
        return "$ret"
    fi

    if [ ! -s "$tmp_file" ]; then
        warning "当前没有本地镜像。"
        rm -f "$tmp_file"
        return 2
    fi

    if [ "$(wc -l < "$tmp_file" | tr -d '[:space:]')" -le 1 ]; then
        warning "当前没有本地镜像。"
        rm -f "$tmp_file"
        return 2
    fi

    paginate_table_file "$tmp_file" 20
    rm -f "$tmp_file"
}

select_container() {
    local ret

    section_title "容器列表"
    show_container_list
    ret=$?
    if [ "$ret" -eq 2 ]; then
        return 2
    elif [ "$ret" -ne 0 ]; then
        return "$ret"
    fi
    echo
    read -r -p "请输入容器 ID 或名称: " CONTAINER_NAME
    input_not_empty "$CONTAINER_NAME" || return 1
}

select_image() {
    local ret

    section_title "镜像列表"
    show_image_list
    ret=$?
    if [ "$ret" -eq 2 ]; then
        return 2
    elif [ "$ret" -ne 0 ]; then
        return "$ret"
    fi
    echo
}

show_container_status() {
    local name

    select_container || return $?
    name="$CONTAINER_NAME"

    section_title "容器状态详情"
    docker_cmd inspect \
        --format '名称          ：{{.Name}}
运行状态      ：{{.State.Status}}
是否运行      ：{{.State.Running}}
PID           ：{{.State.Pid}}
启动时间      ：{{.State.StartedAt}}
结束时间      ：{{.State.FinishedAt}}
退出码        ：{{.State.ExitCode}}
重启次数      ：{{.RestartCount}}
镜像          ：{{.Config.Image}}
IP 地址       ：{{range .NetworkSettings.Networks}}{{.IPAddress}} {{end}}' \
        "$name"
    echo
    section_title "端口映射"
    docker_cmd port "$name"
}

read_comma_list() {
    local prompt="$1"
    local value

    read -r -p "$prompt" value
    value="${value//,/ }"
    echo "$value"
}

batch_container_action() {
    local action="$1"
    local names
    local name
    local confirm

    names=$(read_comma_list "请输入容器 ID 或名称，多个用逗号分隔: ")
    input_not_empty "$names" || return 1

    if [ "$action" = "rm" ]; then
        read -r -p "确认强制删除这些容器？[y/N]: " confirm
        _confirm_yes "$confirm" || { warning "已取消批量删除。"; return 1; }
    fi

    for name in $names; do
        case "$action" in
            start) docker_cmd start "$name" ;;
            stop) docker_cmd stop "$name" ;;
            restart) docker_cmd restart "$name" ;;
            rm) docker_cmd rm -f "$name" ;;
        esac
    done
}

show_container_stats() {
    section_title "容器资源监控"
    echo "显示当前容器资源使用快照。"
    echo
    docker_cmd stats --no-stream
}

enter_container_shell() {
    local name

    select_container || return $?
    name="$CONTAINER_NAME"
    docker_cmd exec -it "$name" /bin/bash || docker_cmd exec -it "$name" /bin/sh
}

docker_prune_unused() {
    local confirm

    warning "该操作会清理未使用的容器、网络、悬空镜像和构建缓存。"
    read -r -p "确认继续执行 docker system prune？[y/N]: " confirm
    if _confirm_yes "$confirm"; then
        docker_cmd system prune
        log "Docker 清理未使用资源"
    else
        warning "已取消清理。"
    fi
}

lazy_deploy_container() {
    local image
    local suggested_image
    local name
    local ports
    local envs
    local volumes
    local restart_policy
    local cmd
    local item
    local confirm
    local run_args
    local cmd_args

    check_docker || return 1

    section_title "懒人一键部署容器"
    task_begin "Docker 懒人一键部署容器"
    read -r -p "请输入镜像名，例如 nginx:latest: " image
    input_not_empty "$image" || return 1
    if [[ "$image" == ngnix* ]]; then
        suggested_image="nginx${image#ngnix}"
        warning "检测到镜像名可能拼写错误：$image"
        read -r -p "是否改用 $suggested_image？[Y/n]: " confirm
        if [ -z "$confirm" ] || _confirm_yes "$confirm"; then
            image="$suggested_image"
        fi
    fi
    read -r -p "请输入容器名称: " name
    input_not_empty "$name" || return 1
    if ! is_valid_container_name "$name"; then
        error "容器名称格式错误。"
        return 1
    fi

    read -r -p "请输入端口映射，多个用逗号分隔，例如 8080:80,8443:443: " ports
    read -r -p "请输入环境变量，多个用逗号分隔，例如 TZ=Asia/Shanghai,ENV=prod: " envs
    read -r -p "请输入目录挂载，多个用逗号分隔，例如 /host/data:/data: " volumes
    read -r -p "请输入重启策略，默认 unless-stopped，可选 no/always/on-failure/unless-stopped: " restart_policy
    restart_policy=${restart_policy:-unless-stopped}
    read -r -p "请输入启动命令，留空使用镜像默认命令: " cmd

    task_step 1 5 "拉取镜像"
    info "开始拉取镜像：$image"
    if ! docker_cmd pull "$image"; then
        task_fail "镜像拉取失败"
        echo "可能原因："
        echo "1. 镜像名拼写错误，例如 nginx 写成 ngnix"
        echo "2. 当前服务器访问 Docker Hub 超时或被网络限制"
        echo "3. 未配置可用 Docker 镜像源"
        echo "4. 私有镜像未登录或没有权限"
        echo
        echo "建议处理："
        echo "- 确认镜像名，例如 nginx:latest"
        echo "- 先执行：docker pull $image"
        echo "- 如果访问 Docker Hub 超时，请在菜单 12 配置 Docker 镜像源"
        echo
        read -r -p "是否现在配置 Docker 镜像源？[y/N]: " confirm
        if _confirm_yes "$confirm"; then
            configure_docker_registry
            read -r -p "是否重新拉取镜像并继续部署？[y/N]: " confirm
            if _confirm_yes "$confirm"; then
                task_step 1 5 "重新拉取镜像"
                docker_cmd pull "$image" || { task_fail "镜像重新拉取失败"; return 1; }
            else
                return 1
            fi
        else
            read -r -p "是否立即重试拉取镜像？[y/N]: " confirm
            if _confirm_yes "$confirm"; then
                task_step 1 5 "重新拉取镜像"
                docker_cmd pull "$image" || { task_fail "镜像重新拉取失败"; return 1; }
            else
                return 1
            fi
        fi
    fi

    task_step 2 5 "检查同名容器"
    if docker_cmd inspect "$name" >/dev/null 2>&1; then
        warning "容器已存在：$name"
        read -r -p "是否停止并删除旧容器后重新部署？[y/N]: " confirm
        if _confirm_yes "$confirm"; then
            docker_cmd rm -f "$name" || return 1
        else
            warning "已取消部署。"
            return 1
        fi
    fi

    task_step 3 5 "生成 docker run 参数"
    run_args=(run -d --name "$name" --restart "$restart_policy")

    for item in ${ports//,/ }; do
        [ -z "$item" ] && continue
        if ! is_valid_port_mapping "$item"; then
            error "端口映射格式错误：$item"
            return 1
        fi
        run_args+=(-p "$item")
    done

    for item in ${envs//,/ }; do
        [ -z "$item" ] && continue
        run_args+=(-e "$item")
    done

    for item in ${volumes//,/ }; do
        [ -z "$item" ] && continue
        run_args+=(-v "$item")
    done

    run_args+=("$image")

    task_step 4 5 "启动容器"
    if [ -n "$cmd" ]; then
        read -r -a cmd_args <<< "$cmd"
        if ! docker_cmd "${run_args[@]}" "${cmd_args[@]}"; then
            task_fail "容器启动失败"
            return 1
        fi
    else
        if ! docker_cmd "${run_args[@]}"; then
            task_fail "容器启动失败"
            return 1
        fi
    fi

    task_step 5 5 "查看容器状态和最近日志"
    success "容器部署完成：$name"
    echo
    docker_cmd ps --filter "name=^/${name}$"
    echo
    section_title "最近日志"
    docker_cmd logs --tail 30 "$name"
    task_done "Docker 容器部署完成：$name"
    log "Docker 懒人部署容器: $name ($image)"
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
    echo "8. 查看容器状态"
    echo "9. 删除容器"
    echo "10. 查看容器日志"
    echo "11. 查看 Docker 磁盘占用"
    echo "12. 配置 Docker 镜像源"
    echo "13. 重启容器"
    echo "14. 进入容器 Shell"
    echo "15. 容器资源监控"
    echo "16. 批量启动容器"
    echo "17. 批量停止容器"
    echo "18. 批量删除容器"
    echo "19. 懒人一键部署容器"
    echo "20. 清理未使用资源"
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
            check_docker && docker_cmd version
            log "查看 Docker 版本"
            pause
            ;;
        2)
            clear
            section_title "容器列表"
            check_docker && show_container_list
            log "查看容器列表"
            pause
            ;;
        3)
            clear
            section_title "镜像列表"
            check_docker && show_image_list
            log "查看镜像列表"
            pause
            ;;
        4)
            check_docker || { pause; continue; }
            read -r -p "请输入镜像名，例如 nginx:latest: " image
            input_not_empty "$image" || { pause; continue; }
            docker_cmd pull "$image"
            log "拉取 Docker 镜像: $image"
            pause
            ;;
        5)
            clear
            check_docker || { pause; continue; }
            select_image || { pause; continue; }
            read -r -p "请输入镜像名，例如 nginx:latest: " image
            input_not_empty "$image" || { pause; continue; }
            read -r -p "请输入容器名称: " name
            input_not_empty "$name" || { pause; continue; }
            if ! is_valid_container_name "$name"; then
                error "容器名称格式错误，只允许字母、数字、点、下划线和短横线，且必须以字母或数字开头。"
                pause
                continue
            fi
            read -r -p "请输入端口映射，留空则不映射，例如 8080:80: " ports
            if [ -n "$ports" ] && ! is_valid_port_mapping "$ports"; then
                error "端口映射格式错误，请使用类似 8080:80 或 8443:443/tcp 的格式。"
                pause
                continue
            fi
            read -r -p "请输入启动命令，留空使用镜像默认命令: " cmd
            run_args=(run -d --name "$name")
            [ -n "$ports" ] && run_args+=(-p "$ports")
            run_args+=("$image")
            if [ -n "$cmd" ]; then
                read -r -a cmd_args <<< "$cmd"
                docker_cmd "${run_args[@]}" "${cmd_args[@]}"
            else
                docker_cmd "${run_args[@]}"
            fi
            log "创建并运行 Docker 容器: $name ($image)"
            pause
            ;;
        6)
            clear
            check_docker || { pause; continue; }
            select_container || { pause; continue; }
            name="$CONTAINER_NAME"
            docker_cmd start "$name"
            log "启动容器: $name"
            pause
            ;;
        7)
            clear
            check_docker || { pause; continue; }
            select_container || { pause; continue; }
            name="$CONTAINER_NAME"
            docker_cmd stop "$name"
            log "停止容器: $name"
            pause
            ;;
        8)
            clear
            check_docker || { pause; continue; }
            show_container_status
            log "查看容器状态"
            pause
            ;;
        9)
            clear
            check_docker || { pause; continue; }
            select_container || { pause; continue; }
            name="$CONTAINER_NAME"
            read -p "确认删除容器 $name ? [y/N]: " yn
            if [[ "$yn" == "y" || "$yn" == "Y" ]]; then
                docker_cmd rm "$name"
                log "删除容器: $name"
            fi
            pause
            ;;
        10)
            clear
            check_docker || { pause; continue; }
            select_container || { pause; continue; }
            name="$CONTAINER_NAME"
            docker_cmd logs --tail 100 "$name"
            log "查看容器日志: $name"
            pause
            ;;
        11)
            clear
            section_title "Docker 磁盘占用"
            check_docker && docker_cmd system df
            log "查看 Docker 磁盘占用"
            pause
            ;;
        12)
            clear
            section_title "配置 Docker 镜像源"
            check_docker || { pause; continue; }
            configure_docker_registry
            log "配置 Docker 镜像源"
            pause
            ;;
        13)
            clear
            check_docker || { pause; continue; }
            select_container || { pause; continue; }
            name="$CONTAINER_NAME"
            docker_cmd restart "$name"
            log "重启容器: $name"
            pause
            ;;
        14)
            clear
            check_docker || { pause; continue; }
            enter_container_shell
            log "进入容器 Shell"
            pause
            ;;
        15)
            clear
            check_docker || { pause; continue; }
            show_container_stats
            log "查看容器资源监控"
            pause
            ;;
        16)
            clear
            check_docker || { pause; continue; }
            batch_container_action start
            log "批量启动容器"
            pause
            ;;
        17)
            clear
            check_docker || { pause; continue; }
            batch_container_action stop
            log "批量停止容器"
            pause
            ;;
        18)
            clear
            check_docker || { pause; continue; }
            batch_container_action rm
            log "批量删除容器"
            pause
            ;;
        19)
            clear
            lazy_deploy_container
            pause
            ;;
        20)
            clear
            check_docker || { pause; continue; }
            docker_prune_unused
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
