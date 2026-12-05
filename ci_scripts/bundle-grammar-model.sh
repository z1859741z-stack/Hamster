#!/usr/bin/env bash
# 把万象 LTS 简体语法模型（wanxiang-lts-zh-hans.gram，作者 amzxyz，CC BY 4.0）
# 放进已归档的 HamsterKeyboard.appex。只在 CI 构建时下载一次并校验 sha256；
# App/键盘运行时不联网，模型只读、由 librime-octagram mmap 加载。
# 用法：bundle-grammar-model.sh PATH/Hamster.app
set -euo pipefail
app="${1:?usage: bundle-grammar-model.sh PATH/Hamster.app}"
root="$(cd "$(dirname "$0")/.." && pwd -P)"
appex="$app/PlugIns/HamsterKeyboard.appex"
[ -d "$appex" ] || { echo "keyboard extension not found: $appex" >&2; exit 1; }
name=wanxiang-lts-zh-hans.gram
url="https://github.com/amzxyz/rime-wanxiang-data/releases/download/LTS/$name"
expected_sha=f01ab9c6343840d5e0a65f1397e1150e6d82a4c4521070a5264dfd7d59fe6aa7
expected_size=382250028
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
curl --fail --location --silent --show-error --retry 3 --connect-timeout 30 "$url" -o "$tmp/$name"
size=$(stat -f %z "$tmp/$name" 2>/dev/null || stat -c %s "$tmp/$name")
sha=$(shasum -a 256 "$tmp/$name" | awk '{print $1}')
[ "$size" = "$expected_size" ] && [ "$sha" = "$expected_sha" ] || { echo "grammar model mismatch: size $size sha $sha" >&2; exit 1; }
install -m 0644 "$tmp/$name" "$appex/$name"
notice='Hamster (仓输入法) bundles, unmodified, the Rime grammar model
"wanxiang-lts-zh-hans.gram" (Rime 万象语法模型 LTS, 简体中文)
by amzxyz — https://github.com/amzxyz/rime-wanxiang-data
Release: https://github.com/amzxyz/rime-wanxiang-data/releases/tag/LTS
sha256: f01ab9c6343840d5e0a65f1397e1150e6d82a4c4521070a5264dfd7d59fe6aa7
License: Creative Commons Attribution 4.0 International (CC BY 4.0)
https://creativecommons.org/licenses/by/4.0/
No changes were made to the model file. It is used read-only and offline.'
printf '%s\n' "$notice" > "$appex/wanxiang-lts-zh-hans.NOTICE.txt"
mkdir -p "$root/Frameworks/CI-licenses"
printf '%s\n' "$notice" > "$root/Frameworks/CI-licenses/wanxiang-lts-zh-hans.NOTICE.txt"
echo "Bundled $name ($size bytes, sha256 $sha) into $(basename "$appex")"
# librime-octagram 是否链进了键盘可执行文件（仅提示，不阻断）
exe="$appex/$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$appex/Info.plist" 2>/dev/null || echo HamsterKeyboard)"
if [ -f "$exe" ]; then
  echo "octagram strings in keyboard binary: $(strings -a "$exe" | grep -ci octagram || true)"
fi
