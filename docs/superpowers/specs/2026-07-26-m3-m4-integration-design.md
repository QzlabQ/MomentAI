# M3 / M4 集成与去重设计

**Purpose:** 在不重写 M2 主链路的前提下，把已部分实现的 M3 录音整理能力与 M4 个人 AI 助手能力正式接入现有产品，消除重复入口与重复职责，并为后续实现计划提供清晰边界。

## Decision

推荐方案是**分层混合接入**。

这不是单纯把已有页面挂到入口上，也不是先大规模统一所有服务接口，而是按产品主链路分阶段接入：

- 先统一关键契约与跳转规则，避免 M2、M3、M4 各自保存和读取录音来源。
- 再把 M3 接到录音详情页与笔记页，让“录音 -> 整理 -> 笔记 / 待办”成为唯一正式结构化路径。
- 最后把 M4 助手从设置内入口提升为正式能力入口，并与录音详情、笔记、待办形成闭环。

这样能在最小改动下保住 M2 已验收主线，同时把 M3、M4 从“已实现但未正式接入”推进到“可被用户稳定使用”。

## Current Product Problem

目前产品处于以下状态：

- M2 已经拥有录音、转写、原文保存、录音详情与 AI 整理入口。
- M3 已实现结构化整理服务、待办建议确认、整理历史和批量治理能力，但尚未成为正式主路径。
- M4 已实现多轮助手、个人资料检索、来源展示和会话历史，但仍更像设置里的附属页。
- 旧能力仍然存在重叠：`RecordingOrganizer.createNoteFromRecording(...)` 与 M3 都能从录音生成笔记，`DeepSeekChat` 与 `AssistantPage` 都像 AI 入口，但能力层级不同。

如果继续并行保留这些主路径，后果会是：

- 用户无法判断“哪一个整理入口才是正式入口”。
- 录音来源跳转会继续分叉，难以保证可追溯。
- 后续做 M5 时会面对重复契约和重复状态模型。

## Capability Ownership

### M2 owns the recording mainline

M2 继续作为录音主链路的唯一 owner，负责：

- 录音采集、暂停 / 恢复、停止与播放
- 转写状态与录音仓储
- 原始 transcript 的持久化
- 录音结束后的原文笔记自动保存
- 录音详情页的基础信息与基础播放能力

M2 不负责结构化模板整理、多次整理历史、待办确认写入和正式多轮助手。

### M3 owns structured recording organization

M3 成为**唯一正式的录音结构化整理路径**，负责：

- 会议纪要 / 灵感整理 / 通话要点等模板
- `OrganizationResult` 结构化结果
- 待办建议提取
- 用户确认后再写入待办
- 整理历史保存
- 录音治理能力：待整理、失败、批量重试

现有 `RecordingOrganizer.createNoteFromRecording(...)` 保留为兼容 / 回退能力，但不再作为正式用户主路径。

### M4 owns the personal AI assistant

M4 成为**唯一正式的 AI 助手路径**，负责：

- 多轮对话
- 个人资料检索
- 来源展示与跳转
- 会话历史
- 基于笔记、待办、录音转写的统一问答体验

`DeepSeekChat` 降级为开发 / 调试用能力，不再代表正式产品入口。

## Shared Contracts

以下契约在本轮必须统一，作为 M2、M3、M4 共同边界：

### Recording source block

录音来源块继续使用现有 `<recording-source>` 结构，不引入第二套来源标记格式。所有结构化录音笔记都沿用这一约定。

### Recording page navigation

所有录音相关跳转一律只使用 `recordingId`，不再走“标题匹配”“文件路径推断”或跳到录音列表再二次查找。

助手中的录音来源点击后，应直接进入 `RecordingDetailPage(recordingId)`。

### Structured organization result

`OrganizationResult` 成为录音整理结果的唯一结构化模型。只要是“录音整理”而不是“单次兼容生成”，都必须围绕它流转。

### Save and confirm boundaries

结构化整理结果保存为笔记时，统一通过 `RecordingOrganizeService.saveAsNote(...)`。

从整理结果中提取出的待办，统一通过 `RecordingOrganizeService.confirmTodos(...)` 落库，不能由 UI 或其他旧服务绕过确认步骤直接写入。

## Integration Architecture

### Official recording organization flow

正式录音整理主路径如下：

```text
M2 录音完成
  -> 保存录音与 transcript
  -> 自动生成原文笔记
  -> 用户进入录音详情或笔记页点击“整理录音笔记”
  -> M3 选择模板并执行 organize()
  -> 预览结构化结果
  -> 用户确认待办建议
  -> saveAsNote() 保存结构化笔记
  -> confirmTodos() 写入已确认待办
  -> 保存整理历史
```

这条链路明确区分了“原始记录”和“结构化整理结果”，避免 AI 整理直接覆盖原文。

### Official assistant source flow

M4 的来源跳转规则统一为：

- 笔记来源 -> `NoteEdit`
- 待办来源 -> `TodoEdit`
- 录音来源 -> `RecordingDetailPage(recordingId)`

录音来源不再退回 `RecordingLibraryPage`。

