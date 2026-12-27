# zlash

基于 **Zig 0.17.1 + GTK4 / Libadwaita** 的双进程超轻量原生 Wayland Clash（Mihomo）客户端（零 WebView / 零常驻显存）。

## 架构特点

- **`zlashd`（常驻托盘守护，~11 MB RAM / 0 MiB VRAM）**
  - 仅链接 GLib / GDBus / libsoup-3.0 / libfyaml，**零 GTK4 / 零 Cairo / 零 Vulkan / 零 NVIDIA 依赖**。
  - 自实现原生 Wayland 托盘（`org.kde.StatusNotifierItem` + `com.canonical.dbusmenu`），管理 `mihomo` 内核生命周期（`PR_SET_PDEATHSIG` 防止孤儿进程）与 GDBus IPC（`io.github.kregonia.zlash.Daemon`）。
- **`zlash-ui`（按需拉起的界面进程，0 MiB VRAM）**
  - 默认设置 `GSK_RENDERER=cairo`，关闭窗口后进程直接退出，100% 归还界面内存给操作系统。
  - 支持代理分组/节点切换与测速、订阅管理与 `libfyaml` 深度合并覆写（`prepend-rules` / `append-rules`）、Cairo 实时流量折线图、连接列表、实时日志与分流规则、系统代理（`gsettings`）及 TUN 权限授权（`pkexec setcap`）。

## 构建与运行

```bash
# 运行单元测试
zig build test

# 发布构建（生成 zig-out/bin/zlashd 与 zig-out/bin/zlash-ui）
zig build -Doptimize=ReleaseFast

# 启动守护进程并打开窗口
./zig-out/bin/zlashd

# 仅后台托盘启动
./zig-out/bin/zlashd --hidden
```

## 依赖

- Zig 0.17.1
- `gtk4`, `libadwaita-1`, `libsoup-3.0`, `libfyaml`, `glib-2.0`, `gio-2.0`, `cairo`
- 运行时需安装 `mihomo`（或 `verge-mihomo`）

## License

本项目采用 **MIT Non-Commercial License (MIT-NC)**，仅限非商业用途，详见 [LICENSE](LICENSE)。
