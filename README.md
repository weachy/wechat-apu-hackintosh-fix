# WeChat GPU Fix for AMD Hackintosh

Fixes screen corruption (glitchy rendering) when opening WeChat Official Account articles, Video Channels, and Mini Programs in WeChat 4.x for macOS on AMD iGPU Hackintosh systems, caused by GCN driver defects.

## Symptoms

- Hackintosh system (AMD integrated GPU)
- WeChat 4.x for macOS
- Opening **Official Account articles** (with video ads) / **Video Channels** / **Mini Programs** → ⚠️ Screen corruption
- **Normal chat videos, Moments videos** → Normal (uses VLC player, unaffected)

## Root Cause

WeChat 4.x bundles **WeChatAppEx** (a Chromium rendering framework) to display Web content such as Official Account articles, Video Channels, and Mini Programs. The framework's GPU process uses **ANGLE with the Metal rendering backend** for graphics acceleration. On Hackintosh systems, Metal support is incomplete, causing corrupted rendered output (screen glitches).

```
WeChat.app
 └── WeChatAppEx (Chromium framework)
      └── Helper (GPU).app ──→ Metal rendering → ❌ Hackintosh screen corruption
```

Similarly, Google Chrome suffers from the same issue on Hackintosh — its GPU process uses the ANGLE library for cross-platform graphics API abstraction. On macOS, ANGLE defaults to the Metal backend. The workaround involves using `bfixup.kext` along with the `--use-angle=gl` flag to force ANGLE to fall back to the OpenGL backend, bypassing the faulty Metal driver on AMD iGPU Hackintosh systems.

## Solution

A shell script wraps the WeChatAppEx GPU Helper binary and appends the `--use-angle=gl` flag, forcing **ANGLE to use the OpenGL backend** instead of Metal.

```
WeChat.app
 └── WeChatAppEx (Chromium framework)
      └── Helper (GPU).app ──→ wrapper script
                                   ↓
                            inject --use-angle=gl
                                   ↓
                          original binary (unmodified)
                                   ↓
                          ANGLE → OpenGL backend ✓
```

### Effects

- ✅ Official Account articles / Video Channels / Mini Programs work normally (no screen corruption)
- ✅ Does not affect other WeChat features
- ✅ Lightweight and non-intrusive — uses `exec` for process replacement, transparent file descriptor passthrough, preserves WeChat app integrity

## Usage

```bash
# 1. Quit WeChat

# 2. Set executable permission
chmod +x wechat-apu-fix.sh

# 3. Apply the fix
./wechat-apu-fix.sh apply

# 4. Reopen WeChat
```

### Restore

```bash
./wechat-apu-fix.sh restore
```

### Check Status

```bash
./wechat-apu-fix.sh status
```

## Notes

- **After WeChat updates**: If the configuration is reset and screen corruption reappears, re-run `./wechat-apu-fix.sh apply`
- **Security**: The script only wraps the GPU Helper binary; no network access or data collection
- **macOS version requirement**: macOS 12.0+ (WeChat 4.x system requirement)
- **WeChat version**: WeChat 4.x (with WeChatAppEx framework)

## License

MIT