# 被修改的组件与参数

每个角色资源包（`default_package/BundleFiles/*.r`）中，挂在 **GameObject `SkillCamera`** 上的相机/虚化控制 `MonoBehaviour`：

| 参数 | 含义(推断) | 原值(示例 qfmym) | V2 改为 |
|---|---|---|---|
| void_distance | 距离淡出阈值 | 0.85 | 0 |
| hide_distance | 完全隐藏距离 | 0.30 | 0 |
| void_npc_distance | NPC 距离 | 2.0 | 0 |
| void_npc_radius | NPC 半径 | 3.5 | 0 |
| voidNpcRadius | NPC 半径(备用) | 4.0 | 0 |
| void_coefficient | 淡出系数 | 2 | 0 |
| void_start_angle | 开始淡出俯仰角 | -48 | -360 |
| void_npc_angle | NPC 俯仰角 | -50 | -360 |
| void_start_angle_mount | 骑乘开始角 | -58 | -360 |
| void_max_angle | 最大俯仰角(相机限位) | -58 | **保留** |
| void_max_angle_mount | 骑乘最大角 | -70 | **保留** |
| hidenFx | 需隐藏的特效对象引用列表 | 引用/空 | 清空 [] |

不改动：`coefficient`、`radius`、`m_damping`、`damplingTime`、`useLookAt`、`applyCollision`、`cameraDebug` 等。

> 说明：还存在另一个 43 字段组件（含 `hidenFx` 引用列表），补丁会清空其非空 `hidenFx`。两者共同作用关闭“压镜头淡出”。
