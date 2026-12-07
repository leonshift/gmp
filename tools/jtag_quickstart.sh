#!/usr/bin/env bash
# 只接一根 JTAG 线缆，从零跑到出字：环境自检 → 查线缆与器件 → 烧 JTAG host 版 bit → 灌权重 → 推理。
#
#   tools/jtag_quickstart.sh                                  # 缺省 prompt
#   tools/jtag_quickstart.sh "请用一句话介绍一下你自己。"
#   MAX_NEW=32 tools/jtag_quickstart.sh "今天天气不错，我们去"   # 不加 --chat：CHAT=0
#
# 步骤与每步出错时怎么办见 docs/jtag.md。脚本可以反复跑：板上已经是这颗 SoC、权重抽查一致时，
# 烧录和灌权重都会跳过。
set -euo pipefail

GMP=$(cd "$(dirname "$0")/.." && pwd)
cd "$GMP"
PROMPT=${1:-请用一句话介绍一下你自己。}
BIT=${BIT:-prebuilt/bit/top_jtag.bit}          # 相对仓库根目录（上面已经 cd 过去）
PY=${PYTHON:-python}

step() { printf '\n\033[1m== %s\033[0m\n' "$*"; }
die()  { printf '\033[31m✗ %s\033[0m\n' "$*" >&2; exit 1; }
ok()   { printf '  ✓ %s\n' "$*"; }

step "1/5 主机环境"
$PY - <<'EOF' || die "Python 3.9+ 与 numpy / pyusb 缺一样：pip install numpy pyusb"
import sys
assert sys.version_info >= (3, 9), sys.version
import numpy, usb  # noqa: F401
EOF
ok "$($PY -V 2>&1)，numpy / pyusb 就绪"

step "2/5 数据完整性（SHA256SUMS）"
(cd data && sha256sum --quiet -c SHA256SUMS) || die "data/ 校验不过（weights.npz 是 git LFS 文件：git lfs pull）"
(cd prebuilt && sha256sum --quiet -c SHA256SUMS) || die "prebuilt/ 校验不过"
ok "data/ 与 prebuilt/ 一致"
[ -f "$BIT" ] || die "没有 JTAG host 版 bit：$BIT（随包发布：git checkout -- prebuilt/bit/top_jtag.bit，见 docs/jtag.md）"
ok "bit：$BIT"

step "3/5 线缆与器件"
pgrep -x hw_server >/dev/null && die "hw_server 在跑、占着线缆：先关掉 Vivado 硬件管理器 / pkill hw_server"
$PY - <<'EOF' || die "线缆或器件不对（见上一行；板子上电了吗？JTAG 排线插反了吗？）"
import sys
sys.path.insert(0, "tools")
from pyjtag import XpcCable, Tap
from pyjtag.fpga import read_idcode
c = XpcCable()
idc = read_idcode(Tap(c))
c.close()
print(f"  线缆 firmware 0x{c.firmware_version:04x}，IDCODE 0x{idc:08x}")
if idc & 0x0FFFFFFF != 0x03751093:
    sys.exit("  IDCODE 不是 xc7k480t（0x?3751093）：全 0 多半是板子没上电或 VREF 没接上")
EOF
ok "xc7k480t 在链上"

step "4/5 烧录 + 灌权重（板上不对才动手；第一次要几十分钟，见 docs/jtag.md）"
$PY host/soc_generate.py --jtag --bit "$BIT" --check-only "$PROMPT"

step "5/5 推理"
args=(--jtag --bit "$BIT")
[ "${CHAT:-1}" = 1 ] && args+=(--chat)
[ -n "${MAX_NEW:-}" ] && args+=(--max-new "$MAX_NEW")
$PY host/soc_generate.py "${args[@]}" "$PROMPT"
