# PSD 预览与关键图层缓存索引（`psd_previews_cache/`）

本目录缓存了 `C:\Users\tqiao\Downloads\` 下全部 7 个原始 PSD 的合成预览图（宽 ≤ 1600px）、顶层隐藏图层预览以及关键嵌套分组渲染图，配合 `manifest.json` 和 `details/details_index.json` 使用，后续对话直接看 PNG 即可，无需再次解析原始大体积 PSD。

> 位于 `d:\Codes\gamejam\psd_layers\psd_previews_cache\`（Godot 工程 `gamejam/` 之外，不会进入 `.pck`）。

## 关于“第四关”的排查结论

- **全部 7 个 PSD 及历史解包目录（`1010/`、`IMG_3661/`）中均无独立的“第四关”玩法设计或关卡美术图层组。**
- 唯一出现“第 4 关”线索的地方，是 **主页顶部下拉选关条（`选择关卡`）中的 4 个圆形编号按钮 `(1) (2) (3) (4)`**：
  - 见 `最后的主页.psd` 顶层组 `[33]` → 缓存图：`details/03_home_dropdown.png`
  - 以及旧版解包 `d:\Codes\gamejam\psd_layers\1010\contact_sheet.png`（图层 `046`~`048`）
- `主要看第三大关相对位置.psd` 中的黑板 `第1关 / 第2关 / 第3关` 指的是 **第三大关内部的 3 个子关**（1 跳房子、2 拖动、3 点击变化循环）。

## 7 个 PSD 总览与缓存路径

| 编号 | 原始 PSD | 画布尺寸 | 内容归属 | 合成预览图 |
| --- | --- | --- | --- | --- |
| 01 | `主要看第三大关相对位置.psd` | 4501×2285 | 值班室底图 + **第三大关**（3 子关：跳房子 / 拖动 / 点击循环 + 进度条 + 提示） | `01_主要看第三大关相对位置_composite.png` |
| 02 | `对.psd` | 1323×959 | **第一大关**（列车扳道切轨基础原稿） | `02_对_composite.png` |
| 03 | `最后的主页.psd` | 4501×2285 | **值班室主页 / Hub**（含商店、电话、设置、主创与 `(1)(2)(3)(4)` 下拉选关条） | `03_最后的主页_composite.png` |
| 04 | `最后车.psd` | 1323×959 | **第一大关进阶 + 结算界面**（手臂 7 帧、拼接轨道、玫瑰效果、指引、小票结算 A/B/D） | `04_最后车_composite.png` |
| 05 | `第二大关.psd` | 1323×959 | **第二大关**（列车节奏音游 + 隐藏组：车门、车门内部、对话框、三组下车乘客） | `05_第二大关_composite.png` |
| 06 | `车车车.psd` | 4200×2908 | **列车场景元件库**（青色故障门+消失帧、小猫 1~4 帧、玫瑰障碍与撞痕、信号灯、草丛/悬崖/循环草地） | `06_车车车_composite.png` |
| 07 | `车车车。！.psd` | 1323×959 | **第一大关早期批注草图**（在 `对.psd` 上叠画门拱、黄线、红草及右上角“预期”示意） | `07_车车车。！_composite.png` |

## 关键嵌套/隐藏分组缓存（`details/`）

- **第三大关子关（来自 `主要看第三大关相对位置.psd`）**：
  - `details/01_level3_sub_00.png` — 背景（玩中渐变至青色）
  - `details/01_level3_sub_01.png` — `1，跳房子`（挑战：走到路的尽头！）
  - `details/01_level3_sub_02.png` — `2，拖动`（拖过去试试？）
  - `details/01_level3_sub_03.png` — `3，点击一下变一下，最后3帧循环`
  - `details/01_level3_sub_04.png` — `标关与进度条示意`（第1关/第2关/第3关 + 进度条）
  - `details/01_hint_popup.png` — `点提示之后出现`
- **主页选关与主创（来自 `最后的主页.psd`）**：
  - `details/03_home_dropdown.png` — `选择关卡` 下拉条（含 **`1 / 2 / 3 / 4`** 四个圆形关卡按钮）
  - `details/03_home_credits_and_reuse.png` — 主创与复用对话框组
- **第二大关隐藏素材（来自 `第二大关.psd`）**：
  - `details/05_level2_hidden_all.png` — 隐藏组总览（车门、车门内部、回弹对话框、三组下车乘客）
  - `details/05_level2_hidden_00.png` ~ `03.png` — 逐层拆分图
- **列车场景隐藏元件（来自 `车车车.psd`）**：
  - `details/06_car_group_05_rose_and_damage.png` — 玫瑰障碍（不撞+100/撞了-75）与车体撞痕
  - `details/06_car_group_08_group_08.png` — 绿灯信号杆
  - `details/06_car_group_10_grass_and_loop.png` — 立着的草 & 无限循环过渡草地
  - `details/06_car_gate_hidden_01.png` ~ `03.png` — 青色故障门明灭光效与消失 1/2 帧

## 元数据文件

- `manifest.json`：7 个 PSD 的完整递归图层树（名称、可见性、类型、bbox）与缓存路径索引，以及既有 `psd_layers/` 目录清单。
- `details/details_index.json`：`details/` 下所有关键分组图的索引。
