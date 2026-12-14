# windows-idle-power-guard

**简体中文** | [English](README.en.md)

Windows 空闲自动降功耗守护脚本。不装任何第三方软件，只用系统自带的电源计划 + 键鼠空闲检测。

人走了就自动切省电计划，一碰键盘立刻切回性能计划——省电和"不卡"不用二选一。

## 它解决什么问题

台式机常年开着跑开发，人不在时 CPU 还在按满血策略待机，白白烧电。
Windows 自带的"多长时间后关闭显示器/进入睡眠"太粗暴：睡下去再唤醒要等，跑后台任务又容易被掐断。

这个脚本干的事很简单：

- 键鼠 **空闲满 5 分钟** 且 **CPU 占用 < 15%** → 切到省电电源计划
- 键盘鼠标一动（**空闲 < 60 秒**）或 **CPU ≥ 25%** → 立刻切回性能计划
- 每 2 秒判断一次，正常运行时几乎不占资源

## 实测效果

测试机：i5-13400（10 核 16 线程，基准 2.5GHz / 睿频 4.6GHz）+ 16GB，Windows 11 专业版。

| 场景 | 电源计划 | 实际表现 |
|---|---|---|
| 空闲 5 分钟后 | 省电计划 | 处理器上限约 1.5GHz，封装功耗明显下降 |
| 敲键盘 / 编译 | 性能计划 | 立刻回到 3.9~4.1GHz 睿频 |

> 注意：Intel 12 代以后的机型，"最大处理器状态"百分比压不住睿频（实测设 60% 仍在 3.9GHz），必须同时关闭「处理器性能提升模式」才能真降到基频附近。详见下方「省电计划怎么配」。

## 文件说明

| 文件 | 作用 |
|---|---|
| `cpu-auto.ps1` | 守护主脚本，轮询键鼠空闲与 CPU 占用，自动切换电源计划 |
| `install.ps1` | 一键装到开机启动项（生成快捷方式，不需要管理员） |

## 快速开始

### 1. 先准备两个电源计划

脚本按**名字**找电源计划，默认是 `Balanced`（性能）和 `Power saver`（省电）。
中文系统里名字是「平衡」「节能」，用参数传进去即可：

```powershell
powercfg /list
```

### 2. 省电计划怎么配（关键一步）

复制一份计划再改，别动系统默认的：

```powershell
# 复制当前计划，得到新 GUID
powercfg /duplicatescheme SCHEME_BALANCED

# 把上限压到 60%，并关闭睿频
powercfg /setacvalueindex <新GUID> SUB_PROCESSOR PROCTHROTTLEMAX 60
powercfg /setacvalueindex <新GUID> SUB_PROCESSOR be337238-0d82-4146-a960-4f3749d470c7 0
```

`be337238-0d82-4146-a960-4f3749d470c7` 是「处理器性能提升模式」，设 0 = 关闭睿频。
不关这一项，光调百分比对 12 代以后的 Intel 无效。

### 3. 直接跑

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\cpu-auto.ps1 `
  -PerfPlanName "平衡" -IdlePlanName "1.5G待机"
```

### 4. 装成开机自启

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\install.ps1 `
  -PerfPlanName "平衡" -IdlePlanName "1.5G待机"
```

会在 `shell:startup` 里生成一个隐藏窗口的启动快捷方式。

## 参数

| 参数 | 默认值 | 说明 |
|---|---|---|
| `-PerfPlanName` | `Balanced` | 干活时用的电源计划名（按 `powercfg /list` 里括号中的名字） |
| `-IdlePlanName` | `Power saver` | 空闲时用的电源计划名 |
| `-IdleSeconds` | `300` | 键鼠空闲多少秒后判定为"人走了" |
| `-IdleCpuThreshold` | `15` | 判定空闲时 CPU 占用上限（%） |
| `-WakeSeconds` | `60` | 空闲秒数小于它就直接唤醒（有输入） |
| `-WakeCpuThreshold` | `25` | CPU 占用达到它就切回性能计划（%） |
| `-PollSeconds` | `2` | 轮询间隔（秒） |

## 怎么停

```powershell
Get-CimInstance Win32_Process |
  Where-Object { $_.CommandLine -like '*cpu-auto.ps1*' } |
  ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
```

## 已知限制

- 只认键盘鼠标。纯远程桌面/挂机下载这种"人在用但没碰键鼠"的场景，会被误判成空闲——把 `-IdleSeconds` 调大即可。
- 电源计划是按名字匹配的，名字里有空格要加引号。
- 需要能读 `Win32_Processor` 的普通用户权限，不需要管理员。

## License

MIT
