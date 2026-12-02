# gfcode-plan-mode

[gfcode](https://github.com/MoganLab/gfcode) 的规划模式**外部插件**，用 Goldfish Scheme 实现。需要先确定改动范围时，让助手在当前会话中只读调查、澄清需求并列出计划。选中 **Execute** 后，助手才恢复原有工具，按计划执行；不需要把计划复制到另一个会话。

## 安装

在要使用插件的项目目录中运行：

```bash
gf pi install --local https://github.com/MoganLab/gfcode-plan-mode.git
gf pi --plan
```

省略 `--local` 即安装到用户级，供多个项目使用。要开发插件，可用 `gf pi link --local ~/git/gfcode-plan-mode` **代替** `install`，让宿主直接加载本地源码。

## 用法

### TUI：先看计划，再决定是否执行

启动 `gf pi --plan` 后，状态栏显示 `⏸ plan`。例如，输入「梳理配置文件的读取顺序，列出合并重复逻辑的步骤」。助手可以读代码，必要时通过宿主问卷澄清需求，但不能使用写入或编辑工具。它给出 `Plan:` 和编号步骤后，可以选择：

| 菜单选项 | 结果 |
| --- | --- |
| **Execute the plan (track progress)** | 恢复进入规划前的工具，立即执行。正常结束一轮时，若有新勾选的步骤且还有待办，自动开始下一轮，不必输入“继续”。 |
| **Stay in plan mode** | 保留计划，等待下一条输入，不启动执行。 |
| **Refine the plan** | 打开编辑器，将非空补充作为用户消息发送，继续只读规划。取消或留空不会启动新一轮。 |

已有会话中也可以直接使用斜杠命令：

```text
/plan     切换规划模式，并清空当前清单
/todos    查看当前计划的步骤和完成情况，不改变模式
```

**清单表示进度，`Working` 表示活动。** 助手需要用户输入时，可发起问卷；若用文字提问，则在回复里另起一行写 `[WAIT]`，本轮结束后等待用户回答。计划全部完成、用户按 Esc 中止、模型异常结束或本轮没有新增完成项时，都不会自动启动下一轮。暂停时保留未完成清单，可在同一会话中继续。执行时保持 `Working` 需要包含 [gfcode #109](https://github.com/MoganLab/gfcode/pull/109) 修复的宿主。

### CLI：只输出计划

```bash
gf pi --plan --print '梳理配置文件的读取顺序，给出编号计划。'
```

非交互模式没有选择菜单，输出计划后不会自动执行。规划只保留原本已启用的只读工具；如果原先允许 Bash，也只接受插件识别的只读命令和参数。这个限制不是操作系统沙箱。

## 模块

| 模块 | 职责 |
| --- | --- |
| [`index.scm`](gfcode/plan-mode/index.scm) | 扩展入口，注册 `--plan`、`/plan`、`/todos` 和会话事件。 |
| [`lifecycle.scm`](gfcode/plan-mode/lifecycle.scm) | 切换工具集，处理选择菜单，通过宿主启动执行或细化计划的下一轮。 |
| [`rules.scm`](gfcode/plan-mode/rules.scm) | 筛选规划工具和 Bash 命令，识别编号步骤与完成标记。 |
| [`state.scm`](gfcode/plan-mode/state.scm) | 管理规划、执行和待办状态，沿当前会话分支恢复进度。 |

插件使用宿主的问卷、工具调度和 TUI，不单独实现。会话沿用 Pi v3 JSONL；恢复已有会话时，以活动分支保存的状态为准。与 Pi v1.7.0 `examples/extensions/plan-mode` 的双向会话兼容范围、宿主版本要求及复现命令见[验收记录](ACCEPTANCE.md)。

## 测试与检查

开发测试约定本仓库与 gfcode 宿主源码目录 `gfcode2` 同级。以下命令在插件仓库根目录执行，使用假模型、虚拟终端和临时会话，不需要 API 密钥：

```bash
gf test                          # 全部插件测试
gf test working-test.scm         # 三步自动续跑、Stay 和中止时的界面状态
gf fmt --check
gf check
```
