# Windows Session State Skill

用于检测 Windows 当前会话是否锁定、追溯锁定/解锁历史，并在用户不在电脑旁时锁定工作站。

项目以 Windows 事件日志和进程状态作为判定依据，核心证据来自 `Microsoft-Windows-Winlogon/Operational` 日志中的 811/812 事件，`LogonUI.exe` 用于交叉验证。锁屏操作通过 Python `ctypes` 直接调用 `user32.dll` 的 `LockWorkStation` API。

- 版本：`1.1.0`
- 作者：TonyDai
- 适用平台：Windows

## 功能

- 判断当前会话状态：`LOCKED`、`UNLOCKED` 或 `UNKNOWN`
- 输出最近一次锁定、解锁时间及相关事件
- 使用 `LogonUI.exe` 进程验证锁屏界面是否活跃
- 通过 Windows API 锁定当前交互会话
- 提供 Winlogon 事件编号对照与排错说明

## 目录结构

```text
.
├── SKILL.md                        # 技能声明、使用流程和注意事项
├── scripts/
│   ├── check_lock_state.ps1        # 一键检测脚本
│   └── lock_workstation.py         # 远程锁屏脚本
└── references/
    └── event-ids.md                # Winlogon 事件编号对照与排错
```

## 环境要求

- Windows 操作系统
- PowerShell 5.1 或更高版本：用于运行检测脚本
- Python 3：用于运行锁屏脚本
- 检测脚本优先读取 `Microsoft-Windows-Winlogon/Operational` 日志；日志不可用时退回进程检查，结论确定性会降低
- 锁屏脚本必须运行在交互用户会话中，即与 `explorer.exe` 处于相同的 `SessionId`；服务会话或 Session 0 中调用不会锁屏

## 使用方法

### 检测当前锁定状态

在项目根目录执行：

```powershell
powershell -ExecutionPolicy Bypass -File ".\scripts\check_lock_state.ps1"
```

脚本会输出检测时间、当前状态、判定依据、进程证据以及最近的锁定/解锁事件。例如：

```text
当前状态: LOCKED（已锁定）
判定依据: 最近一条 4=锁定 事件: 2026-12-09 10:30:00
```

状态含义：

| 状态 | 含义 |
|------|------|
| `LOCKED` | 最近一条有效事件为锁定，当前会话已锁定 |
| `UNLOCKED` | 最近一条有效事件为解锁，当前会话未锁定 |
| `UNKNOWN` | 事件日志无数据，且未发现 `LogonUI.exe`，无法确定 |

### 锁定工作站

```bash
python .\scripts\lock_workstation.py
```

脚本调用 `ctypes.windll.user32.LockWorkStation()`。这里刻意不使用 `rundll32 user32.dll,LockWorkStation`、`Add-Type` P/Invoke 或 COM 方式，因为这些路径在受限 Agent 环境中可能被安全策略拦截；`ctypes` 不启动可执行文件、不编译代码、不实例化 COM。

调用后建议等待 2–3 秒，再运行检测脚本确认状态翻转为 `LOCKED`。API 调用成功不等于屏幕一定已经锁定，必须验证。

## 判定原理

检测逻辑按 `TimeCreated` 倒序扫描 Winlogon 通知事件，取第一条类型为 `4` 或 `5` 的事件：

| 类型 | 含义 |
|------|------|
| `4` | 会话锁定，包括手动 Win+L 和自动锁屏 |
| `5` | 会话解锁 |

`811` 和 `812` 事件成对出现，同一时间来自不同订阅者的记录属于同一次状态变化，不应误判为多次翻转。

`LogonUI.exe` 出现在交互会话中表示锁屏界面宿主正在运行，是强信号；`LockApp.exe` 可能从登录起长期驻留，单独出现不能证明锁屏。`explorer.exe`、`LogonUI.exe` 等进程应处于同一 `SessionId`，跨会话比较没有意义。

完整事件编号和排错信息见 `references/event-ids.md`。

## 作为技能使用

根目录的 `SKILL.md` 是技能声明文件，包含触发场景、快捷命令、手动流程与资源索引。当 Agent 询问 Windows 会话锁定状态或请求锁屏时，应优先使用其中的 bundled 脚本。修改功能时，请同步更新 `SKILL.md`、脚本说明和事件参考文档。

## 注意事项

- Agent 在后台运行，锁屏不影响命令执行；“Agent 还能回复”不是“屏幕未锁定”的证据。
- 避免使用 `query.exe` / `quser.exe`、`Add-Type` 或 `rundll32`，部分环境不可用或会被安全策略拦截。
- 事件编号来自 Winlogon 通知包约定及社区实测整理，并非微软完整公开文档；以本机实测为准。
- 多用户会话环境中，需先确认目标 `SessionId`，否则可能混用不同会话的事件和进程。
- 本方案通过系统事件和进程推断状态，不读取屏幕画面。
