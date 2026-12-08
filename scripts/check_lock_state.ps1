#requires -Version 5.1
<#
.SYNOPSIS
  检测 Windows 当前会话是否处于锁定状态，并输出锁定/解锁历史证据。
.DESCRIPTION
  仅使用 Get-WinEvent 与 Get-Process，避开部分环境不可用的 query.exe/quser.exe
  以及可能被安全策略拦截的 Add-Type。
#>

$ErrorActionPreference = 'Stop'
$logName = 'Microsoft-Windows-Winlogon/Operational'

# 事件 811=订阅者开始处理通知，812=处理完成；Properties[0] 为通知类型。
$raw = @(Get-WinEvent -FilterHashtable @{ LogName = $logName; Id = 811, 812 } -MaxEvents 300 -ErrorAction SilentlyContinue | Where-Object { $_ })
$lockEvents = @($raw | Where-Object {
    $_.Properties.Count -gt 0 -and
    ($_.Properties[0].Value -eq 4 -or $_.Properties[0].Value -eq 5)
} | Sort-Object TimeCreated -Descending)

$session = (Get-Process -Id $PID).SessionId
$procs = @(Get-Process -Name LogonUI, LockApp, explorer -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $session })
$logonUi = @($procs | Where-Object { $_.Name -eq 'LogonUI' })

Write-Host '=== Windows 会话锁定状态检测 ==='
Write-Host "检测时间: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
Write-Host ''

if ($lockEvents.Count -gt 0) {
    $latest = $lockEvents[0]
    $type = [int]$latest.Properties[0].Value
    if ($type -eq 4) {
        $state = 'LOCKED（已锁定）'
        $evidence = "最近一条 4=锁定 事件: $($latest.TimeCreated.ToString('yyyy-MM-dd HH:mm:ss'))"
    } else {
        $state = 'UNLOCKED（未锁定）'
        $evidence = "最近一条 5=解锁 事件: $($latest.TimeCreated.ToString('yyyy-MM-dd HH:mm:ss'))"
    }

    $lastLock = $lockEvents | Where-Object { $_.Properties[0].Value -eq 4 } | Select-Object -First 1
    $lastUnlock = $lockEvents | Where-Object { $_.Properties[0].Value -eq 5 } | Select-Object -First 1
    if ($lastLock) { Write-Host "最近锁定: $($lastLock.TimeCreated.ToString('yyyy-MM-dd HH:mm:ss'))" }
    if ($lastUnlock) { Write-Host "最近解锁: $($lastUnlock.TimeCreated.ToString('yyyy-MM-dd HH:mm:ss'))" }
} elseif ($logonUi.Count -gt 0) {
    $state = 'LOCKED（推断，事件日志不可用）'
    $evidence = '事件日志无数据，但 LogonUI.exe 位于交互会话中'
} else {
    $state = 'UNKNOWN（无法确定）'
    $evidence = '事件日志无数据且未发现 LogonUI.exe'
}

Write-Host "当前状态: $state"
Write-Host "判定依据: $evidence"
Write-Host ''
Write-Host "--- 进程证据（会话 $session）---"
if ($procs.Count -eq 0) {
    Write-Host '未发现 LogonUI / LockApp / explorer 进程'
} else {
    foreach ($p in $procs) {
        $start = if ($p.StartTime) { $p.StartTime.ToString('yyyy-MM-dd HH:mm:ss') } else { '(protected)' }
        Write-Host ('  {0,-10} pid={1,-6} session={2} start={3}' -f $p.Name, $p.Id, $p.SessionId, $start)
    }
}
if ($logonUi.Count -gt 0) {
    Write-Host 'LogonUI.exe 正在交互会话中运行：锁屏界面宿主活跃（强信号）'
} else {
    Write-Host 'LogonUI.exe 未运行：与未锁定状态一致'
}

Write-Host ''
Write-Host '--- 最近锁定/解锁事件 ---'
if ($lockEvents.Count -eq 0) {
    Write-Host '无可用事件'
} else {
    foreach ($ev in ($lockEvents | Select-Object -First 6)) {
        $t = [int]$ev.Properties[0].Value
        $label = if ($t -eq 4) { 'LOCK  ' } else { 'UNLOCK' }
        $sub = if ($ev.Properties.Count -gt 1) { $ev.Properties[1].Value } else { '' }
        '{0}  {1}  id={2}  subscriber={3}' -f $ev.TimeCreated.ToString('yyyy-MM-dd HH:mm:ss'), $label, $ev.Id, $sub | Write-Host
    }
}
