# Changelog

## 1.9.1（上游 Eta 4.0.3 与 Eta Flat 4.8.0 适配）

> 同步适配上游 [Mangi-11/Eta](https://github.com/Mangi-11/Eta) `v4.0.3`（`2026122601`）与 [ZhengNan-dev/eta-flat](https://github.com/ZhengNan-dev/eta-flat) `v4.8.0`（`2026122801`）。

### 包名与作用域扩展

- 补齐上游 Eta Debug 变体包名 `io.github.mangi.eta.debug`，完整覆盖全部 4 个变体（`io.github.mangi.eta.coexist`、`io.github.mangi.eta`、`io.github.mangi.eta.dev`、`io.github.mangi.eta.debug`）。
- 同步更新 `scope.list`、`AndroidManifest.xml` `<queries>`、`PurgeConfig`、`RuleStore` 与 `scripts/check-apk.py`。

### 提示词清洗补丁同步（扩展至 57 项）

- 更新 `#50`（`memory.roleplay_block`）：兼容上游 Eta 4.0.3 新增 `FOCUS.md`/`RAPPORT.md` 后改写的“禁止把虚构人设或剧情写入现实记忆与关注文档。”文案，同时保留对旧版及 Eta Flat 的兼容。
- 新增 `#57`（`routing.app_functions_untrusted`）：清洗上游 Eta 4.0.3 与 Eta Flat 4.8.0 共同新增的 AppFunctions 路由不可信外部数据限定句。
- `PatchEngine` 解除 56 项固定数组上限（支持至 128 项），WebUI 补丁总数与「全开/全关」切换改为动态跟随补丁表。

### 锚点增强

- `TargetResolver`、`tools/reanchor.py` 与 `scripts/verify-eta-anchors.py` 为 `prompt.messages` 增加 `["app_functions", "<tool_routing>"]` 备选锚点组。

## 1.9.0（Eta Flat 适配版）

> 适配 [ZhengNan-dev/eta-flat](https://github.com/ZhengNan-dev/eta-flat)（v4.7.2，含独立共存变体 `io.github.mangi.eta.coexist`），同时保持对原版 `Mangi-11/Eta` 的兼容。

### 多包名与作用域适配

- 静态作用域 `scope.list` 与 `AndroidManifest.xml` `<queries>` 同时覆盖：
  - `io.github.mangi.eta`（原版 Eta / Eta Flat 覆盖版）
  - `io.github.mangi.eta.coexist`（Eta Flat 独立共存版）
  - `io.github.mangi.eta.dev`（Debug 开发版）
- `ModuleMain`、`HookRuntime`、`HookInstaller`、`Bridge`、`RuleStore`、`UpdateManager` 全面移除单包名硬编码，按运行进程实际包名读写目录、拉取状态广播与导出诊断包。
- `minSdk` 调整为 33，与 Eta Flat 保持一致。

### Hook 锚点与 Eta Flat 架构适配

- `TargetResolver` 仅在 `versionCode == 2026121601`（原版 Eta 4.0.2）时才使用 `KNOWN_402`，防止在 Eta Flat 上误命中旧混淆符号；缓存文件名加入 APK 文件大小与修改时间指纹，解决早期无 Context（`versionCode=0`）时升级后命中陈旧缓存的问题。
- `prompt.messages` 补充 `["memory_get", "skills_read"]` 备选锚点组，覆盖 `buildCoreSystemPrompt` 未内联时的直接定位；`compaction.compact` 放宽默认参数裁剪形态校验（同步修复 `tools/reanchor.py` 的 void 返回值判定缺陷）。
- 识别 Eta Flat 单层并发 `SubagentProfile`/`SubagentExecutor` 架构：将已移除的旧版 `subagent.envelope` 与 `subagent.guard` 优雅标记为 `unsupported`（不误报故障或触发 `repair.sh`）。

### 56 项提示词清洗补丁同步

- 更新 `#14`、`#15`、`#45`、`#48`、`#54` 正则，兼容 Eta Flat 4.7.2 新增/改写的外部数据说明、意图播报、子代理派发、持久记忆与工具路由（保留 `inspect_app_runtime` 透视提示）文案。

### Windows 本地构建支持

- 新增 `scripts/build-local.ps1`，支持在 Windows 环境通过本地 Android SDK 35 与 JDK 17+ 直接构建、4 字节对齐、签名并执行 `check-apk.py` 静态校验。

## 1.8.0（最终版）

> 集中修复此前积累的各类问题，作为功能定型版本；后续不再频繁迭代，仅在必要时不定期更新。
> 反馈：[酷安](https://www.coolapk.com/u/20048075) · [GitHub](https://github.com/dfkcj)

### 安装失败修复（-124）

- 修复全新安装报 `-124`：`resources.arsc` 强制未压缩存储并 4 字节对齐，`check-apk.py` 加断言防止回归。

### 卡死与黑屏修复

- 修复滑动后点顶部分组卡死：状态查询阻塞 JS 线程最长 3.6 秒，已压到 450ms 内。
- 修复打开软件全黑无反应：状态调用无异常保护导致渲染中断，现在出错也会渲染界面并提示。
- 轮询改为让路机制，用户操作时不抢 JS 线程；分组切换不再触发桥调用。

### 开关与注入

- 修复总开关关掉后子功能仍生效：三处钩子漏检总开关，已统一加门禁。
- 修复拒绝重试静默失效：`cause` 为 null 时抛 NPE 吞掉真实异常。
- 修复规则读不到 Eta 侧最新数据：候选目录漏了 `io.github.mangi.eta/files`。

### 性能与资源

- 规则探测加 500ms 缓存、状态落盘加 2 秒节流，消除高频 IO。
- 修复安装会话失败后泄漏、`PurgeApp` 流未关闭，以及状态接口单点失败导致整页空白。

### 更新说明

- 恢复为交接包行为：纯文本渲染、1200 字截断，不再做 Markdown 转换。

## 1.7.8

### 安装失败修复

- 修复部分设备全新安装报 `-124`：`resources.arsc` 必须未压缩存储并 4 字节对齐。
- 打包脚本改为强制 STORED，`check-apk.py` 增加对应断言。

### LSPosed 作用域

- 新增 `scope.list`（`io.github.mangi.eta`）：LSPosed 显示为推荐作用域，不锁定。
- 补全 `module.prop` 的 `name`/`description`/`author`/`version`/`versionCode`。

### 更新页

- 显示当前已安装版本的更新内容，不必等有新版本。
- 本版与新版说明分开缓存，互不覆盖。

### 其他

- 状态页版本号改为实测读取，不再显示上一版本残留值。
- 状态文件写入失败不再静默，失败原因可见。
- 1.7.7 Release 保留，不做改动。

## 1.7.7

- 修复状态页版本号显示为旧版本（例如已装 1.7.6 却显示 1.4.0）的问题：
  `hook-status.json` 的 `moduleVersionName` / `moduleVersionCode` 现在优先从
  `PackageManager` 实测读取，读不到才回退编译期常量。
- 新增 `moduleVersionSource` 字段（`verified` / `fallback`），状态页会标出
  “版本号来自编译期常量，非实测”，避免把版本号误当成真实运行版本。
- 修复状态文件写入失败被静默吞掉的问题：`writeStatusFile()` 不再
  `catch (Throwable ignored)`，失败原因写入 `statusWriteError` 字段与 `hook.log`，
  状态页直接可见。
- 状态文件改为“先写 `.tmp` 再 rename”，进程被杀不会留下半个 JSON。
- 新增启动后延迟落盘兜底（`scheduleStatusWrite`）：`adoptContext` 早期写失败时，
  1.5 秒后自动重试一次，不再出现整轮运行都没有状态文件的情况。
- 修复 `:voice` / `:recognition` 等辅助进程抢先写状态文件的问题：状态与日志
  现在只由目标主进程写入，避免辅助进程用空 `targets` 覆盖主进程的权威状态。
- 修复状态文件落盘目录：注入进程运行在 Eta 的 uid 下，受 Android scoped storage
  限制无法写入 `io.github.etapurge` 的外部目录；候选目录改为优先使用目标应用
  自己的 `getExternalFilesDir()`，模块 UI 侧按同一路径读取。
- `Bridge.statusFiles()` 同步补上目标应用外部目录候选，状态页能读到最新状态。
- 修复 `scripts/check-apk.py` 对无静态作用域版本的误报：不再要求
  `META-INF/xposed/scope.list`，改为断言 `staticScope=false` 且 `scope.list`
  不得存在。
- 修复 `tools/reanchor.py` 的默认输出路径，改为
  `/sdcard/Android/data/io.github.etapurge/files/targets.json`。
- 1.7.6 Release 保留，不做改动。

## 1.7.6

- 本机备份加入当前规则快照、规则哈希和基线信息。
- 回滚时同时恢复配置和规则，规则写入共享配置文件后由 Eta 进程重新加载。
- 新增“自动备份当前规则”，默认开启，按规则哈希去重。
- 检查更新并安装前自动备份当前规则。
- 自动备份与手动备份统一使用“备份 年-月-日 时:分”名称。
- 备份列表在“回滚”旁新增“删除”，只删除本地备份文件。
- 修复 WebView 未处理确认弹窗导致删除按钮无效果的问题。
- 1.7.5 Release 保留，不做改动。
