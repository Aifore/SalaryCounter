#!/usr/bin/env bash
# 跑全部检查。Swift 部分只在 macOS 上跑，因为要用到 SwiftUI 和 AppKit。
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

echo "▶ 更新、安装和重启脚本"
bash tests/make-update-checks.sh

echo "▶ 没有用到 @State"
# 只装 Command Line Tools 时，新 SDK 里的 @State 宏无法展开，会编译失败。
if grep -nE '^[^/]*@State[^A-Za-z]' Sources/SalaryCounter/*.swift; then
  echo "请改用 @StateObject + UIBox。" >&2
  exit 1
fi

if [ "$(uname -s)" != "Darwin" ]; then
  echo "不是 macOS，跳过 Swift 检查。"
  exit 0
fi

SRC=Sources/SalaryCounter
OUT=$(mktemp -d)
trap 'rm -rf "$OUT"' EXIT
TARGET="$(uname -m)-apple-macos13.0"
CORE=("$SRC/Model.swift" "$SRC/YearBonus.swift" "$SRC/WindowPlacement.swift")

failed=0

# 一项没过也继续跑后面的，一次看到全部问题
echo "▶ 工资计算"
swiftc -target "$TARGET" -o "$OUT/salary" "${CORE[@]}" Tests/SalaryChecks/main.swift \
  && "$OUT/salary" || failed=1

echo "▶ 年终奖"
swiftc -target "$TARGET" -o "$OUT/bonus" "${CORE[@]}" Tests/YearBonusChecks/main.swift \
  && "$OUT/bonus" || failed=1

echo "▶ 桌宠和桌面窗口"
APP_SOURCES=()
for file in "$SRC"/*.swift; do
  # 入口文件自带 @main，不能和测试的 @main 放在一起
  [ "$(basename "$file")" = "SalaryCounterApp.swift" ] || APP_SOURCES+=("$file")
done
swiftc -target "$TARGET" -parse-as-library -module-name DesktopPetChecks \
  -o "$OUT/pet" "${APP_SOURCES[@]}" Tests/DesktopPetChecks/main.swift \
  && "$OUT/pet" || failed=1

if [ "$failed" -ne 0 ]; then
  echo "有检查没通过，见上面的输出。" >&2
fi
exit "$failed"
