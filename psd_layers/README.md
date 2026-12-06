# PSD 图层解包目录（供后续对话与开发复用）

本目录存放已从原始 PSD 解包出的全部分层 PNG（按非透明内容紧裁切）、图层元数据清单与缩略图总览。  
位于 Godot 工程目录 `gamejam/` 之外，不会被 Godot 自动导入或打入 `.pck`。

## 目录结构

1. **`IMG_3661/`** — 来自 `IMG_3661.psd`（主菜单原稿，画布 `4501×2285`，共 **46** 个像素图层）
   - `manifest.json`：所有图层/组的序号、名称、分组路径、可见性、透明度、混合模式、原始画布 `content_bbox` 与对应 PNG 文件名
   - `contact_sheet.png`：全部图层带序号缩略图总览
   - `layers/`：逐层透明底 PNG（`{序号}_{图层名}.png`）

2. **`1010/`** — 来自 `1010.psd`（值班室 & UI 合集，画布 `4501×2285`，共 **98** 个像素图层）
   - `manifest.json`：图层元数据与原始画布坐标清单
   - `contact_sheet.png`：全部图层带序号缩略图总览
   - `layers/`：逐层透明底 PNG（`{序号}_{图层名}.png`）

## 使用建议

- 查找素材时，可先看 `contact_sheet.png` 或搜索 `manifest.json` 中的 `name` / `group_path`。
- 需要放回原画布对齐时，使用 `manifest.json` 中的 `content_bbox`（`[left, top, right, bottom]`，基于 `4501×2285` 原画布坐标）。
- 如需接入游戏，请按目标分辨率缩放后复制到 `gamejam/assets/paint_v2/` 或 `gamejam/assets/paint/`，切勿直接将整包原图放入 `gamejam/`。
