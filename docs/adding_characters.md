# 添加新角色指南 / Adding New Characters

《深夜雀庄 · 霓虹物语》通过 `CharacterRegistry` 自动扫描角色目录，**无需修改任何游戏代码**即可新增角色（支持 4 种语言、专属配色、表情差分与 AI 牌风）。

## 1. 放置位置

* **内置角色**：`res://data/characters/<角色ID>/character.json`
* **外部扩展/Mod 角色**：`user://characters/<角色ID>/character.json`（运行期自动发现并合并；若 ID 与内置角色一致则覆盖内置定义）

## 2. 目录结构示例

```text
data/characters/kaguya/
├── character.json
├── half.png              # 建议 148x256 px（Cut-in 半身像素立绘）
├── avatar_neutral.png    # 建议 64x64 px（常态头像）
├── avatar_confident.png  # 建议 64x64 px（听牌/立直/和牌表情）
└── avatar_sweat.png      # 建议 64x64 px（被立直/放铳表情）
```

## 3. `character.json` 字段说明

```json
{
  "id": "kaguya",
  "names": { "zh_CN": "...", "en": "...", "ja": "...", "zh_TW": "..." },
  "titles": { "zh_CN": "...", "en": "...", "ja": "...", "zh_TW": "..." },
  "bios": { "zh_CN": "...", "en": "...", "ja": "...", "zh_TW": "..." },
  "accent_color": "#80ffdb",
  "secondary_color": "#5390d9",
  "vfx_theme": "amber_sparks",
  "assets": {
    "portrait_half": "half.png",
    "avatars": {
      "neutral": "avatar_neutral.png",
      "confident": "avatar_confident.png",
      "sweat": "avatar_sweat.png"
    }
  },
  "voices": {
    "riichi": "riichi.ogg",
    "pon": "pon.ogg",
    "chi": "chi.ogg",
    "kan": "kan.ogg",
    "ron": "ron.ogg",
    "tsumo": "tsumo.ogg",
    "deal_in": "deal_in.ogg"
  },
  "ai_profile": {
    "call_tendency": 0.45,
    "defense_bias": 0.55,
    "flush_weight": 0.35,
    "dama_bias": 0.25,
    "riichi_aggression": 0.65
  },
  "lines": {
    "riichi": { "zh_CN": "...", "en": "...", "ja": "...", "zh_TW": "..." },
    "ron": { "zh_CN": "...", "en": "...", "ja": "...", "zh_TW": "..." },
    "tsumo": { "zh_CN": "...", "en": "...", "ja": "...", "zh_TW": "..." },
    "pon": { "zh_CN": "...", "en": "...", "ja": "...", "zh_TW": "..." },
    "chi": { "zh_CN": "...", "en": "...", "ja": "...", "zh_TW": "..." },
    "kan": { "zh_CN": "...", "en": "...", "ja": "...", "zh_TW": "..." },
    "deal_in": { "zh_CN": "...", "en": "...", "ja": "...", "zh_TW": "..." }
  }
}
```

* `assets` 中的路径既可以是相对当前角色目录的文件名（如 `"half.png"`），也可以是 `res://...` 路径。
* 游戏启动后 `CharacterRegistry.reload_all()` 会自动注册该角色，并立即出现在标题选人界面与 AI 对手池中。
