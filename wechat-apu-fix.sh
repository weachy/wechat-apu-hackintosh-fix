#!/bin/bash
# ==============================================================================
# 微信 APU Hackintosh 硬件加速修复工具
# 解决 AMD 核显 Hackintosh 上打开微信公众号文章/视频号/小程序等花屏问题
#
# 原理：将 WeChatAppEx 的 Chromium GPU Helper 替换为 shell 脚本包装器，
#       追加 --use-angle=gl 参数，强制 ANGLE 使用 OpenGL 后端而非 Metal。
#       （前提是 EFI 中已应用 bfixup.kext ）
#
# 适用版本：微信 4.x（WeChatAppEx 框架）
# 作者：weachy
# ==============================================================================

set -euo pipefail

# ---------- 路径配置 ----------
BASE_DIR="/Applications/WeChat.app/Contents/MacOS/WeChatAppEx.app/Contents/Frameworks/WeChatAppEx Framework.framework/Versions/C/Helpers/WeChatAppEx Helper (GPU).app/Contents/MacOS"
GPU_HELPER="$BASE_DIR/WeChatAppEx Helper (GPU)"
GPU_HELPER_BIN="$BASE_DIR/WeChatAppEx Helper (GPU).bin"
WRAPPER_SCRIPT="$GPU_HELPER"
SCRIPT_PATH="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"

# ---------- 颜色 ----------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

info()  { echo -e "${CYAN}[INFO]${NC}  $1"; }
ok()    { echo -e "${GREEN}[OK]${NC}    $1"; }
warn()  { echo -e "${YELLOW}[WARN]${NC}  $1"; }
err()   { echo -e "${RED}[ERROR]${NC} $1"; }

shell_quote() {
    printf "%q" "$1"
}

applescript_escape() {
    local s="$1"
    s="${s//\\/\\\\}"
    s="${s//\"/\\\"}"
    printf "%s" "$s"
}

ensure_bundle_write_access() {
    local test_file="$BASE_DIR/.wechat-apu-fix-write-test"

    if touch "$test_file" 2>/dev/null; then
        rm -f "$test_file"
        return 0
    fi

    return 1
}

apply_fix_via_finder() {
    local tmp_dir="/tmp/wechat-apu-fix.$$"
    local tmp_wrapper="$tmp_dir/WeChatAppEx Helper (GPU)"

    mkdir -p "$tmp_dir"
    printf '%s\n' '#!/bin/bash' 'DIR="$(dirname "$0")"' 'exec "$DIR/WeChatAppEx Helper (GPU).bin" "--use-angle=gl" "$@"' > "$tmp_wrapper"
    chmod +x "$tmp_wrapper"

    warn "当前终端无法直接写入 WeChat.app，改用 Finder 执行替换..."
    /usr/bin/osascript \
        -e "set targetFolder to POSIX file \"$(applescript_escape "$BASE_DIR")\" as alias" \
        -e "set helperFile to POSIX file \"$(applescript_escape "$GPU_HELPER")\"" \
        -e 'tell application "Finder"' \
        -e 'if not (exists file "WeChatAppEx Helper (GPU).bin" of targetFolder) then' \
        -e 'set copiedFile to duplicate helperFile to targetFolder' \
        -e 'set name of copiedFile to "WeChatAppEx Helper (GPU).bin"' \
        -e 'end if' \
        -e "duplicate POSIX file \"$(applescript_escape "$tmp_wrapper")\" to targetFolder with replacing" \
        -e 'end tell'

    rm -rf "$tmp_dir"
}

restore_fix_via_finder() {
    warn "当前终端无法直接写入 WeChat.app，改用 Finder 执行恢复..."
    /usr/bin/osascript \
        -e "set targetFolder to POSIX file \"$(applescript_escape "$BASE_DIR")\" as alias" \
        -e 'tell application "Finder"' \
        -e 'if exists file "WeChatAppEx Helper (GPU)" of targetFolder then delete file "WeChatAppEx Helper (GPU)" of targetFolder' \
        -e 'set name of file "WeChatAppEx Helper (GPU).bin" of targetFolder to "WeChatAppEx Helper (GPU)"' \
        -e 'end tell'
}

# ---------- 检查微信是否在运行 ----------
check_wechat_not_running() {
    if pgrep -x "WeChat" > /dev/null 2>&1; then
        err "微信正在运行，请先退出微信再执行此脚本！"
        echo ""
        echo "  运行以下命令退出微信："
        echo "    osascript -e 'quit app \"WeChat\"'"
        exit 1
    fi
}

# ---------- 检查路径 ----------
check_paths() {
    if [ ! -d "$BASE_DIR" ]; then
        err "未找到 WeChatAppEx GPU Helper 目录"
        echo "  请确认微信已安装在 /Applications/WeChat.app"
        echo "  当前微信版本可能不包含 WeChatAppEx 框架"
        exit 1
    fi
}

