# Plan Mode 测试导览

从插件根运行 `gf test tests/gfcode/plan-mode/`。这组测试不启动 Pi，也不需要凭据。

- `rules-test.scm`：命令白名单、计划提取和完成标记。
- `restore-test.scm`：快照、活动分支与执行边界。
- `lifecycle-test.scm`：模拟 UI 选择、取消和 Refine 调度。
- `questionnaire-test.scm`：宿主工具调用、答案回传及 Execute 续轮。
- `continuation-test.scm`：自动续轮、等待输入、取消、重复事件和无进展。
- `working-test.scm`：虚拟终端中三步连续执行、一次完成及 Working 状态。

真实客户端回放独立于单元测试，见[验收记录](../../../ACCEPTANCE.md)。
