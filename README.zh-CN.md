# Klozon 1.3.3 安装

正式版发布后再使用以下公开入口。建站需要 Node.js 22.14 以上的 22.x 或 24.x、pnpm 10.28.2。默认使用 SQLite，安装 Git 可自动初始化仓库。无需 Go、Docker、私有镜像或开发者源码。macOS、Linux 和 Windows 提供 amd64、arm64 产物。安装器先核对摘要及版本，再覆盖可执行文件。

## macOS and Linux

```sh
(
  set -e
  installer="$(mktemp)"
  trap 'rm -f "$installer"' EXIT
  curl -qfsSL --retry 3 --retry-delay 2 --connect-timeout 15 --max-time 120 \
    https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.sh -o "$installer"
  sh "$installer" --version v1.3.3
)
```

## 慢网安装

macOS 和 Linux 安装脚本优先下载指定版本的压缩包。脚本在本次安装中尝试断点续传，服务器不支持时重新下载。校验压缩包、可执行文件的 SHA-256 和版本后才替换旧版。默认从 GitHub 获取版本和摘要，内置镜像仅用于下载已知摘要的文件。只有明确配置 `KLZ_GITHUB_PROXY` 才会信任指定镜像提供的版本和摘要。

下载文件的总时限默认为 3600 秒。较慢的网络可在执行脚本的终端先运行 `export KLZ_DOWNLOAD_TIMEOUT=7200`。若建站依赖预检超时，保留 pnpm 缓存并确认目标目录没有生成项目后再重试。已有项目请先执行 `klz doctor --intent build --format json`。不要删除锁文件或绕过校验。

## Windows PowerShell

```powershell
$env:KLZ_VERSION = "v1.3.3"
irm https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.ps1 | iex
```

## 创建第一个项目

```sh
node --version
pnpm --version
klz version --format json
klz template list
klz new my-site --template corporate-standard --style minimal-light --locale zh-CN --with-examples
cd my-site
klz doctor --intent build --format json
klz dev
```

选择基础站可执行 klz new demo --starter base，空白站选择 --starter blank。使用 npx skills add klozon-ai/klozon-skills --all 安装四个技能。检查实际 PATH，在 Windows 可使用 Get-Command klz。

行业目录固定在 https://raw.githubusercontent.com/klozon-ai/klozon-templates/v1.3.3/templates.json 。基础包固定为 @klozon-ai/starter@1.3.3。缺少对应版本时停止并报告，不自动降级。离线核验可同时指定 KLZ_VERSION 和 KLZ_OFFLINE_DIR，目录应包含可信的二进制及 checksums.txt。安装 CLI 不会发布网站。
