# 1353 / P4 双向会话验收

**复验结论：宿主 `b0656f8` 通过两条主链、fork 隐藏卡片编辑和隔离环境串行全量测试（2053/2053）。** 默认并行全量仍有失败；人工未覆盖项见下文。未发布、未建立 CI。

## 版本与入口

macOS；Goldfish/gf 18.11.70，Python 3.14.7，Node v26.5.0。开工时三个工作副本均干净。插件从 `pigmagicfly/1353/plan-mode-core` 的 `7e4f645` 起步；插件 origin 无 main 引用。宿主 `../gfcode2` 的 `edb7ccf` 与 fetch 后的 `origin/main` 一致。Pi 源码基准 `fb0fe823539f6d04850f6e34748c01f01f212e1f`，实际运行安装包 v1.7.0 的 `dist/bundle/cli.js`，显式加载包内 `examples/extensions/plan-mode/index.ts` 和 `examples/extensions/questionnaire.ts`。RPC 模式可驱动选择/编辑，但不能展示 questionnaire 自定义 TUI。

安装复演从插件根的 bash 开始（均在临时 HOME/工作目录操作）：

```bash
plugin=$PWD; host=$(cd ../gfcode2 && pwd); d=$(mktemp -d); chmod 700 "$d"
mkdir -p "$d"/{home,work,empty,config}
printf '%s\n' '(import (scheme process-context) (liii pi app cli))' \
  '(exit (run-pi (command-line)))' > "$d/entry.scm"
includes=(); for x in app code agent ai gfsh bash highlight; do includes+=(-I "$host/$x"); done
gfpi() { HOME="$d/home" PI_BUILTIN_EXTENSIONS_DIR="$d/empty" PI_CODING_AGENT_DIR="$d/config" \
  gf "${includes[@]}" "$d/entry.scm" pi "$@"; }
cd "$d/work"; gfpi --help   # 首行应显示 gfcode2，不能是 site-lisp 的旧版
```

如需真实模型，仅在本机向 `$d/config` 放入所选 provider 的配置与凭据（本次只取 Google 的 `zai-org/glm-5.2-maas`，权限限制在当前用户，验证后删除）。先在无插件 TUI 运行，再 link；不要将该目录、日志或真实会话用作 fixture。

```bash
model=(--provider google --model zai-org/glm-5.2-maas --no-skills)
gfpi "${model[@]}" --session-dir "$d/host-session" '请用 questionnaire 询问颜色和尺寸，收到回答再总结。'
gfpi link --local "$plugin"
gfpi "${model[@]}" --plan --session-dir "$d/plan-session" '先用 questionnaire 询问选 A 还是 B，再给出三步计划。'
```

## 自动回放（不读用户配置）

```bash
# 插件根；pkg 指向已安装的 v1.7.0 包，不需要安装 Python 依赖
pkg="$(npm root -g)/@earendil-works/pi-coding-agent"
gf test; gf fmt --check; gf check
python3 tests/interop/replay.py ../gfcode2 "$pkg"
# 含 fork、压缩、隐藏卡片编辑；edb7ccf 可复现失败，b0656f8 通过
python3 tests/interop/replay.py --check-fork ../gfcode2 "$pkg"
```

`replay.py` 依次启动真实客户端，模型由回环 HTTP 服务扮演。切换时保留前一端的条目列表，比较不变前缀、新条目 `parentId`、状态、线上工具定义和消息。`pi-1.7.0-one-of-three.jsonl` 是第一链中 Pi 写出的 19 行原始结构，含模型/thinking、标准问答、隐藏提示与 1/3 快照。仅替换临时 cwd 和包安装根为 `/project`、`/pi`；id、时间戳、类型和树边未改。输入是测试专用短句，无用户目录、凭据或私人会话。

| 场景 / 客户端 | 期望与实测 | 证据 |
|---|---|---|
| Pi → gf → Pi | Pi 真正调用 questionnaire，无 UI 返回 cancelled；三步 Execute 到 1/3。gf 请求含 1 个已勾选、2 个待办，恢复 write，问答文本与原 ID 匹配且无 details；追加第二步后 Pi status 为 2/3。 | 默认回放第一链 |
| gf → Pi → gf | gf 保存规划态，Pi 显示 plan，Refine 产生标准 user 并进入请求，两张清单、一次 Execute；三步完成后 gf 有 write、无旧 todo。 | 默认回放第二链 |
| 无插件读写 → 重装 | gf 卸下临时 link 后能续写且不产生 plan 快照；重装后接续 golden 的原进度，Pi 重开 2/3。 | 默认回放第三链 |
| 物理末行为旁支 / fork / compaction / context_edit | Pi SessionManager 从指定活动叶 fork；gf 保留 summary、完成第三步、原文件字节不变。`edb7ccf` 的请求仍是 `before amendment`；`b0656f8` 的请求与 Pi 均为 `after amendment`，旧文本不再投影。 | `--check-fork` 最后断言 |
| 隐藏和未知条目 | custom 状态不作为对话；custom_message 隐藏只控制显示。gf 执行态的请求仍含 Pi 较早的 `[PLAN MODE ACTIVE]`，同时有当前执行提示；勿假定所有旧约束都被过滤。未知条目等基础投影另见宿主窄回归，不推断所有扩展互通。 | 第一链、`session-projection`、`pi-extension-fixture-round-trip` |
| Execute/Stay/Refine、工具限制 | gf 队列在 `agent_end` 后按序处理 `send-message!`、`send-user-message!`，空编辑/取消不执行。规划只保留允许且原来可用的工具，退出恢复工具；不注册问卷、私有提问框或平行队列。 | 插件四项测试、宿主 `extension-end-follow-up` |

