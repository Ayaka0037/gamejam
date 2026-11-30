# 《花园路 B1》 (GameJam)

冷暗工业/地下铁路隧道风 **手绘 2D 透视舞台 + 2D HUD** 列车节奏游戏（Godot 4.6.3）。

## 当前版本特性（原版 2D 舞台回归 + 玩法与制谱器升级）

- **手绘 2D 透视舞台与稳态演出（T1–T2 / 2D 回归）**
  - 恢复原版手绘 2D 六层舞台（隧道与地面底图、两侧循环景物、手绘岔轨与透视枕木、手绘列车、扳道工操作台与 2D 物件层），移除偏离参考图的 3D 舞台与 `SubViewport`。
  - 彻底移除径向速度线与中心圆光晕，正常巡航时车体、固定背景、扳道工、操作台与 HUD 保持零抖动稳态。
  - 开场黄色栏子静态横跨前景轨道，点击右下红色启动按钮先播放 2D 抬杆打开动画，完全打开后再启动 BGM、计时与列车行驶；道中严格禁止出现黄色栏子。
  - 在 2D 舞台上接入转向回中演出、左/中/右三轨道画面笔刷叠加以及杂草/蝙蝠轨道部件透视推进。
- **核心玩法、判定与 HUD（T6–T8）**
  - 默认判定窗口放宽至 `±0.28s`，修复音频偏移与输入采样同步；**转向按键判定优先**，若方向正确但底部 4 槽未对齐仍判失败（扣分、断连击、掉崖黑屏且 BGM 不中断），并明确区分「方向错 / 漏按 / 方向正确·槽位错」反馈。
  - **底部 4 选轨槽自定义**：点击顶栏「槽位配置」可自由调换槽位顺序、切换内置贴图或导入本地图片（带 36×36 实时缩略图预览与持久化/重置），循环指针始终按屏幕位置 `1→2→3→4` 高亮推进。
  - **独立节拍器与俯视轨道地图**：右侧谱面底部 4 格键位素材归位，节拍器改用专用本体+摆针素材且仅在区间内显示；左上蓝框升级为仅在转向处弯折的俯视轨道地图，使用真实素材追踪点。
- **增强型内嵌制谱器（T5 / T7 / T9 / T10）**
  - **五轨编辑**：转向元件轨、逻辑轨道轨、**画面三轨笔刷（左/中/右三轨并存动态远去生成）**、**轨道部件轨（杂草 `+50` / 蝙蝠 `-50` 等，按轨道碰撞加减分，分值可调）**、**独立节拍器轨（可与悬崖共存且结束时间对齐、提前开启）**。
  - **BGM 自动定长建谱**：导入项目内或外部 `.ogg` / `.wav` / `.mp3` 自动读取精确解码时长并生成等长空白谱面。
  - **自主透视控制工具**：可视化拖拽消失点、远端宽、近端宽，并实时调节 2D 透视消失点高度、近远端宽度、统一退行速度与物件缩放，支持持久化保存与恢复默认。

## 目录结构

- `game/`：Godot 4.6.3 游戏工程
  - `scenes/level1_main.tscn`：第一关主场景
  - `scripts/core/`：音频精准时钟 (`audio_clock.gd`)、2D 透视配置与数学 (`perspective_math.gd`)、资源加载 (`asset_provider.gd`)、判定规则 (`judgment_rules.gd`)、统一手感调参配置 (`feel_tuning_config.gd`)
  - `scripts/data/`：谱面数据结构与校验/序列化 (`chart_data.gd`、`chart_loader.gd`、`asset_manifest_loader.gd`)
  - `scripts/level1/`：主控制器 (`level1_controller.gd`)、2D 透视舞台 (`world_stage_view.gd`)、2D 透视轨道切片与三轨笔刷 (`procedural_track_layer.gd`)、全程俯视轨道地图 (`map_tracker_control.gd`)、右侧下落谱面 (`rhythm_chart_control.gd`)、底部 4 选轨槽 (`track_slots_control.gd`)、独立节拍器 (`metronome_control.gd`)、内嵌制谱器 (`chart_editor_overlay.gd`)、实时调参面板 (`tuning_panel_control.gd`)、UI 动效 (`ui_animator.gd`)
  - `scripts/tools/`：Godot 无头自动化验收脚本（共 5 套）
  - `data/`：资源清单 (`asset_manifest.json`) 与第一关谱面 (`level1_chart.json`)
  - `assets/`：美术切图与音频目录（注：正式 BGM `assets/audio/bgm/level1_bgm.ogg` 及 5 项可选音效待补齐，缺失时自动启用内置后备音频）
- `docs/`：策划设定、素材汇总与开发任务文档
  - `01_游戏设定与素材信息汇总.md`
  - `02_一期单关开发任务与待办清单.md`
  - `03_玩法重构与制谱器升级任务表.md`
- `reference/`：策划图纸与美术参考图

## 快速运行与操作说明

使用 **Godot 4.6.3** 打开 `game/project.godot` 运行主场景，或直接运行导出的 Windows 可玩版压缩包：

- **启动列车**：点击右下角红色按钮（等待开场黄色栏子完全抬起后自动发车计时）
- **拉杆选轨（唯一核心操作）**：键盘 `W/S`、`↑/↓`，或鼠标/触控上下拖动左侧蓝色拉杆（松手自动回中）
- **槽位自定义**：点击顶栏 **`槽位配置`**，可左右调换底部 4 槽顺序、切换内置贴图或导入本地图片
- **暂停**：`Esc` / `P` 或点击左上角 `||` 暂停按钮（抬杆发车期间自动忽略）
- **内嵌制谱器**：按 **`F2`** 或点击顶栏 **`制谱 F2`**
  - 拖动进度条实时预览任意时间点全场景状态（视频时间轴式确定性还原）
  - 快捷键：`Space` 播放/暂停、`←/→` 微调 ±0.05s、`Q`（左）/ `E`（右）+ `1~4`（槽位）打点
  - 点击 **`用 BGM 新建谱面`** 自动读取音频精确时长建空白谱面；点击 **`透视控制`** 实时拖拽消失点与 2D 透视参数
- **实时手感调参面板**：按 **`F3`** 或点击顶栏 **`调参 F3`**，可实时微调判定窗口、音符提前量、音频延迟偏移、拉杆回中时间/拖动阈值、镜头震动强度与节拍器参数

## 自动化无头验收（Godot 4.6.3）

```powershell
godot --headless --path game --script res://scripts/tools/verify_milestone0.gd
godot --headless --path game --script res://scripts/tools/verify_level1_playable.gd
godot --headless --path game --script res://scripts/tools/verify_feel_and_ui.gd
godot --headless --path game --script res://scripts/tools/verify_v2_features.gd
godot --headless --path game --script res://scripts/tools/verify_v3_refactor.gd
```
