# LaunchMate

[English](README.md) | 简体中文

LaunchMate 是一个小型 macOS CLI，用于创建和管理当前用户的 `launchd` 定时任务与登录启动任务。

## 功能

- 按 `15m`、`1h`、`1d` 等固定周期运行命令。
- 在用户 LaunchAgent 加载时运行命令，包括用户登录时。
- 列出、手动运行、启用、禁用和删除 LaunchMate 管理的任务。
- 拒绝管理未登记、已被修改或经过符号链接的任务定义。

LaunchMate 只管理当前用户的 LaunchAgent，不创建系统 LaunchDaemon，也不需要 root 权限。

## 环境要求

- macOS 13 或更高版本
- 从源码构建时需要 Swift 6.2 toolchain

## 一键安装

使用 mise：

```sh
mise use -g github:SSBun/launchmate@0.1.0
```

或者在项目根目录运行：

```sh
./install.sh
```

脚本会构建 Release 二进制、安装到 `~/.local/bin/launchmate`，并验证安装结果。如需使用其他目录：

```sh
LAUNCHMATE_INSTALL_DIR="$HOME/bin" ./install.sh
```

## 构建

```sh
swift build -c release
export PATH="$PWD/.build/release:$PATH"
launchmate --help
```

该 `PATH` 修改只作用于当前 shell session，之后可以直接运行下方命令。

## 使用方法

创建每小时运行一次的定时任务：

```sh
launchmate timer add speedtest-report --every 1h -- /path/to/report-speedtest
```

周期支持 `s`、`m`、`h`、`d` 后缀。

创建登录启动任务：

```sh
launchmate startup add my-service -- /path/to/program --serve
```

`startup add` 会立即 bootstrap 该 LaunchAgent。由于任务使用 `RunAtLoad`，命令可能在添加时运行，也会在后续登录加载时运行。

管理任务：

```sh
launchmate list
launchmate run speedtest-report
launchmate disable speedtest-report
launchmate enable speedtest-report
launchmate remove speedtest-report
```

任务名只能包含字母、数字、连字符和下划线。

## 存储与安全边界

LaunchMate 将任务定义写入：

```text
~/Library/LaunchAgents/dev.launchmate.<name>.plist
```

管理权元数据记录在：

```text
~/Library/Application Support/LaunchMate/managed-tasks.json
```

生命周期命令要求记录的 label、路径、plist label、文件类型和内容哈希全部匹配。在 LaunchMate 外部修改过的任务会变成 CLI 只读对象。

## 退出码

| 退出码 | 含义 |
| ---: | --- |
| `0` | 成功 |
| `2` | 命令或输入无效 |
| `4` | 安全检查拒绝操作 |
| `5` | `launchctl`、文件系统或 manifest 操作失败 |

## 开发验证

```sh
swift test
```

变更记录见 [CHANGELOG.md](CHANGELOG.md)。当前版本为 `0.1.0`。

## 许可证

LaunchMate 使用 [MIT License](LICENSE) 发布。
