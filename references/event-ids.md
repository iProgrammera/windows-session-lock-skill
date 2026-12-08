# Winlogon 事件编号对照与排错

## 数据来源

`Microsoft-Windows-Winlogon/Operational` 日志中的事件 811（订阅者开始处理通知）与 812（订阅者处理完成通知），其 payload 第一个字段是 Winlogon 通知类型编号。

- 通知类型定义：MSDN "Winlogon Notification Events"（Lock / Unlock / Logon / Logoff / StartScreenSaver 等）。
- 编号映射来自社区对 811/812 payload 的实测整理，并非微软完整公开文档，应以本机实测为准。
- 事件对象字段：`$event.Properties[0].Value` = 通知类型编号，`$event.Properties[1].Value` = 订阅者名称（TermSrv、Sens、Profiles、GPClient、SessionEnv 等）。
- 811 与 812 成对出现，同一时刻的多条（不同订阅者）属于同一次状态变化。

## 通知类型编号对照

| 编号 | 含义 | 备注 |
|------|------|------|
| 0 / 1 | 系统级通知 | 通常 `UserId` 为 `NT AUTHORITY\SYSTEM`，与用户交互状态无关 |
| 2 | 登录 | |
| 3 | 注销 | |
| 4 | 会话锁定 | 自动锁屏与手动 Win+L 均归为此类 |
| 5 | 会话解锁 | |
| 6 | 屏保启动 | |
| 7 | 屏保停止 | |
| 8 | 会话挂起 | 切换用户、`tsdiscon` 等 |
| 9 | 会话恢复 | |
| 12 | 登录 | 另一类订阅者路径 |
| 13 | 注销 | 另一类订阅者路径 |

## 判定状态

按 `TimeCreated` 倒序扫描，取第一条编号为 4 或 5 的事件：

- 4 → 当前锁定
- 5 → 当前未锁定

## 交叉验证信号

- `LogonUI.exe` 位于交互会话中：锁屏界面宿主活跃，强信号。其 `StartTime` 常因进程受保护而为空，不代表异常。
- `LockApp.exe` 可能自登录起常驻，**单独存在不能证明锁屏**。
- `explorer.exe` 与上述进程应处于同一 `SessionId`；跨会话比较无意义。

## 常见坑

- `query.exe` / `quser.exe` 并非所有环境都可用；`Add-Type` 可能被安全策略拦截。优先用 `Get-WinEvent` + `Get-Process`。
- Agent 在后台运行，锁屏不影响命令执行，不能用"能执行命令"反推未锁屏。
- 事件日志 `Microsoft-Windows-Winlogon/Operational` 可能被禁用或权限不足；此时退回进程检查，并说明确定性下降。
- 多用户会话环境需先锁定到目标 `SessionId`，否则会混用不同会话的事件。
- 系统语言不同会导致 `Message` 文本不同，因此脚本读取 `Properties[0].Value` 而不是解析消息文本。

## 自检方法

手动按 Win+L 锁定，等待数秒，再运行脚本；应看到最新事件编号为 4、状态为 `LOCKED`。随后输入密码解锁，再次运行，应看到编号为 5、状态为 `UNLOCKED`。若与预期不符，先检查日志是否被禁用以及会话 ID 是否匹配。
