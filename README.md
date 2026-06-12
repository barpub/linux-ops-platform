# Linux 运维管理平台

一个基于 Bash 的 Linux 运维管理菜单工具，面向基础服务器巡检、用户管理、文件管理、进程管理、网络排查、软件包管理、定时任务、安全检查、Docker 和 Git 常用操作。

## 运行环境

- Linux 系统
- Bash
- 常用系统命令：`ps`、`top`、`df`、`free`、`ip` 或 `ifconfig`、`ss` 或 `netstat`
- 可选命令：`sudo`、`journalctl`、`dig`、`nslookup`、`curl`、`wget`、`docker`、`git`

## 启动方式

```bash
bash ops_platform.sh
```

## 目录结构

```text
.
├── ops_platform.sh                 # 主入口
├── common.sh                       # 公共函数、日志、sudo 和高风险确认逻辑
├── deploy_linux_ops_platform.sh    # 复制式部署脚本
├── modules/                        # 功能模块
└── logs/                           # 运行日志目录
```

## 功能模块

- 系统信息与监控：项目、用户、系统、CPU/内存/磁盘、进程、网络、系统日志
- 用户管理：查看、添加、删除用户，修改密码，创建用户组，加入用户组
- 文件管理：查看、创建、删除、复制、移动、权限修改、查找、磁盘占用
- 进程管理：查看、排序、搜索、终止进程、状态快照、CPU/内存色块可视化面板
- 网络管理：IP、路由、监听端口、Ping、DNS、连接、下载测试
- 软件管理：检测包管理器、更新源、安装、卸载、查询、列出软件
- 定时任务管理：查看、编辑、删除、查看系统 cron 和服务状态
- 安全管理：登录记录、开放端口、防火墙、sudo 用户、SSH 配置
- Docker 管理：安装检测、镜像、容器、日志、清理、镜像源配置
- Git 管理：安装检测、仓库状态、提交、分支、远程、拉取推送

## 风险说明

以下操作会要求二次确认，部分还会提示 sudo：

- 删除文件或目录
- 修改文件权限
- 删除用户或用户家目录
- 杀死进程
- 卸载软件
- 删除定时任务
- Docker 删除容器、镜像、数据清理

日志默认写入 `logs/ops.log`。

## 界面显示

脚本使用 ANSI 颜色显示菜单、状态、标题和资源占用色块：

- 绿色：状态正常或占用较低
- 黄色：需要关注
- 红色：高风险操作或资源占用较高
- 蓝色/青色/紫色：用于模块分组和重点入口

## 部署

复制当前项目到指定目录：

```bash
bash deploy_linux_ops_platform.sh /opt/linux-ops-platform
```

不传参数时，默认部署到当前目录下的 `dist/linux-ops-platform`，避免在源码目录里再次生成同名嵌套项目。

## 校验

建议在 Linux 或 Git Bash 环境执行：

```bash
bash -n ops_platform.sh
bash -n common.sh
bash -n modules/*.sh
bash -n deploy_linux_ops_platform.sh
```

如果安装了 ShellCheck，建议继续执行：

```bash
shellcheck ops_platform.sh common.sh modules/*.sh deploy_linux_ops_platform.sh
```

## 任务中心

主菜单 `11. 任务中心` 可查看懒人模式、Docker 部署、Git 推送等任务的执行记录。任务记录默认写入 `logs/task.log`，运行日志默认写入 `logs/ops.log`。
