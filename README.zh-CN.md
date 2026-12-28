# Klozon 1.3.0 安装

正式版发布后再使用以下公开入口。建站需要 Node.js 22.14 以上的 22.x 或 24.x、pnpm 10.28.2。默认使用 SQLite，安装 Git 可自动初始化仓库。无需 Go、Docker、私有镜像或开发者源码。macOS、Linux 和 Windows 提供 amd64、arm64 产物。安装器先核对摘要及版本，再覆盖可执行文件。

## macOS and Linux

```sh
curl -fsSL https://raw.githubusercontent.com/klozon-ai/klozon-releases/main/install.sh | sh -s -- --version v1.3.0
```

## Windows PowerShell

```powershell
$env:KLZ_VERSION = "v1.3.0"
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

行业目录固定在 https://raw.githubusercontent.com/klozon-ai/klozon-templates/v1.3.0/templates.json 。基础包固定为 @klozon-ai/starter@1.3.0。缺少对应版本时停止并报告，不自动降级。离线核验可同时指定 KLZ_VERSION 和 KLZ_OFFLINE_DIR，目录应包含可信的二进制及 checksums.txt。安装 CLI 不会发布网站。
