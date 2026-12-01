# 《花园路 B1》 (GameJam)

冷暗工业/地下铁路隧道风 **手绘 2D 透视舞台 + 2D HUD** 列车节奏游戏（Godot 4.6.3）。

## 当前版本特性

- **手绘主菜单、存档与设置系统**
  - 游戏启动进入手绘值班室主菜单（`scenes/main_menu.tscn`），含漂浮尘埃层、标题 Logo 与「开始游戏 / 继续 / 设置 / 退出」按钮。
  - **进度存档（`progress_store.gd`）**：无存档时「继续」呈锁定态并提示「暂无存档，请先开始游戏」；开始游玩后自动持久化至 `user://level_progress.json` 并解锁「继续」。关卡暂停与结算界均支持返回主菜单。
  - **全局设置面板（`settings_panel.gd`）**：支持主音量（实时作用于 Master 总线，保存至 `user://game_settings.json`）、音频偏移（ms）与 UI 动效开关（保存至 `user://feel_tuning.json`）。
- **手绘 2D 透视舞台与稳态演出（T1–T2 / 2D 回归）**
  - 完整手绘 2D 六层舞台（隧道与地面底图、两侧循环景物、手绘岔轨与透视枕木、手绘列车、扳道工操作台与 2D 物件层）。
  - 移除径向速度线与中心圆光晕，正常巡航时车体、固定背景、扳道工、操作台与 HUD 保持零抖动稳态。
  - 开场黄色栏子静态横跨前景轨道，点击右下红色启动按钮先播放 2D 抬杆打开动画，完全打开后再启动 BGM、计时与列车行驶；道中严格禁止出现黄色栏子。
  - 新增 **杂草撞碎压扁动效（`0.12s`）** 与 **悬崖接轨由近到远补桥擦除过渡（`0.28s`）**。
- **核心玩法、判定、镜像机制与引导（T6–T8 / 功能融合）**
  - 默认判定窗口 `±0.28s`，**转向按键判定优先**，若方向正确但底部 4 槽未对齐仍判失败（扣分、断连击、掉崖黑屏且 BGM 不中断），并明确区分「方向错 / 漏按 / 方向正确·槽位错」反馈。
  - **镜子门（`mirror`）与双生分身机制**：穿过镜子门翻转镜像奇偶态并在对称轨生成双生分身门，支持时间轴确定性还原。
  - **首班车分时段引导与开发者模式（`F4`）**：默认开启首班发车、转向、撞碎杂物与悬崖接轨分时段提示；按 `F4` 或点击顶栏按钮可随时切换开发者模式隐藏引导。
  - **底部 4 选轨槽自定义与独立提前量**：点击顶栏「槽位配置」可自由调换槽位顺序、切换内置贴图或导入本地图片；谱面节点支持独立配置选轨器目标提示提前量（`selector_lead_sec`）。
  - **独立节拍器与俯视轨道地图**：节拍器使用专用本体+摆针素材且仅在区间内显示；左上蓝框为仅在转向处弯折的俯视轨道地图。
  - **正式内置 BGM 与外部音频缓存**：内置 `leberch-mysterious-626022.mp3` 作为默认回退 BGM；外部导入音频自动按 SHA-256 哈希缓存至 `user://rail_music/`。
- **增强型内嵌制谱器（T5 / T7 / T9 / T10 / 融合升级）**
  - **五轨编辑**：转向元件轨、逻辑轨道轨、**画面三轨笔刷（左/中/右三轨并存动态远去生成）**、**轨道部件轨（杂草 `+50` / 蝙蝠 `-50` / 镜子门 `mirror`）**、**独立节拍器轨（可与悬崖共存且结束时间对齐、提前开启）**。
  - **从此试玩（Audition）与 4 关卡槽位原子读写**：可从时间轴任意位置一键退出编辑并立即开跑试玩（自动还原该时刻前的镜像与轨道状态）；支持 4 个关卡谱面槽位原子保存与读回。
  - **BGM 自动定长建谱**：导入项目内或外部 `.ogg` / `.wav` / `.mp3` 自动读取精确解码时长并生成等长空白谱面。
  - **自主透视控制工具**：可视化拖拽消失点、远端宽、近端宽，实时调节 2D 透视参数并持久化保存。

## 目录结构

