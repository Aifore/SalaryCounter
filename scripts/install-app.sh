#!/usr/bin/env bash
# 把编译好的 .app 放进“应用程序”，替换已有的那一份。只管文件，不启动也不退出程序。
# 先完整复制到同一个文件夹里的临时目录，再改名换上去；中途失败会放回旧版本。
set -euo pipefail

SRC=${1:-}
DEST_DIR=${SALARYCOUNTER_INSTALL_DIR:-/Applications}
DEST="$DEST_DIR/SalaryCounter.app"

if [ ! -f "$SRC/Contents/MacOS/SalaryCounter" ]; then
  echo "找不到要安装的程序：${SRC}" >&2
  exit 1
fi

if ! staging=$(mktemp -d "$DEST_DIR/.SalaryCounter.XXXXXX"); then
  echo "无法写入 ${DEST_DIR}，没有安装。" >&2
  exit 1
fi

cleanup() {
  if [ -e "$staging/old.app" ] && [ ! -e "$DEST" ]; then
    mv "$staging/old.app" "$DEST" || {
      echo "没能放回旧版本，它还在 ${staging}/old.app" >&2
      return
    }
  fi
  rm -rf "$staging"
}
trap cleanup EXIT

cp -R "$SRC" "$staging/new.app"
if [ -e "$DEST" ]; then
  mv "$DEST" "$staging/old.app"
fi
mv "$staging/new.app" "$DEST"
echo "已安装到 ${DEST}"