## 人工 TUI（与回放分开）

- **无 Plan 的 gf + GLM 5.2：**模型发起双题，Color 选第二项 Green，Size 选 Type something 输入 Medium，再提交。原 toolCallId 与结果相同，`answers` 分别为选项 index=2 和 `wasCustom:true`，`cancelled:false`；下一条助手消息总结了两项答案。
- **link 后 gf + 同一模型：**`⏸ plan` 下选择 Sample B。标准 toolResult 匹配原调用，模型继续生成三步；选 Stay 后 `/todos` 显示三条未完成，`/plan` 清空并离开。关闭 gf 后，用 Pi TUI 离线打开同一会话副本，看到 `questionnaire 1 question (Sample)`、`✓ sample: 2. Sample B` 和后续计划。此步只验证**历史展示**，不是 Pi 发起新在线提问的证据。
- **边界：**Pi RPC 无 UI 的真实 toolCall 不等于 Pi 产生悬而未决的调用、退出后由 gf TUI 接管。两端交接未验证进行中的问卷；没有把历史工具结果再执行一次。人工中断/取消后重开、无 session 的跨端恢复（本身无文件）、全平台快捷键、同一个多人/多进程会话并写都不列为已通过。

宿主问卷不依赖插件：worker 的 `questionnaire-port` 发送带 id、reply channel 和问题的事件给 TUI；TUI 交还答案或取消，worker 写普通 assistant/toolCall 与 toolResult，详情在 `message.details` 而不在模型请求。非交互用 `--tools +questionnaire` 显式打开，缺 UI 立即返回。Pi 读取历史是会话能力，新提问则需要已加载工具及 TUI。Plan 仅通过宿主扩展运行时的活动分支、状态追加、活动工具、UI 和消息调度接口工作。

## 参考宿主回归与工作量

```bash
cd ../gfcode2
for t in extension-runtime extension-end-follow-up questionnaire-e2e questionnaire-branches; do
  gf test "code/tests/e2e/$t-test.scm" || break
done
for t in session-manager session-projection custom-message-projection pi-extension-fixture-round-trip \
  append-session-entry-at-leaf parse-tools-selection-test.scm handle-questionnaire; do gf test "$t" || break; done
node code/tests/e2e/pi-session-extension-interop.mjs "$pkg"
gf fmt --check; gf check
gf test                 # 默认并行
# 复验：不读个人技能和菜单，不受 /var 与 /private/var 的路径别名影响
scratch=$(mktemp -d); scratch=$(cd "$scratch" && pwd -P); mkdir "$scratch/home" "$scratch/tmp"
HOME="$scratch/home" TMPDIR="$scratch/tmp" gf test --force -j 1
```

以上窄测试、Node 互通、格式和静态检查均退出 0。插件四个测试逐个及 `gf test --force` 4/4，格式与静态检查退出 0。原始 `edb7ccf` 宿主全量：默认 **2009/2053，44 失败**；串行 **2043/2053，10 失败**（均退出 255）。串行剩余：skills/extension discovery、injected-chan、interactive-agent、pi-cli-e2e、app-thinking、app-queue、app-run-ctrl-d、app-resume-integration、app-menu。隔离 HOME 单跑 `pi-cli-e2e-test.scm` 仍有两项断言失败（退出码及项目上下文提示）。不将所有失败归因于并发，也不以窄回归代替完整通过。

宿主修正后，原失败投影测试由 6 个断言失败变为通过；五个修正入口的 e2e 逐个通过，隔离 HOME、物理 TMPDIR、`--force -j 1` 全量 **2053/2053**。另起隔离目录复验默认并行 `gf test --force` 仍为 **2026/2053，27 失败**（含间歇性库加载错误）；不据此修改未涉及的运行时代码。

排除测试与 fixture 的独立非测试 A/D/N：P0 `c761750..51b1d1a` 124/34/+90；P1 `c0d080f..f71d765` 517/98/+419；P2 `920bacb..8ca9efb` 527/39/+488（不含中间无关主干改动）；结束回调补充 `8ca9efb..edb7ccf` 86/34/+52。逐文件复核：将对应两个提交代入 `git diff --numstat BASE HEAD -- . ':(exclude,glob)**/tests/**' ':(exclude,glob)tests/**'`。本次宿主修复独立范围 `edb7ccf..b0656f8` 非测试 18/7/+11，全部在 `code/liii/pi/code/core/session-projection/context-edit.scm`。
