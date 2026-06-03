# WeChat GPU Fix for AMD Hackintosh

解决 AMD 核显 Hackintosh 因为 GCN 缺陷，导致微信 4.x macOS 客户端打开公众号文章、视频号、小程序等导致花屏的问题。

## 问题症状

- Hackintosh 电脑（AMD 核显）
- 微信 4.x macOS 版
- 打开**公众号文章**（含视频广告）/ **视频号** / **小程序** → ⚠️ 花屏
- **普通聊天视频、朋友圈视频** → 正常（走 VLC 播放器，不受影响）

## 根本原因

微信 4.x 内置了 **WeChatAppEx**（Chromium 渲染框架），用来承载公众号/视频号/小程序等 Web 内容。该框架的 GPU 进程使用 **ANGLE + Metal 渲染后端**进行图形加速。在 Hackintosh 上，Metal 支持不完整，导致渲染画面损坏（花屏）。

```
WeChat.app
 └── WeChatAppEx (Chromium 框架)
      └── Helper (GPU).app ──→ Metal 渲染 → ❌ Hackintosh 花屏
```

同理，Google Chrome 浏览器在 Hackintosh 上也有此问题，其 GPU 进程通过 ANGLE 库进行跨平台图形 API 抽象。macOS 上 ANGLE 默认使用 Metal 后端。通过 bfixup.kext + `--use-angle=gl` 参数让 ANGLE 回退到 OpenGL 后端，绕过 AMD 核显 Hackintosh 上有问题的 Metal 驱动。

## 解决方案

用 shell 脚本包装 WeChatAppEx 的 GPU Helper 二进制，追加 `--use-angle=gl` 参数，强制 **ANGLE 使用 OpenGL 后端**而非 Metal。

```
WeChat.app
 └── WeChatAppEx (Chromium 框架)
      └── Helper (GPU).app ──→ wrapper 脚本
                                   ↓
                               注入 --use-angle=gl
                                   ↓
                             原二进制 (不修改)
                                   ↓
                          ANGLE → OpenGL 后端 ✓
```

### 效果

- ✅ 公众号文章 / 视频号 / 小程序正常使用（无花屏）
- ✅ 不影响微信其他功能
- ✅ 轻量无侵入，`exec` 进程替换，文件描述符透传，不破坏微信 App 完整性

## 使用方法

```bash
# 1. 退出微信

# 2. 设置可执行权限
chmod +x wechat-apu-fix.sh

# 3. 应用修复
./wechat-apu-fix.sh apply

# 4. 重新打开微信即可
```

### 还原

```bash
./wechat-apu-fix.sh restore
```

### 检查状态

```bash
./wechat-apu-fix.sh status
```

## 注意事项

- **微信升级后**：如相关配置被还原、花屏问题重现，需要重新运行 `./wechat-apu-fix.sh apply`
- **安全性**：脚本只包装 GPU Helper 文件，不涉及网络、不收集数据
- **macOS 版本要求**：macOS 12.0+（微信 4.x 的系统要求）
- **微信版本**：微信 4.x（含 WeChatAppEx 框架）

## License

MIT