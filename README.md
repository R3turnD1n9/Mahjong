# 深夜雀庄 · 霓虹物语 (Neon Mahjong Parlor)

一款基于 **Godot 4** 打造的 **960×540 Hi-Bit 精细像素风**单机日式立直麻将游戏。

## 核心特性（M1 + M2 已完成）

* **Hi-Bit 像素麻将牌面与霓虹雀庄牌桌**：基于 CC0 开源的 `FluffyStuff/riichi-mahjong-tiles` 自动像素化生成 38 种牌面；梯形透视深红木桌框、抖动编织翡翠绿绒、左青右琥珀霓虹灯带光晕与赛博复古中央罗盘。
* **完整日式立直麻将规则内核与三档 AI** (`src/core/`)：支持全役种（含双倍役满）、精确符番结算、振听/食替/抢杠/途中流局、入门/标准/雀豪三档 AI 及角色牌风权重。
* **主题与对战背景音乐（CC0 开源）** (`src/audio/bgm_manager.gd`)：
  * 标题界面 Chill Lo-Fi 霓虹夜曲、对战轻快复古循环、立直时自动平滑淡入紧张变奏曲；角色发声时自动轻柔压低背景音乐。
* **角色个性语音与动态动画**：
  * 四位首发角色各配备 7 条贴合性格的日语语音（立直/碰/吃/杠/荣和/自摸/放铳），支持选人试听与局内语音开关。
  * 角色头像常态呼吸晃动、自信弹跳、紧张微颤动画，以及满贯以上/役满专属角色主题粒子（金星火/青电网/霓虹樱花/绯红蝶影）与霓虹速度线 Cut-in。
* **图文游戏指南、战绩统计、45 役种图鉴与牌谱保存** (`src/ui/guide_modal.gd`, `src/autoload/stats_manager.gd`)：标题界面内置 6 页可左右翻页的图文日式立直麻将入门指南（含实机对局与结算截图、牌型/鸣牌/立直/役种/宝牌像素图示，支持四语切换与方向键翻页）；完整记录对局战绩与已解锁役种收集进度，终局自动保存 JSON 牌谱到 `user://replays/`。
* **四国语言实时切换 & 默认最大化窗口/全屏**：语言顺序为 **简体中文 / 繁體中文 / English / 日本語**，配 `Ark Pixel 12px` 锐利像素字体（12px/24px/36px 整数倍锁定）；启动默认最大化窗口，全屏切回窗口时保持最大化状态，支持窗口尺寸自适应渲染，默认关闭出牌震动，并在场景切换时配备霓虹像素粒子过渡动画。
* **可扩展角色接口**：新增角色只需按 [docs/adding_characters.md](docs/adding_characters.md) 放入一个目录（含立绘、语音、四语台词与 AI 牌风），无需改代码。

## 运行与测试

```bash
# 启动独立可执行文件（无需安装 Godot，可拷贝到其他 x86_64 Linux 电脑直接运行）
./dist/NeonMahjongParlor.x86_64

# 重新导出单文件 Linux 可执行程序（内嵌全部资源 PCK）
godot --headless --path /data/projects/Mahjong --export-release "Linux" dist/NeonMahjongParlor.x86_64

# 源码直接启动游戏
godot --path /data/projects/Mahjong

# 运行核心规则 / 算番 / 完整 AI 对局无头测试
godot --headless --path /data/projects/Mahjong --script res://tests/run_tests.gd

# 运行实机 GUI 自动化 QA 测试
godot --path /data/projects/Mahjong res://tests/qa_live_gui.tscn
```

## 开源素材致谢

* 麻将牌面矢量底稿：[FluffyStuff/riichi-mahjong-tiles](https://github.com/FluffyStuff/riichi-mahjong-tiles) (CC0 1.0 Public Domain)
* 中日英繁像素字体：[TakWolf/ark-pixel-font](https://github.com/TakWolf/ark-pixel-font) (SIL Open Font License 1.1)
* 标题背景音乐：[Chill Lofi Inspired (Loop Edit) by omfgdude & qubodup](https://opengameart.org/content/chill-lofi-inspired-loop-edit) (CC0 1.0 Public Domain)
* 对战平缓背景音乐：[Funky Hip-Hop Lofi Jam by OMFGDude](https://opengameart.org/content/funky-hip-hop-lofi-jam) (CC0 1.0 Public Domain)
* 对战关键阶段 / 立直背景音乐：[5 Action Chiptunes by Juhani Junkala](https://opengameart.org/content/5-chiptunes-action) (CC0 1.0 Public Domain)
