# 深夜雀庄 · 霓虹物语 (Neon Mahjong Parlor)

在霓虹雨夜的复古爵士酒馆深处，与各具性格的牌友围坐于绿绒麻将桌旁，享受一局纯粹而惬意的日式立直麻将。

## 游戏介绍

* **复古雀庄氛围与 3D 像素牌桌**：以深夜复古爵士酒馆大厅为背景，结合立体透视 3D 麻将桌、自动麻将机升牌槽、细腻圆角红木桌框与霓虹灯条；支持 **翡翠绿 / 琉璃蓝 / 琥珀黄 / 樱花粉** 四种麻将牌背颜色，并可在对局中随时热切换。
* **四人麻将 & 三人麻将（三麻）完整规则**：支持 **四人东 / 四人南 / 三人东 / 三人南** 四种赛制，涵盖完整日式立直麻将役种（含双倍役满）、精确符番计算、赤宝牌、食断、振听与流局规则；三麻完整支持 108 张牌山、35,000 点起手、禁吃、**拔北宝牌（Kita）** 与自摸损。
* **单机 AI 对战 & 局域网联机**：
  * 单机模式提供入门、标准、雀豪三档 AI 难度，四位性格迥异的角色拥有各自的打牌风格。
  * 局域网联机支持同网络下自动发现房间、4 位房号直连、指定 IP 连接与空位 AI 补位，断线后自动由 AI 接管不中断牌局。
* **贴心辅助与完整入门指南**：悬停手牌即可联动高亮桌面同种舍牌、副露与宝牌指示牌，并实时提示听牌待牌、剩余枚数以及无役 / 振听提醒；内置 6 页图文并茂的日式立直麻将入门指南、战绩统计与 45 役种图鉴。
* **角色动态演出与声乐氛围**：四位角色均配有独立表情动画、日语角色语音与满贯 / 役满专属特效演出；背景音乐随对局节奏在惬意爵士夜曲与立直高潮变奏间自然切换。
* **四语支持**：完整支持 **简体中文 / 繁體中文 / English / 日本語** 实时切换。

## 游戏下载

前往本仓库的 [Releases 页面](https://github.com/xuda-ye-math/Mahjong/releases)（查看最新 Release Tag）即可直接下载免安装单文件版：

* **Windows**：下载 `NeonMahjongParlor.exe`，双击即可运行。
* **Linux (`x86_64`)**：下载 `NeonMahjongParlor.x86_64`，赋予可执行权限后运行：

```bash
chmod +x NeonMahjongParlor.x86_64
./NeonMahjongParlor.x86_64
```

## 使用源码运行

适用于 Linux / macOS 环境，需预先安装 **Godot 4**（推荐 4.7+，确保 `godot` 命令可用）。下载或克隆源码后，在项目根目录执行：

```bash
git clone https://github.com/xuda-ye-math/Mahjong.git
cd Mahjong
godot --headless --path . --import --quit
godot --path .
```

首次运行先执行 `--import` 导入资源，之后直接运行 `godot --path .` 即可启动游戏。

## 致谢

感谢以下优秀开源项目的创作者与社区贡献：

* 麻将牌面矢量底稿：[FluffyStuff/riichi-mahjong-tiles](https://github.com/FluffyStuff/riichi-mahjong-tiles)（CC0 1.0 Public Domain）
* 像素字体：[TakWolf/fusion-pixel-font](https://github.com/TakWolf/fusion-pixel-font) 与 [TakWolf/ark-pixel-font](https://github.com/TakWolf/ark-pixel-font)（SIL Open Font License 1.1）
* 标题背景音乐：[Chill Lofi Inspired (Loop Edit) by omfgdude & qubodup](https://opengameart.org/content/chill-lofi-inspired-loop-edit)（CC0 1.0 Public Domain）
* 对战背景音乐：[Funky Hip-Hop Lofi Jam by OMFGDude](https://opengameart.org/content/funky-hip-hop-lofi-jam)（CC0 1.0 Public Domain）
* 立直 / 高潮背景音乐：[5 Action Chiptunes by Juhani Junkala](https://opengameart.org/content/5-chiptunes-action)（CC0 1.0 Public Domain）
