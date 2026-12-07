# JTAG 快速上手（图文版）

只用一根 JTAG 线缆，五步跑到板上出字。本文只讲怎么做。各步骤的细节与排错在 [`jtag.md`](jtag.md)。

![五步总览](img/jtag_steps.svg)

## 准备

| 要什么 | 说明 |
| - | - |
| 板子 | Kintex-7 xc7k480t 加速卡（[`setup.md`](setup.md)“板卡”一节那块）和它的电源 |
| JTAG 线缆 | Xilinx Platform Cable USB II（DLC10），带 14 针 2 mm 排线 |
| 主机 | Linux，Python 3.9 以上，有 `sudo` 权限 |

不需要网线，不需要 Vivado。

## 第 1 步：接线、上电

![JTAG 头的位置](img/jtag_header.jpg)

1. 找到板子正面左上角的 JTAG 头（上图 ①）。
2. 把线缆的排线插到 JTAG 头上，排线的红边对着 1 脚。
3. 线缆的 USB 插到主机上，用主板后置的 USB 口，不要经过 hub。
4. 给板子上电。

![接好之后的样子](img/jtag_setup.jpg)

接好后应该是上图的样子。**确认线缆的状态灯（②）是绿色**。如果是橙色或者不亮，说明板子没上电或者排线没插好，回到第 2、4 小步重新检查。

## 第 2 步：拿代码、装依赖

```bash
git clone https://github.com/leonshift/gmp.git
cd gmp
git lfs pull                       # 下载权重 data/weights.npz（约 800 MB）
pip install numpy pyusb
```

## 第 3 步：线缆授权

```bash
sudo cp tools/pyjtag/60-xilinx-usb.rules /etc/udev/rules.d/
sudo udevadm control --reload-rules && sudo udevadm trigger
```

然后**把线缆的 USB 拔下来，重新插上**。

检查一下：

```bash
lsusb | grep 03fd                  # 能看到一行 Xilinx 就对了
```

## 第 4 步：第一次跑

```bash
tools/jtag_quickstart.sh
```

![第一次跑的输出](img/jtag_term_first.svg)

第一次跑脚本会自己烧录 FPGA、把权重灌进板子，大约 17 分钟。等它跑完就行，**中途不要按 Ctrl-C**。

## 第 5 步：出字

灌完权重以后，脚本会接着跑推理并打印回答。之后每次再跑，大约 25 秒就能出字：

![之后每次跑的输出](img/jtag_term_run.svg)

换一句话问：

```bash
tools/jtag_quickstart.sh "今天天气怎么样？"
```

纯续写（不按对话模板），最多生成 32 个 token：

```bash
CHAT=0 MAX_NEW=32 tools/jtag_quickstart.sh "今天天气不错，我们去"
```

只要板子不断电，权重会一直留在板子里，下次直接从第 5 步开始。板子断过电的话，再跑一次脚本，它会自动重新做第 4 步。

## 卡住了

| 看到什么 | 怎么办 |
| - | - |
| `IDCODE 不是 xc7k480t`，或者读到 `0x00000000` | 给板子上电；重新插排线，红边对 1 脚 |
| `线缆或器件不对`、`Resource busy` | 关掉 Vivado；执行 `pkill hw_server` 再跑 |
| `data/ 校验不过` | 执行 `git lfs pull` 再跑 |
| `hw_server 在跑` | 执行 `pkill hw_server` 再跑 |
| 灌权重时速度低于 0.5 MB/s | 线缆换到主板后置 USB 口 |
| 命令卡住不动 | 等着，不要连按两次 Ctrl-C；实在不动就拔插线缆的 USB，再跑一次 |

其余情况看 [`jtag.md`](jtag.md) 的“结果不对时”。
