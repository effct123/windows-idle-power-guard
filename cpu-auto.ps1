<#
.SYNOPSIS
    Windows 空闲自动降功耗守护脚本。

.DESCRIPTION
    按键盘鼠标空闲时长和 CPU 占用率，在两个电源计划之间自动切换：
    空闲够久 → 省电计划；有输入或 CPU 忙 → 性能计划。
    每 2 秒判断一次，常驻内存占用很小。

.PARAMETER PerfPlanName
    干活时用的电源计划名，取 powercfg /list 括号里的名字。默认 Balanced。

.PARAMETER IdlePlanName
    空闲时用的电源计划名。默认 Power saver。

.PARAMETER IdleSeconds
    键鼠空闲多少秒之后判定为"人走了"。默认 300。

.PARAMETER IdleCpuThreshold
    判定空闲时 CPU 占用的上限（百分比）。默认 15。

.PARAMETER WakeSeconds
    空闲时长小于这个值就当有输入，直接切回性能计划。默认 60。

.PARAMETER WakeCpuThreshold
    CPU 占用达到这个值就切回性能计划（百分比）。默认 25。

.PARAMETER PollSeconds
    轮询间隔秒数。默认 2。

.EXAMPLE
    .\cpu-auto.ps1 -PerfPlanName "平衡" -IdlePlanName "1.5G待机"

.EXAMPLE
    .\cpu-auto.ps1 -PerfPlanName "Balanced" -IdlePlanName "Power saver" -IdleSeconds 600
#>
[CmdletBinding()]
param(
    [string]$PerfPlanName  = 'Balanced',
    [string]$IdlePlanName  = 'Power saver',
    [int]$IdleSeconds      = 300,
    [int]$IdleCpuThreshold = 15,
    [int]$WakeSeconds      = 60,
    [int]$WakeCpuThreshold = 25,
    [int]$PollSeconds      = 2
)

$ErrorActionPreference = 'Stop'

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public static class IdleTime {
    [StructLayout(LayoutKind.Sequential)]
    private struct LASTINPUTINFO {
        public uint cbSize;
        public uint dwTime;
    }

    [DllImport("user32.dll")]
    private static extern bool GetLastInputInfo(ref LASTINPUTINFO plii);

    public static uint Seconds {
        get {
            LASTINPUTINFO info = new LASTINPUTINFO();
            info.cbSize = (uint)Marshal.SizeOf(info);
            if (!GetLastInputInfo(ref info)) { return 0; }
            return ((uint)Environment.TickCount - info.dwTime) / 1000;
        }
    }
}
"@

$script:GuidPattern = '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'

function Get-PowerPlanTable {
    $table = @{}
    foreach ($line in (powercfg /list)) {
        if ($line -match "($script:GuidPattern).*?\(([^)]+)\)") {
            $table[$matches[2].Trim()] = $matches[1].ToLower()
        }
    }
    return $table
}

function Get-ActivePlanGuid {
    foreach ($line in (powercfg /getactivescheme)) {
        if ($line -match $script:GuidPattern) { return $matches[0].ToLower() }
    }
    return ''
}

$plans = Get-PowerPlanTable
if (-not $plans.ContainsKey($PerfPlanName)) {
    throw "找不到电源计划 '$PerfPlanName'，可用的是：$($plans.Keys -join ' / ')"
}
if (-not $plans.ContainsKey($IdlePlanName)) {
    throw "找不到电源计划 '$IdlePlanName'，可用的是：$($plans.Keys -join ' / ')"
}

$perfGuid = $plans[$PerfPlanName]
$idleGuid = $plans[$IdlePlanName]

Write-Host "[cpu-auto] 性能计划：$PerfPlanName  $perfGuid"
Write-Host "[cpu-auto] 省电计划：$IdlePlanName  $idleGuid"
Write-Host "[cpu-auto] 规则：空闲 >= ${IdleSeconds}s 且 CPU < ${IdleCpuThreshold}% 切省电；有输入或 CPU >= ${WakeCpuThreshold}% 切回性能"

while ($true) {
    try {
        $idle = [IdleTime]::Seconds
        $cpu  = [int](Get-CimInstance Win32_Processor -ErrorAction Stop |
                      Select-Object -First 1).LoadPercentage
        $cur  = Get-ActivePlanGuid
        $now  = Get-Date -Format 'HH:mm:ss'

        if ($idle -ge $IdleSeconds -and $cpu -lt $IdleCpuThreshold) {
            if ($cur -ne $idleGuid) {
                powercfg /setactive $idleGuid | Out-Null
                Write-Host "[cpu-auto] $now  空闲 ${idle}s / CPU ${cpu}%  →  切省电"
            }
        }
        elseif ($idle -lt $WakeSeconds -or $cpu -ge $WakeCpuThreshold) {
            if ($cur -ne $perfGuid) {
                powercfg /setactive $perfGuid | Out-Null
                Write-Host "[cpu-auto] $now  有活动 ${idle}s / CPU ${cpu}%  →  切性能"
            }
        }
    }
    catch {
        Write-Warning "[cpu-auto] 本轮判断失败：$($_.Exception.Message)"
    }
    Start-Sleep -Seconds $PollSeconds
}
