# 只用 JTAG 线缆上手

本文讲没有以太网转接卡、手上只有一根 JTAG 线缆时，怎么从零跑到板上出字：要准备什么、
一条脚本做了哪几件事、每步要多久、用的是哪份 bitstream、出错先看什么。有网口的标准
路径在 [`setup.md`](setup.md) 与 [`usage.md`](usage.md)。只想照着做的话看图文版
[`jtag_quickstart.md`](jtag_quickstart.md)。

**文档模式**：操作步骤。

## 与网口那条路差在哪

发布的 `prebuilt/bit/top_eth.bit` 只有网口这一条读写通路，JTAG 线缆在那条路上只负责烧录。
只接 JTAG 线缆时要换一份 **JTAG host 版** bitstream：SoC 完全相同（同一份 `src/soc/` RTL、
同一份启动镜像与权重），只是主机通路从 1GbE 换成 BSCANE2 + `BscanAxiBridge`（USER1 用户链）。

| | 网口版 `top_eth.bit` | JTAG 版 `top_jtag.bit` |
| - | - | - |
| 要接的线 | JTAG 线缆 + 转接卡 + SFP + 网线 | 只要 JTAG 线缆 |
| 权限 | udev 规则 + `setcap` | 只要 udev 规则 |
| 灌整份权重（762 MiB） | 约 35 秒 | 约 16 分钟（实测 0.77 MB/s） |
| 每次跑的板子体检 | 几秒 | 几秒 |
| 清残留（15.5 MiB） | 1 秒 | 约 20 秒 |
| decode | 0.052 s/步，19.2 token/s | 0.052 s/步，19.3 token/s（片上算，与通路无关） |
| 功能时钟 | 150 MHz | 150 MHz，setup +0.213 ns、hold +0.027 ns |

权重只要板子不掉电就一直在 DDR3 里，所以 16 分钟只在上电后第一次付。

## 要准备什么

| 项 | 说明 |
| - | - |
| 板子 | `setup.md`“板卡”一节那块 Kintex-7 卡，**上电** |
| JTAG 线缆 | Xilinx Platform Cable USB II（DLC10），排线接板上 JTAG 头，红线是 1 脚 |
| 主机 | Linux，Python 3.9+，`pip install numpy pyusb` |
| 线缆权限 | `sudo cp tools/pyjtag/60-xilinx-usb.rules /etc/udev/rules.d/ && sudo udevadm control --reload-rules`，再拔插一次线缆 |
| bitstream | `prebuilt/bit/top_jtag.bit`，随包发布，见下面“这份 bitstream 是什么” |

不需要 `pybind11`、不需要编 `host/ethaxi`、不需要 `setcap`、不需要 Vivado。

## 一条命令

```bash
tools/jtag_quickstart.sh                              # 缺省问“请用一句话介绍一下你自己。”
tools/jtag_quickstart.sh "今天天气不错，我们去"
CHAT=0 MAX_NEW=32 tools/jtag_quickstart.sh "今天天气不错，我们去"   # 纯续写，最多 32 个
```

脚本分五步，哪一步不过就停下并说原因：

1. **主机环境**：Python 版本、numpy、pyusb。
2. **数据完整性**：`data/` 与 `prebuilt/` 按 `SHA256SUMS` 校验，`top_jtag.bit` 在不在。
3. **线缆与器件**：打开线缆（第一次会把固件灌进线缆）、读 IDCODE，必须是 `0x?3751093`（xc7k480t）。
4. **烧录 + 灌权重**：`soc_generate.py --jtag --check-only`。经 JTAG 读 STAT 魔数，读不到 `SOC1`
   就烧 `top_jtag.bit`；等 DDR 校准；抽查 16 处权重，不一致就整份重灌再抽查。
5. **推理**：`soc_generate.py --jtag --chat "<prompt>"`，逐 token 打印。

脚本可以反复跑，板上已经对了的步骤会跳过。也可以直接用底下那条命令，参数与网口版相同，
多一个 `--jtag`：

```bash
python host/soc_generate.py --jtag --chat "请用一句话介绍一下你自己。"
python host/soc_generate.py --jtag --check-only "x"       # 只查板子、该烧的烧、该灌的灌
python host/soc_generate.py --jtag --program "x"          # 不管板上是什么，先烧一遍
```

## 跑起来是什么样

