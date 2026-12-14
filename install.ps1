<#
.SYNOPSIS
    把 cpu-auto.ps1 装进当前用户的开机启动项。

.DESCRIPTION
    在 shell:startup 里生成一个快捷方式，目标为 pwsh.exe（没有就退回 powershell.exe），
    参数里带上脚本路径和两个电源计划名，窗口隐藏。
    只写当前用户启动目录，不需要管理员权限。

.PARAMETER PerfPlanName
    性能计划名，默认 Balanced。

.PARAMETER IdlePlanName
    省电计划名，默认 Power saver。

.EXAMPLE
    .\install.ps1 -PerfPlanName "平衡" -IdlePlanName "1.5G待机"
#>
[CmdletBinding()]
param(
    [string]$PerfPlanName = 'Balanced',
    [string]$IdlePlanName = 'Power saver'
)

$ErrorActionPreference = 'Stop'

$scriptPath = Join-Path $PSScriptRoot 'cpu-auto.ps1'
if (-not (Test-Path -LiteralPath $scriptPath)) {
    throw "找不到主脚本：$scriptPath"
}

$hostPath = (Get-Command pwsh -ErrorAction SilentlyContinue).Source
if (-not $hostPath) {
    $hostPath = (Get-Command powershell -ErrorAction SilentlyContinue).Source
}
if (-not $hostPath) {
    throw '既没有 pwsh 也没有 powershell，无法创建启动项'
}

$startupDir = [Environment]::GetFolderPath('Startup')
$linkPath   = Join-Path $startupDir 'CPU自动省电.lnk'

$argLine = '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" -PerfPlanName "{1}" -IdlePlanName "{2}"' -f $scriptPath, $PerfPlanName, $IdlePlanName

$wsh      = New-Object -ComObject WScript.Shell
$shortcut = $wsh.CreateShortcut($linkPath)
$shortcut.TargetPath       = $hostPath
$shortcut.Arguments        = $argLine
$shortcut.WorkingDirectory = $PSScriptRoot
$shortcut.WindowStyle      = 7
$shortcut.Description      = 'CPU 空闲自动省电守护'
$shortcut.Save()

Write-Host "已创建启动项：$linkPath"
Write-Host "程序：$hostPath"
Write-Host "参数：$argLine"
Write-Host ''
Write-Host '下次登录生效。想立刻开始可以手动跑一次：'
Write-Host "  & `"$hostPath`" -NoProfile -ExecutionPolicy Bypass -File `"$scriptPath`" -PerfPlanName `"$PerfPlanName`" -IdlePlanName `"$IdlePlanName`""
Write-Host ''
Write-Host '想卸载：删掉上面的 .lnk，再结束 cpu-auto.ps1 进程即可。'
