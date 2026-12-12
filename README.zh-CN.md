```text
  _  __ _     ______
 | |/ /| |   |__  /
 | ' / | |      / /
 | . \ | |___  / /__
 |_|\_\|_____|/_____|
```

# klozon-releases

[English](README.md) | **简体中文**

Klozon `klz` CLI 的官方发布仓库，承载**预编译二进制、校验和、安装脚本与精选 Starter 清单**。

## 精选 Starter 清单

仓库根目录的 `starters.json` 是 `klz init`、`klz starter list` 和
`npm create @klozon/site` 默认读取的精选清单。请从源码仓库复制经过验证的
`klozon-starter/registry/starters.json`，并在更新版本或 integrity 前先发布对应的
npm Starter 包。清单只保存精选项；`Other` 由客户端自行提供。

在 `@klozon/starter-corporate-standard` 以精选版本发布到 npm 之前，运行时条目改为
锁定 `klozon-ai/klozon-starter/artifacts/corporate-standard-<version>.tgz` 这个经过
校验的 tarball。两个通道提供完全相同的字节，因此切换 `source` 时版本与 `integrity`
都不需要改动。只有 `npm view @klozon/starter-corporate-standard@<version> version`
能返回该版本后，才把 `source` 切回 npm 标识符：`klz init` 会先解析 npm 元数据再下载，
提前切换会以 404 失败，而不是给出明确的摘要错误。

## 安装 klz CLI

### macOS / Linux

```bash
# 标准一行安装（自动获取最新版本）
curl -fsSL https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.sh | sh

# 国内镜像加速安装
curl -fsSL https://ghfast.top/https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.sh | sh
```

### Windows (PowerShell)

```powershell
# 标准一行安装（自动获取最新版本）
irm https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.ps1 | iex

# 国内镜像加速安装
irm https://ghfast.top/https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.ps1 | iex

# 指定版本或安装目录
$env:KLZ_VERSION="v0.0.2"; $env:KLZ_INSTALL_DIR="D:\klz"; irm https://ghfast.top/https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.ps1 | iex
```

安装脚本会自动探测操作系统与 CPU 架构，从 [Releases](../../releases) 下载对应平台的二进制并用 `checksums.txt` 做 SHA-256 校验，校验通过后安装到 PATH 目录：

| 平台 | 支持架构 | 默认安装位置 |
| --- | --- | --- |
| macOS | amd64 (Intel) / arm64 (Apple Silicon) | `/usr/local/bin`（不可写时降级 `~/.local/bin`） |
| Linux | amd64 / arm64 | `/usr/local/bin`（不可写时降级 `~/.local/bin`） |
| Windows | amd64 / arm64 | `%LOCALAPPDATA%\Programs\klz`（自动写入用户 PATH） |

### 常用选项

```bash
# 标准一行安装（自动获取最新版本）
curl -fsSL https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.sh | sh

# 国内镜像加速安装
curl -fsSL https://ghfast.top/https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.sh | sh

# 指定版本或安装目录
curl -fsSL https://ghfast.top/https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.sh | sh -s -- --version v0.0.2 --dir ~/.local/bin
```

### 环境变量

| 变量 | 说明 |
| --- | --- |
| `KLZ_VERSION` | 指定安装版本（等价 `--version`） |
| `KLZ_INSTALL_DIR` | 指定安装目录（等价 `--dir`） |
| `KLZ_RELEASE_REPO` | 覆盖 releases 仓库（默认 `klozon-ai/klozon-releases`，用于 fork/私有镜像） |
| `KLZ_GITHUB_PROXY` | GitHub 镜像前缀，逗号分隔（默认内置 `ghfast.top`、`gh-proxy.com` 回退） |

## 升级

已安装的 `klz` 内置自更新命令，与安装脚本使用同一套资产命名、SHA-256 校验与镜像回退，无需重跑脚本：

```bash
klz upgrade            # 升级到最新版
klz upgrade --check    # 仅检查是否有新版本
klz upgrade --tag v0.0.2   # 升级/回滚到指定版本
```

## 手动下载

每个 Release 提供以下资产（`{os}` ∈ `linux/darwin/windows`，`{arch}` ∈ `amd64/arm64`）：

- `klz-{os}-{arch}[.exe]`：可直接执行的裸二进制
- `klz-{os}-{arch}-{tag}.tar.gz` / `.zip`：含 README 的归档包
- `checksums.txt`：全部资产的 SHA-256 校验和
- `install.sh` / `install.ps1`：本仓库根目录安装脚本的副本

手动校验示例：

```bash
curl -fsSLO https://github.com/klozon-ai/klozon-releases/releases/latest/download/klz-darwin-arm64
curl -fsSLO https://github.com/klozon-ai/klozon-releases/releases/latest/download/checksums.txt
grep klz-darwin-arm64 checksums.txt | shasum -a 256 -c -
chmod +x klz-darwin-arm64 && sudo mv klz-darwin-arm64 /usr/local/bin/klz
```

## 安装后

```bash
klz version          # 验证安装
klz init             # 在空目录初始化独立站点工作区
```

## License

[Apache License 2.0](LICENSE)
