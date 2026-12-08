---
name: windows-session-state
display_name: Windows 会话状态检测
display_name_en: Windows Session State Checker
description: 检查 Windows 电脑是否锁屏、会话处于锁定还是解锁状态，并追溯锁定/解锁历史。当用户询问"电脑锁屏了吗""谁锁的电脑""什么时候解锁的"等 Windows 桌面会话状态问题时，应使用本技能。
description_zh: 检查 Windows 电脑是否锁屏、会话处于锁定还是解锁状态，并追溯锁定/解锁历史。当用户询问"电脑锁屏了吗""谁锁的电脑""什么时候解锁的"等 Windows 桌面会话状态问题时，应使用本技能。
description_en: Check whether a Windows workstation is locked or unlocked and trace lock/unlock history. Use when the user asks "is my computer locked", "who locked my computer", or "when was it unlocked".
version: 1.0.0
author: TonyDai
agent_created: true
---

# Windows Session State

## Overview

通过 Windows 事件日志与进程状态判断当前会话是否锁定，并追溯锁定/解锁历史。决定性证据来自 `Microsoft-Windows-Winlogon/Operational` 日志的 811/812 事件，`LogonUI.exe` 进程作为交叉验证。

## When to Use

- 用户询问当前是否锁屏："电脑锁屏了吗""屏幕锁着吗"
- 用户追溯历史："谁锁的电脑""什么时候解锁的""电脑什么时候锁的"
- 需要区分会话状态：锁定 / 解锁 / 注销 / 断开 / 屏保

## Quick Start

优先运行 bundled 脚本，一次性输出结论、时间与证据：

```powershell
powershell -ExecutionPolicy Bypass -File "<skill-dir>\scripts\check_lock_state.ps1"
```

脚本自包含，不依赖 skill 内其他文件；`<skill-dir>` 替换为实际安装路径。

若脚本不可用，按下列手动流程执行。

## Manual Workflow

### Step 1 — 读取 Winlogon 通知事件（决定性证据）

```powershell
Get-WinEvent -FilterHashtable @{LogName='Microsoft-Windows-Winlogon/Operational'; Id=811,812} -MaxEvents 200 -ErrorAction SilentlyContinue |
  Select-Object TimeCreated, Id,
    @{n='Event';e={$_.Properties[0].Value}},
    @{n='Subscriber';e={$_.Properties[1].Value}}
```

事件类型位于 `Properties[0].Value`。完整对照见 `references/event-ids.md`，常用值：

| 值 | 含义 |
|----|------|
| 4 | 会话锁定（自动或手动） |
| 5 | 会话解锁 |
| 2 / 12 | 登录 |
| 3 / 13 | 注销 |
| 6 / 7 | 屏保启动 / 停止 |
| 8 / 9 | 会话挂起（切换用户、tsdiscon）/ 恢复 |

判断规则：按时间倒序找到**第一条**类型为 4 或 5 的事件。值为 4 → 当前锁定；值为 5 → 当前未锁定。811（开始处理）与 812（处理完成）成对出现，同一时刻的重复项算作同一次事件，不要误判为状态翻转。

### Step 2 — 交叉验证进程

```powershell
$session = (Get-Process -Id $PID).SessionId
Get-Process -Name LogonUI,LockApp,explorer -ErrorAction SilentlyContinue |
  Select-Object Name,Id,SessionId,StartTime
```

- `LogonUI.exe` 出现在交互会话中 = 锁屏界面宿主正在运行，强信号。
- `LogonUI.exe` 的 `StartTime` 常因进程受保护而留空，属正常现象。
- `LockApp.exe` 可能从登录起长期常驻，单独出现**不能**证明锁屏，必须结合日志。

### Step 3 — 组装结论

先给明确结论（锁定 / 未锁定），再附 1–2 条证据（时间 + 事件类型 + 进程）。注明结论来自系统事件与进程推断，未读取屏幕画面。

## Caveats

- Agent 在后台运行，锁屏不影响命令执行；"我能回复你"不是"没锁屏"的证据。
- `query.exe` / `quser.exe` 在部分环境不可用，`Add-Type` 可能被安全策略拦截；优先使用 `Get-WinEvent` + `Get-Process`，避开这两条路。
- 事件编号来自 Winlogon 通知包约定，非完整公开文档；以本机事件日志实测为准。
- 若 `Microsoft-Windows-Winlogon/Operational` 日志被禁用或无权限访问，退回到进程检查，并如实说明结论确定性下降。

## Resources

- `scripts/check_lock_state.ps1` — 一键检测脚本（自包含）
- `references/event-ids.md` — Winlogon 事件编号对照、来源与排错
