# gfcode-plan-mode

把“先讨论、确认后再修改”作为 gf pi 的一个会话模式。对照 Pi **v1.7.0** 的 `examples/extensions/plan-mode`；需要含结束回调续轮修正的 gfcode **`edb7ccf`**（两条基本交接链的最低验收基线）；fork 后编辑隐藏卡片需要宿主修正 **`b0656f8`**。只安装同版本号的 Goldfish 并不保证 `gf pi` 加载了这份宿主代码。Plan Mode 只在会话内切换规划和执行，不实现 Blueprint 的阶段、依赖或验证门。当前未发布。

## 安装与使用

确认 `gf pi --help` 首行括号里的宿主路径指向上述版本；本地源码启动方式见[验收记录](ACCEPTANCE.md)。从需要规划的项目运行：

```sh
gf pi link --local ~/git/gfcode-plan-mode
gf pi --plan
```

不加 `--local` 为用户级安装。`--plan` 从规划态开始；已有会话以当前活动分支最近的快照为准。`/plan` 手动切换并清空清单；`/todos` 查看进度。gf 没有扩展快捷键注册接口，请使用命令；Pi 原扩展支持 Ctrl+Alt+P。开发验证平台为 macOS，未验证 Windows/Linux TUI。

规划时只向模型暴露原工具中的已知只读工具、受限 bash 和内置 `questionnaire`。模型通过宿主问卷澄清需求：问题、取消、`toolResult.details` 和交互窗口均由 gfcode 提供。TUI 默认启用宿主问卷；非交互模式默认没有问卷，可显式 `--tools +questionnaire`；没有 UI 时不会等待用户。原本排除的工具不会被补回。Bash 只识别有限的命令和参数，组合命令各段都必须通过；这不是操作系统沙箱。

助手用 `Plan:` 和编号条目输出计划。**Execute** 恢复工具并自动启动执行；**Stay** 保留规划态等待下一条输入；**Refine** 以用户消息发送编辑后的非空补充。无 UI、取消、空编辑和无有效步骤均不自动执行。使用含 TUI 续轮结算修复的宿主时，Execute 期间输入框上方会显示与普通模式相同的 `Working` 动画，同时保留待办清单。完成或中止后动画消失，即使还有未完成的步骤。执行提示要求用 `[DONE:n]` 更新完成状态，最后一轮结算完成卡。

## 会话格式

沿活动叶使用 Pi v3 JSONL，不定义新 entry type。`custom/plan-mode` 不进入模型历史。下面是三个快照的 `data` 示例（不含会话 ID、路径、消息内容）：

```jsonl
{"enabled":false,"executing":false,"toolsBeforePlanMode":[],"todos":[]}
{"enabled":true,"executing":false,"toolsBeforePlanMode":["read","write"],"todos":[]}
{"enabled":false,"executing":true,"toolsBeforePlanMode":["read","write"],"todos":[{"step":1,"text":"Inspect README","completed":false}]}
```

`custom_message` 中的 `plan-todo-list` 是清单，`plan-mode-execute` 是执行边界，`plan-complete` 是完成卡。Refine 补充是 `message` / `role:user`，不是扩展卡片。gf 插件按当前状态注入系统提示，不把自身的提示存入历史。Pi 原扩展会保存隐藏的 `plan-mode-context`；gf 也会将它投影给模型，`display:false` **不**表示排除上下文。两条交接链及修正后的 fork 隐藏卡片投影均已实跑，详见[兼容矩阵与复现命令](ACCEPTANCE.md)。

## 本地验证

```sh
cd ~/git/gfcode-plan-mode
gf test
gf fmt --check
gf check
```

测试仅在需要宿主库时从同级 `../gfcode2` 加载，使用假模型和临时会话，不读真实凭据。问卷集成用例让模型调用宿主工具、检查相同 toolCallId 的回答、产生计划并执行到完成。另在临时 HOME 和临时工作目录中实测 `gf pi link --local` 与 Google `zai-org/glm-5.2-maas` 非交互生成计划；真实模型不属于测试依赖。