2026-12-06 的实录。板子刚上电，FPGA 里是之前烧的网口版：

```text
$ python host/soc_generate.py --jtag --check-only "请用一句话介绍一下你自己。"
── 板子（JTAG）──
    线缆：firmware 0x0961，cpld 0xfffe
    IDCODE 0x23751093（xc7k480t）
    要重烧：经 JTAG 读不到 STAT 魔数 SOC1（没烧，或烧的是 1GbE 版 / 别的设计） → prebuilt/bit/top_jtag.bit
    pyjtag 烧 top_jtag.bit（top;COMPRESS=TRUE;UserID=0XFFFFFFFF;Version=2022.2 / 7k480tffg1156 2026/12/06 23:48:38）：DONE=1，13 s
    板上认出这颗 SoC（经 JTAG）
    DDR 校准完成（等了 1.0 s）
    DIFF in_0x002063A400 +0x279358 1024 B
    …（16 行 DIFF）
    权重抽查 16/16 处不一致（刚重烧过，DRAM 随 MIG 复位丢了）
── 整份重灌权重（762 MiB，JTAG 灌整份要几十分钟）──
      … 158 MiB（0.77 MB/s，还要约 13 分钟）
      …
      … 762 MiB（0.77 MB/s，还要约 0 分钟）
    权重 761.7 MiB 灌完，16.4 分钟
    灌完再抽查 16 处一致
    --check-only：到此为止
```

之后每次跑：

```text
$ tools/jtag_quickstart.sh "请用一句话介绍一下你自己。"
…
── 板子（JTAG）──
    板上认出这颗 SoC（经 JTAG）
    DDR 校准完成
    权重抽查 16 处一致
    清零：KV 每层前 128 格 × 56 块 + 中间张量 1536 KiB，共 15.5 MiB，20 s
    CPU 报到，程序版本 1
    逐个喂 18 个：1.3 s
── 生成 ──
我是AI助手，专注于帮助用户解决问题和提供支持。
── 生成 13 个 token（遇到停止 token），decode 平均 0.052 s/步，19.325 token/s ──
```

整条脚本（权重已在板上）约 25 秒，其中 20 秒是经 JTAG 清残留。

## 这份 bitstream 是什么

`prebuilt/bit/top_jtag.bit` 与 `top_eth.bit` 是同一颗 SoC：同一份 [`src/soc/`](../src/soc/) RTL、同一份
引导码（`prebuilt/sim/cpu_boot_rom.hex`）、同一份启动镜像与权重，区别只在主机通路：

* 顶层例化 BSCANE2（USER1 用户链）接 [`BscanAxiBridge`](../src/soc/BscanAxiBridge.v)，不例化以太网那一套。
* Vivado 2022.2，功能时钟 150 MHz，setup 余量 +0.213 ns、hold 余量 +0.027 ns。
* LUT 73.0%、块 RAM 68.9%。

与 `top_eth.bit` 一样，它由内部流程综合，综合脚本暂不开源。校验和在 `prebuilt/SHA256SUMS` 里。

## 结果不对时

| 现象 | 先看这个 |
| - | - |
| IDCODE 读到 `0x00000000`，烧录报 `JPROGRAM 后 INIT 一直为 0` | 板子没上电，或排线没插好 / 插反。线缆 firmware 照样读得出，所以“线缆认得出”不代表板子通了 |
| 线缆报 `Resource busy` | 有别的进程占着线缆，多半是 Vivado 硬件管理器留下的 `hw_server`，杀掉再来 |
| 烧完报“经 JTAG 还是读不到 SOC1” | 烧的是网口版 `top_eth.bit`。网口版没有 USER1 用户链，JTAG 读写一律不通 |
| 灌权重明显慢于 0.77 MB/s（比如 0.2 MB/s 以下） | 线缆插在 hub 或前面板口上，位槽速率会掉到四分之一。换主板后面的口直连 |
| `cpld 0xfffe` | 这根线缆一直这么报，实测不影响读写与速度，不用管 |
| 命令卡住 | 别按第二次 Ctrl-C。正在做 JTAG 事务时硬打断，线缆会卡在写得进、读不出的状态，只能拔插 |
| 生成的第一个 token 就不对 | 权重没灌对：`--jtag --check-only` 看抽查，不过就会整份重灌 |

其余现象与网口版相同，见 [`usage.md`](usage.md) 的“结果不对时”。
