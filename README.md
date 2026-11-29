# 《花园路 B1》 (GameJam)

冷暗工业/地下铁路隧道风伪 3D 列车节奏游戏（Godot 4.6）。

## 目录结构

- `game/`：Godot 4.6 游戏工程
  - `scenes/level1_main.tscn`：第一关主场景
  - `scripts/core/`：音频精准时钟、透视投影、资源加载、判定规则、统一手感调参配置 (`FeelTuningConfig`)
  - `scripts/data/`：谱面数据结构与校验/序列化 (`ChartData`、`ChartLoader`)
  - `scripts/level1/`：主控制器、伪 3D 舞台、全程轨迹地图、程序化轨道切片与转向示意层、全局列车动态体验、内嵌制谱器 (`ChartEditorOverlay`)、悬崖/补道节拍器 (`MetronomeControl`)、UI 动效 (`UiAnimator`)、运行时调参面板 (`TuningPanelControl`)
  - `scripts/tools/`：Godot 无头自动化验收脚本
  - `data/`：资源清单 (`asset_manifest.json`) 与第一关谱面 (`level1_chart.json`)
  - `assets/`：美术切图与音频目录
- `docs/`：策划设定、素材汇总与开发任务文档
  - `01_游戏设定与素材信息汇总.md`
  - `02_一期单关开发任务与待办清单.md`
- `reference/`：策划图纸与美术参考图

## 快速运行与操作说明

使用 **Godot 4.6** 打开 `game/project.godot` 并运行主场景即可：

- **启动列车**：点击右下角红色按钮
- **拉杆选轨（唯一核心操作）**：键盘 `W/S`、`↑/↓`，或鼠标/触控上下拖动左侧蓝色拉杆（选后自动回中）
- **暂停**：`Esc` / `P` 或点击左上角暂停按钮
- **内嵌制谱器**：按 **`F2`** 或点击顶栏 `制谱 F2`
  - 拖动进度条实时预览任意时间点全场景状态（视频时间轴式确定性还原）
  - 一键添加元件，或使用快捷键 `Q`（左）/ `E`（右）+ `1~4`（槽位）打点，`Space` 播放/暂停，`←/→` 微调 ±0.05s
  - 内置轨道自动笔刷，可刷入直轨/左弯/右弯/悬崖/补道段落并保存写回 `data/level1_chart.json`
- **悬崖/补道节拍器**：进入悬崖或补道段落前提前 2 拍（可调）自动淡入唤醒并同步强弱提示音
- **实时手感调参面板**：按 **`F3`** 或点击顶栏 `调参 F3`，可实时微调判定窗口、音符提前量、音频延迟偏移、拉杆回中时间/拖动阈值、震动/速度线/车身摇晃强度、节拍器与 UI 动画参数

## 自动化无头验收（Godot 4.6）

```powershell
godot --headless --path game --script res://scripts/tools/verify_milestone0.gd
godot --headless --path game --script res://scripts/tools/verify_level1_playable.gd
godot --headless --path game --script res://scripts/tools/verify_feel_and_ui.gd
godot --headless --path game --script res://scripts/tools/verify_v2_features.gd
```
