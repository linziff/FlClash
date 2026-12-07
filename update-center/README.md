# 青年大学习更新中心

目标域名：`https://update.qndxx.uk`

## 功能
- 首页从 GitHub Releases 自动读取最新正式版和更新日志，安装包由 QNCloud Alist 网盘分发。
- `GET /api/v1/check-update?version=6.6.6&platform=android&architecture=arm64` 返回当前架构对应的安装包。
- Android：`arm64`、`armv7`、`amd64`（Android x86_64）、`x86`、`universal`。
- Windows：`amd64`、`arm64`；macOS：`amd64`、`arm64`。
- Android 精确架构包不存在时才回退通用包；桌面端不会跨架构回退。
- 下载链接指向 Alist `/d/` 直链；SHA-256 和文件大小从同版本 GitHub Release Asset 元数据读取。若 GitHub 未提供 SHA-256 则返回空值。

## 部署到 Cloudflare
1. 在 Cloudflare Workers & Pages 创建 Worker，名称使用 `qndxx-update-center`。
2. 将本目录的 `worker.js` 上传为 Worker 入口。
3. 在 Worker 的 Settings → Domains & Routes 添加 Custom Domain：`update.qndxx.uk`。Cloudflare 会按提示配置 DNS。
4. 验证 `/health`、首页，以及上面的 API 示例。

无需 GitHub Token；公开仓库可直接读取 GitHub Releases API。GitHub API 响应由 Cloudflare 缓存约 60 秒。\n\n## Alist 网盘目录\n- Android：`https://pan.toufq.com/QNCloud/QNDXX/Android`\n- Windows：`https://pan.toufq.com/QNCloud/QNDXX/Windows`\n- macOS：`https://pan.toufq.com/QNCloud/QNDXX/macOS`\n\nWorker 按最新 Release 版本号拼接文件名，并将 API 的 `download_url` 返回为对应 Alist `/d/` 直链。网站同时提供三个网盘目录入口。Windows 目前只提供 setup 安装包，因为你给出的 Alist 目录未提供 portable ZIP。

## Release 资产命名
- `QNDXX-版本号-android-arm64.apk`
- `QNDXX-版本号-android-armv7.apk`
- `QNDXX-版本号-android-amd64.apk`（Android x86_64）
- `QNDXX-版本号-android-x86.apk`（若构建此 ABI）
- `QNDXX-版本号-android-universal.apk`
- `QNDXX-版本号-windows-amd64-setup.exe` / `...-portable.zip`
- `QNDXX-版本号-windows-arm64-setup.exe` / `...-portable.zip`
- `QNDXX-版本号-macos-amd64.dmg` / `...-arm64.dmg`

若当前 Release 没有 Android x86 独立包，网站会标注暂无独立安装包；App 会回退通用包，不会把 x86_64 包误发给 32 位 x86 设备。
