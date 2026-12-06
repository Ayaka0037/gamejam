# 工作区规范与记忆（花园路 B1）

## 字体使用规范（强制）

本工程所有 UI 文本必须严格使用以下两套美术提供的内嵌字体，**严禁**使用 `SystemFont`（如 `STXingkai` / 华文行楷、`STKaiti` / 楷体、`Microsoft YaHei` 等）或自行引入其它风格不一致的字体：

1. **对话与常规界面字体（手绘圆体）**：**荆南圆体**
   - 主字体：`res://assets/fonts/KeinanMaruPopJP.ttf`
   - 回退链：`res://assets/fonts/KeinanPop.ttf` → `res://assets/fonts/SumrSans.ttf`
   - 适用范围：对话气泡/Galgame 对话框、主菜单、存档列表、确认弹窗、值班室与局内通用提示等非商店界面。
   - 公共入口：`psd_room_art.gd` 中的 `apply_font()` 已统一绑定该字体与回退链，子类可直接调用。

2. **商店字体（无衬线黑体）**：**立夏黑体**
   - 字体文件：`res://assets/fonts/SumrSans.ttf`
   - 适用范围：商店界面（`shop_overlay.gd` 及相关商品信息、价格与说明文本）。

## 存档界面排版规范

- 存档槽文字区域必须位于左侧装饰性纸片图标（`papers.png`，屏幕坐标 `x = 763..860`）**右侧**（`x >= 864`），**严禁遮挡左侧装饰性图样**。
- 排版与配色参照 PSD 原层 `B81.png`（文字色 `#ddd1bc` 暖米色，左对齐分列显示存档名称/时间/得分，右侧展示关卡位置/B1 徽章且与文字互不重叠）。
