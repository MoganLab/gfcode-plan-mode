# gfcode-plan-mode

把“先讨论、确认后再修改”作为 gf pi 的一个会话模式。对照 Pi **v1.7.0** 的 `examples/extensions/plan-mode`；需要 gfcode **8ca9efb + [1353] 宿主改动**（本地 `~/git/gfcode2`）。只有 8ca9efb 不足以自动开始 Execute 或将 Refine 保存为用户消息。当前未发布。

## 安装与使用

确认 `gf pi --version` 使用上述宿主。从需要规划的项目运行：

```sh
gf pi link --local ~/git/gfcode-plan-mode
gf pi --plan
```

不加 `--local` 为用户级安装。`--plan` 从规划态开始；已有会话以当前活动分支最近的快照为准。`/plan` 手动切换并清空清单；`/todos` 查看进度。宿主没有扩展快捷键注册接口，请使用命令。开发验证平台为 macOS，未验证 Windows/Linux TUI。

规划时只向模型暴露原工具中的已知只读工具、受限 bash 和内置 `questionnaire`。模型通过宿主问卷澄清需求：问题、取消、`toolResult.details` 和交互窗口均由 gfcode 提供。非交互模式默认没有问卷，可显式 `--tools +questionnaire`；没有 UI 时不会等待用户。原本排除的工具不会被补回。Bash 只识别有限的命令和参数，组合命令各段都必须通过；这不是操作系统沙箱。

助手用 `Plan:` 和编号条目输出计划。**Execute** 恢复工具并自动启动执行；**Stay** 保留规划态等待下一条输入；**Refine** 以用户消息发送编辑后的非空补充。无 UI、取消、空编辑和无有效步骤均不自动执行。执行提示要求用 `[DONE:n]` 更新完成状态，最后一轮结算完成卡。

## 会话格式

沿活动叶使用 Pi v3 JSONL，不定义新 entry type。`custom/plan-mode` 不进入模型历史。下面是三个快照的 `data` 示例（不含会话 ID、路径、消息内容）：

```jsonl
{"enabled":false,"executing":false,"toolsBeforePlanMode":[],"todos":[]}
{"enabled":true,"executing":false,"toolsBeforePlanMode":["read","write"],"todos":[]}
{"enabled":false,"executing":true,"toolsBeforePlanMode":["read","write"],"todos":[{"step":1,"text":"Inspect README","completed":false}]}
```

`custom_message` 中的 `plan-todo-list` 是清单，`plan-mode-execute` 是执行边界，`plan-complete` 是完成卡。Refine 补充是 `message` / `role:user`，不是扩展卡片。规划/执行约束按当前状态注入系统提示，不把过期提示存入历史。跨客户端往返属于 P4，不以本仓库的恢复测试代替。

## 本地验证

```sh
cd ~/git/gfcode-plan-mode
gf test
gf fmt --check
gf check
```

测试仅在需要宿主库时从同级 `../gfcode2` 加载，使用假模型和临时会话，不读真实凭据。问卷集成用例让模型调用宿主工具、检查相同 toolCallId 的回答、产生计划并执行到完成。另在临时 HOME 和临时工作目录中实测 `gf pi link --local` 与 Google `zai-org/glm-5.2-maas` 非交互生成计划；真实模型不属于测试依赖。