- `game/`：Godot 4.6.3 游戏工程
  - `scenes/`：主菜单场景 (`main_menu.tscn`)、第一关主场景 (`level1_main.tscn`)
  - `scripts/menu/`：主菜单控制器 (`main_menu_controller.gd`)、全局设置弹窗 (`settings_panel.gd`)
  - `scripts/core/`：音频精准时钟与外部音频缓存 (`audio_clock.gd`)、存档读写 (`progress_store.gd`)、2D 透视配置与数学 (`perspective_math.gd`)、资源加载 (`asset_provider.gd`)、判定规则 (`judgment_rules.gd`)、统一手感调参配置 (`feel_tuning_config.gd`)
  - `scripts/data/`：谱面数据结构与校验/序列化 (`chart_data.gd`、`chart_loader.gd`、`asset_manifest_loader.gd`)
  - `scripts/level1/`：主控制器 (`level1_controller.gd`)、2D 透视舞台 (`world_stage_view.gd`)、2D 透视轨道切片与三轨笔刷 (`procedural_track_layer.gd`)、全程俯视轨道地图 (`map_tracker_control.gd`)、右侧下落谱面 (`rhythm_chart_control.gd`)、底部 4 选轨槽 (`track_slots_control.gd`)、独立节拍器 (`metronome_control.gd`)、内嵌制谱器 (`chart_editor_overlay.gd`)、实时调参面板 (`tuning_panel_control.gd`)、UI 动效 (`ui_animator.gd`)
  - `scripts/tools/`：Godot 无头自动化验收脚本（共 7 套）
  - `data/`：资源清单 (`asset_manifest.json`) 与第一关谱面 (`level1_chart.json`)
  - `assets/`：美术切图（含 `sprites/ui/main_menu/`、`sprites/props/prop_mirror_gate.png` 等）与音频目录（含默认内置 BGM `assets/audio/bgm/leberch-mysterious-626022.mp3`）
- `docs/`：策划设定、素材汇总、开发任务与版本更新文档
  - `01_游戏设定与素材信息汇总.md`
  - `02_一期单关开发任务与待办清单.md`
  - `03_玩法重构与制谱器升级任务表.md`
  - `04_主菜单与功能融合更新记录.md`
- `tools/`：美术切图辅助脚本（`export_main_menu.py`）
- `reference/`：策划图纸与美术参考图

## 快速运行与操作说明

使用 **Godot 4.6.3** 打开 `game/project.godot` 运行主场景（默认启动主菜单 `scenes/main_menu.tscn`）：

- **主菜单**：点击「开始游戏」进入第一关；有游玩记录后解锁「继续」；点击「设置」调整主音量、音频偏移与 UI 动效。
- **启动列车**：点击右下角红色按钮（等待开场黄色栏子完全抬起后自动发车计时）
- **拉杆选轨（唯一核心操作）**：键盘 `W/S`、`↑/↓`，或鼠标/触控上下拖动左侧蓝色拉杆（松手自动回中）
- **槽位自定义**：点击顶栏 **`槽位配置`**，可左右调换底部 4 槽顺序、切换内置贴图或导入本地图片
- **暂停 / 返回主菜单**：`Esc` / `P` 或点击左上角 `||` 暂停按钮（抬杆发车期间自动忽略），暂停与结算弹窗均支持返回主菜单
- **内嵌制谱器**：按 **`F2`** 或点击顶栏 **`制谱 F2`**
  - 拖动进度条实时预览任意时间点全场景状态（视频时间轴式确定性还原），支持「从此试玩」与 4 关卡槽位保存/读回
  - 快捷键：`Space` 播放/暂停、`←/→` 微调 ±0.05s、`Q`（左）/ `E`（右）+ `1~4`（槽位）打点
  - 点击 **`用 BGM 新建谱面`** 自动读取音频精确时长建空白谱面；点击 **`透视控制`** 实时拖拽消失点与 2D 透视参数
- **实时手感调参面板**：按 **`F3`** 或点击顶栏 **`调参 F3`**，可实时微调判定窗口、音符提前量、音频延迟偏移、拉杆回中时间/拖动阈值、镜头震动强度与节拍器参数
- **引导 / 开发者模式切换**：按 **`F4`** 或点击顶栏 **`开发模式 F4` / `首班引导 F4`**

## 自动化无头验收（Godot 4.6.3）

```powershell
godot --headless --path game --script res://scripts/tools/verify_milestone0.gd
godot --headless --path game --script res://scripts/tools/verify_level1_playable.gd
godot --headless --path game --script res://scripts/tools/verify_feel_and_ui.gd
godot --headless --path game --script res://scripts/tools/verify_v2_features.gd
godot --headless --path game --script res://scripts/tools/verify_v3_refactor.gd
godot --headless --path game --script res://scripts/tools/verify_main_menu.gd
godot --headless --path game --script res://scripts/tools/verify_merged_features.gd
```