## Page Integration Plan

### RecordingDetailPage

`RecordingDetailPage` 是 M3 正式接入的第一主入口。

当前页面上的录音整理逻辑需要从旧 `RecordingOrganizer` 主路径切换到 `RecordingOrganizeService` 主路径，交互顺序为：

1. 选择模板
2. 执行整理
3. 预览标题、摘要、决策、待办建议和未决问题
4. 勾选要确认写入的待办
5. 保存结构化笔记与整理历史

兼容层可保留旧整理能力作为回退，但默认不再暴露给用户。

### NoteEditView

笔记页中的“整理录音笔记”也应走 M3，而不是旧 `RecordingOrganizer`。

这里的推荐默认模板为“灵感整理”，因为从笔记上下文发起时，更常见的是把一段原始语音转为可编辑思路，而不是严格会议纪要。

### RecordingLibraryPage

`RecordingLibraryPage` 从基础列表页升级为 M3 的治理入口，至少需要支持：

- 待整理
- 转写失败
- 待重试
- 已可整理
- 批量重试

清理能力依赖删除契约。如果 `deleteRecording` 仍未正式收敛，这一轮可先只完成批量重试与状态分类，不把清理作为阻塞项。

### AssistantPage

`AssistantPage` 保留设置页入口，但要升级为正式能力，不再只是“隐藏功能”。

本轮产品入口策略是：

- 保留设置页中的 AI 助手入口
- 在首页增加一个正式的一等入口
- 不新增底部 Tab
- 不替换中间录音按钮

首页入口应优先放在顶部行动区，而不是与录音主操作争夺中心位置。

### DeepSeekChat

`DeepSeekChat` 保留为开发 / 调试用途，但不再作为产品叙事中的正式助手入口，也不承担 M4 的能力演进。

## Rollout Phases

### Phase A: 契约统一

- 统一录音来源块格式
- 统一录音跳转使用 `recordingId`
- 统一 M3 结果模型为 `OrganizationResult`
- 明确旧入口只保留兼容用途

这一阶段目标是先消除主契约分叉，不追求大 UI 改动。

### Phase B: M3 主路径接线

- `RecordingDetailPage` 改接 `RecordingOrganizeService`
- `NoteEditView` 的录音整理改接 M3
- 确保“原文笔记”和“结构化笔记”双路径并存但职责不同

这一阶段完成后，录音整理的正式链路成立。

### Phase C: 录音治理入口

- `RecordingLibraryPage` 展示待整理 / 失败 / 可重试状态
- 接入批量重试
- 保持删除 / 清理为可选增强

这一阶段让录音规模化使用后的治理问题可控。

### Phase D: M4 正式化

- `AssistantPage` 提升为首页正式入口
- 助手来源跳转改为笔记 / 待办 / 录音详情直达
- 完成录音来源与 `RecordingDetailPage(recordingId)` 的闭环

这一阶段完成后，M4 不再是“设置里的附属页”，而是产品正式主能力。

### Phase E: 旧入口降级

- 降低旧 `RecordingOrganizer` 的主路径存在感
- 降低 `DeepSeekChat` 的正式产品可见度
- 保证回退能力仍可用于兼容和调试

这一阶段的目标是去重，而不是粗暴删除。

## Validation Paths

本轮验收以路径为中心，而不是以页面孤立验收：

### Path 1: recording -> raw note -> structured note

- 完成一段录音
- 生成并保留原文笔记
- 从录音详情或笔记页发起结构化整理
- 保存为结构化笔记
- 结构化笔记保留正确来源录音块并可跳回录音详情

### Path 2: organization -> todo confirmation -> todo write

- 从录音整理结果中提取待办建议
- 用户选择部分待办确认
- 仅已确认待办被写入待办系统
- 未确认待办不落库

### Path 3: failed recording governance

- 能识别待整理、失败、待重试录音
- 能对可重试项执行批量重试
- 单条失败不会导致整批治理中断

### Path 4: assistant officialization

- 首页可进入正式助手
- 助手回答展示来源
- 点录音来源后直达录音详情
- 点笔记 / 待办来源后直达对应编辑页

### Path 5: legacy downgrade without breakage

- 旧能力即使降级，也不应破坏当前已工作的录音、转写、原文保存与基础 AI 能力

## Non-Goals

以下内容明确不属于本轮集成范围：

- 重写 `RecordingRepository` schema
- 改造录音采集或 ASR 主链路
- 合并 `AssistantPage` 与 `DeepSeekChat`
- 新增底部 Tab
- 提前实现 M5 的时间戳回听、语义检索或段落级定位
- 把 `deleteRecording` 作为本轮阻塞前提

## Recommendation Summary

这一轮不做“大一统重构”，而是把 M2、M3、M4 收敛成一条清晰的产品主线：

- M2 负责录音与原始素材保全
- M3 负责结构化整理与治理
- M4 负责正式个人助手入口与跨资料理解

只要把契约、入口和跳转统一，现有已实现能力就能以最小风险真正变成产品能力，而不是继续停留在并行分支和半接线状态。
