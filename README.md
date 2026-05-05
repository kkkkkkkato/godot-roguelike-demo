# Godot Roguelike Demo

一个使用 **Godot 4** 制作的俯视角动作肉鸽原型。当前版本聚焦在“房间战斗手感闭环”：玩家在小地牢房间中移动、攻击、闪避、防反，击败多种敌人，拾取金币/回血/冷却球，并通过武器与被动道具改变战斗节奏。

项目仍处于原型阶段，重点不是完整内容量，而是验证动作手感、敌人可读性、武器差异和房间推进节奏。

## 当前内容

- 单主场景小地牢流程：`Scenes/DungeonScene.tscn`
- 玩家基础动作：
  - 移动
  - 普攻
  - 闪避
  - 防反
  - 破防处决
- 多种武器动作：
  - 普通剑：均衡弧形挥砍
  - 长枪：长距离窄向突刺，尖端更痛
  - 战斧：慢速高伤害、大范围强击退
  - 朴刀：宽扇面清怪
  - 短匕首：贴脸双刺，命中返还冷却
- 武器拾取规则：
  - 拾取新武器后，旧武器会掉在地上
  - 玩家可以靠近旧武器按交互键换回去
- 轻量成长道具：
  - 铁心：最大 HP +20，立即回复
  - 轻羽靴：闪避冷却降低
  - 磨刀石：当前武器伤害提高
  - 吸血戒：击杀回血
  - 锐眼护符：暴击率提高
  - 石肤符：减伤
  - 风羽：移动速度提高
- 敌人类型：
  - 近战兵
  - 远程兵
  - 盾兵
  - 冲刺兵
  - 小 Boss
- 战斗反馈：
  - 命中顿帧
  - 武器挥砍轨迹
  - 敌人受击白闪
  - 击退
  - 伤害数字
  - 敌人死亡爆散
  - 掉落物喷出、弹跳、磁吸拾取
- Boss 机制：
  - 红光攻击：需要闪避处理
  - 黄光攻击：防反/躲避后有输出窗口
  - 韧性条与破防处决提示
- UI：
  - 玩家 HP
  - 热度条
  - Boss HP 与韧性条
  - 小地图
  - 当前金币/提示文字
  - `Tab` 调试浮层

## 运行方式

### 1. 安装 Godot

推荐使用：

- Godot `4.6.x`

本项目当前使用 Godot 4.6.2 测试通过。

### 2. 导入项目

1. 打开 Godot
2. 点击 `Import`
3. 选择本项目根目录下的 `project.godot`
4. 点击 `Import & Edit`

### 3. 运行

在 Godot 编辑器中按：

```text
F5
```

主场景为：

```text
res://Scenes/DungeonScene.tscn
```

## 操作方式

| 操作 | 按键 |
| --- | --- |
| 移动 | `WASD` / 方向键 |
| 攻击 | `J` / 鼠标左键 |
| 防反 | `K` / 鼠标右键 |
| 闪避 | `Space` |
| 交互 / 拾取 / 购买 | `F` |
| 开始游戏 | `Enter` / `Space` |
| 调试面板 | `Tab` |
| 失败后重开 | `R` |

## 项目结构

```text
Scenes/
  DungeonScene.tscn        当前主场景
  Player.tscn              玩家场景
  Enemy.tscn               敌人场景
  UI/
    PlayerHUD.tscn         玩家血条与热度条
    BossHUD.tscn           Boss 血条与韧性条
    AffixIcon.tscn         状态图标控件

Scripts/
  DungeonScene.gd          房间流程、刷怪、奖励、商店、HUD 串联
  Player.gd                玩家动作、武器攻击、防反、闪避、处决
  Enemy.gd                 敌人 FSM、攻击意图、韧性、状态显示
  EquipmentDatabase.gd     武器与被动道具数据
  LootOrb.gd               红/蓝/黄掉落球与磁吸拾取
  CombatDirector.gd        敌人攻击令牌，控制围攻节奏
  HitstopManager.gd        顿帧管理
  CameraManager.gd         镜头跟随与轻量反馈
  StatusContainer.gd       状态容器
  Combat/ActionFrameData.gd 动作帧数据
  UI/                      HUD 相关脚本

Assets/
  External/                第三方素材
  Generated/               项目生成的角色、UI、特效素材

Shaders/
  HitFlash.gdshader        受击白闪 Shader
```

## 设计方向

当前项目已经从早期复杂卡牌构筑路线收敛为更直接的动作肉鸽方向：

1. 先让基础攻击、闪避、防反、敌人意图和命中反馈成立。
2. 再通过“实体武器 + 被动道具 + 房间奖励”提供即时变强。
3. 最后扩展成更接近《以撒的结合》《元气骑士》一类的房间式地牢探索。

短期优先级：

- 精简 `Player.gd` 中早期遗留的卡牌函数，让玩家逻辑更干净。
- 继续强化武器差异，让每把武器都有明确优势和风险。
- 增加 3 到 5 个更有辨识度的道具。
- 优化房间布局与障碍物，让战斗空间更有决策。
- 做更稳定的小地牢循环：战斗房、奖励房、商店房、Boss 房。

## 第三方素材与版权

项目中包含 Kenney Tiny Dungeon 素材，授权信息保留在：

```text
Assets/External/KenneyTinyDungeon/README_CREDITS.md
Assets/External/KenneyTinyDungeon/source/License.txt
```

其余 `Assets/Generated/` 下的素材为项目原型阶段生成或制作的占位资源。

## 开发状态

这是一个早期原型，不是完整游戏。仓库的价值主要在于：

- 验证 Godot 4 俯视角动作肉鸽基础框架
- 快速试武器动作手感
- 测试敌人攻击意图和房间节奏
- 为后续正式美术、关卡和道具系统打基础