# ---------- 应用修复 ----------
apply_fix() {
    echo ""
    info "正在应用 --use-angle=gl 修复..."

    if [ ! -f "$GPU_HELPER" ]; then
        err "GPU Helper 可执行文件不存在: $GPU_HELPER"

        # 检查是否是已修复状态
        if [ -f "$GPU_HELPER_BIN" ]; then
            echo "  检测到已存在备份文件，可能修复已应用但 wrapper 丢失。"
            echo "  尝试重新创建 wrapper..."
        else
            exit 1
        fi
    fi

    # 检查是否已经应用了修复
    if [ -f "$GPU_HELPER" ] && [ -f "$GPU_HELPER_BIN" ]; then
        if head -1 "$GPU_HELPER" 2>/dev/null | grep -q "^#!/bin/bash"; then
            warn "修复似乎已经应用过了（检测到 wrapper 脚本）"
            echo "  如需重新应用，请先运行：$0 restore"
            return 0
        fi
    fi

    if ! ensure_bundle_write_access; then
        apply_fix_via_finder
        ok "修复已通过 Finder 应用！"
        return 0
    fi

    # 备份原二进制
    if [ ! -f "$GPU_HELPER_BIN" ]; then
        cp "$GPU_HELPER" "$GPU_HELPER_BIN"
        ok "已备份原 GPU Helper 到: $(basename "$GPU_HELPER_BIN")"
    else
        warn "备份文件已存在，跳过备份"
    fi

    # 创建 wrapper 脚本
    cat > "$WRAPPER_SCRIPT" << 'SCRIPT'
#!/bin/bash
DIR="$(dirname "$0")"
exec "$DIR/WeChatAppEx Helper (GPU).bin" "--use-angle=gl" "$@"
SCRIPT
    chmod +x "$WRAPPER_SCRIPT"

    ok "修复已应用！"
    echo ""
    echo "  GPU Helper → wrapper 脚本 (注入 --use-angle=gl)"
    echo "  原二进制已重命名为: WeChatAppEx Helper (GPU).bin"
    echo ""
    echo "请重新打开微信，公众号/视频号/小程序应该不会再花屏了。"
}

# ---------- 恢复修复 ----------
restore_fix() {
    echo ""
    info "正在恢复原始 GPU Helper..."

    if [ ! -f "$GPU_HELPER_BIN" ]; then
        err "未找到备份文件: $(basename "$GPU_HELPER_BIN")"
        echo "  可能尚未应用修复，或备份文件已被删除。"
        exit 1
    fi

    if ! ensure_bundle_write_access; then
        restore_fix_via_finder
        ok "已通过 Finder 恢复原始 GPU Helper！"
        return 0
    fi

    # 还原备份
    if [ -f "$GPU_HELPER" ]; then
        # 先删掉当前 wrapper
        rm -f "$GPU_HELPER"
    fi
    mv "$GPU_HELPER_BIN" "$GPU_HELPER"
    chmod +x "$GPU_HELPER"

    ok "已恢复原始 GPU Helper！"
    echo ""
    echo "  修复已撤销，微信将恢复默认的 Metal 渲染后端。"
}

# ---------- 状态检查 ----------
check_status() {
    echo ""
    info "检查修复状态..."

    if [ ! -d "$BASE_DIR" ]; then
        err "未找到 WeChatAppEx 目录，微信可能不是 4.x 版本或未安装在 /Applications"
        exit 1
    fi

    if [ -f "$GPU_HELPER_BIN" ]; then
        if [ -f "$GPU_HELPER" ] && head -1 "$GPU_HELPER" 2>/dev/null | grep -q "^#!/bin/bash"; then
            echo ""
            echo -e "  ${GREEN}状态: 已应用修复${NC}"
            echo "  --------------------------------------------------"
            echo "  GPU Helper:     wrapper 脚本 (注入 --use-angle=gl)"
            echo "  原始二进制:     WeChatAppEx Helper (GPU).bin"
            echo "  --------------------------------------------------"
        else
            echo ""
            warn "状态: 不一致（备份文件存在但 wrapper 脚本可能不完整）"
        fi
    else
        if [ -f "$GPU_HELPER" ]; then
            echo ""
            echo -e "  ${CYAN}状态: 未应用修复${NC}"
            echo "  --------------------------------------------------"
            echo "  GPU Helper:     原始二进制 (使用 Metal)"
            echo "  --------------------------------------------------"
        else
            err "GPU Helper 可执行文件不存在！"
            exit 1
        fi
    fi
}

# ---------- 主入口 ----------
main() {
    echo ""
    echo -e "${CYAN}============================================${NC}"
    echo -e "${CYAN}  微信 APU Hackintosh 硬件加速修复工具${NC}"
    echo -e "${CYAN}                     -- weachy 260601${NC}"
    echo -e "${CYAN}============================================${NC}"
    echo ""

    case "${1:-apply}" in
        apply|install)
            check_wechat_not_running
            check_paths
            apply_fix
            ;;
        restore|uninstall|remove)
            check_wechat_not_running
            check_paths
            restore_fix
            ;;
        status|check)
            check_paths
            check_status
            ;;
        help|--help|-h)
            echo "用法: $0 [命令]"
            echo ""
            echo "  命令:"
            echo "    apply (默认)    应用修复（注入 --use-angle=gl）"
            echo "    restore         恢复原始 GPU Helper"
            echo "    status          检查当前修复状态"
            echo "    help            显示此帮助信息"
            echo ""
            echo "示例:"
            echo "    $0              应用修复"
            echo "    $0 apply        应用修复"
            echo "    $0 restore      恢复原始配置"
            echo "    $0 status       查看状态"
            ;;
        *)
            err "未知命令: $1"
            echo "用法: $0 {apply|restore|status|help}"
            exit 1
            ;;
    esac

    echo ""
}

main "$@"
