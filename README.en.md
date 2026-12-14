# windows-idle-power-guard

[简体中文](README.md) | **English**

An idle-aware power-plan daemon for Windows. No third-party software, no kernel driver — just the two power plans Windows already ships with, plus keyboard/mouse idle detection.

Walk away and it drops the CPU into a low-power plan. Touch the keyboard and it's back at full speed within one poll interval. Saving power and staying responsive don't have to be a trade-off.

## The problem

A dev desktop left running all day still idles on a performance power plan, burning watts for nothing. The built-in "turn off display / sleep after N minutes" is too blunt: waking up costs time, and background builds get killed.

This script does one narrow thing:

- Keyboard/mouse idle for **5 minutes** *and* CPU under **15%** → switch to the power-saving plan
- Any input (**idle < 60s**) or CPU at or above **25%** → switch back to the performance plan
- Evaluates every 2 seconds; negligible CPU and memory footprint

## Measured on real hardware

Test box: Intel Core i5-13400 (10C/16T, 2.5 GHz base / 4.6 GHz turbo), 16 GB RAM, Windows 11 Pro.

| Scenario | Plan | Observed |
|---|---|---|
| After 5 min idle | power-saving plan | frequency capped near 1.5 GHz, package power drops noticeably |
| Typing / compiling | performance plan | back to 3.9–4.1 GHz turbo immediately |

> **Gotcha worth knowing:** on Intel 12th gen and newer, lowering "Maximum processor state" does *not* cap turbo. We measured 60% still running at 3.9 GHz. You must also disable **Processor performance boost mode** to actually fall back near base clock. Details below.

## Files

| File | Purpose |
|---|---|
| `cpu-auto.ps1` | The daemon: polls idle time and CPU load, switches power plans |
| `install.ps1` | Adds a hidden startup shortcut for the current user (no admin needed) |

## Quick start

### 1. Prepare two power plans

The script finds plans **by name** (the text in parentheses from `powercfg /list`). Defaults are `Balanced` and `Power saver`; on a localized Windows pass your own names.

```powershell
powercfg /list
```

### 2. Configure the low-power plan (the important part)

Duplicate a plan first — don't modify the built-in one:

```powershell
# duplicate the current plan, note the new GUID it prints
powercfg /duplicatescheme SCHEME_BALANCED

# cap the processor at 60% and disable turbo boost
powercfg /setacvalueindex <NEW-GUID> SUB_PROCESSOR PROCTHROTTLEMAX 60
powercfg /setacvalueindex <NEW-GUID> SUB_PROCESSOR be337238-0d82-4146-a960-4f3749d470c7 0
```

`be337238-0d82-4146-a960-4f3749d470c7` is *Processor performance boost mode*; `0` disables boost. Skipping it makes the percentage setting a no-op on 12th-gen-and-newer Intel.

### 3. Run it

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\cpu-auto.ps1 `
  -PerfPlanName "Balanced" -IdlePlanName "Power saver"
```

### 4. Install as a startup task

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\install.ps1 `
  -PerfPlanName "Balanced" -IdlePlanName "Power saver"
```

Creates a hidden-window shortcut in `shell:startup`.

## Parameters

| Parameter | Default | Meaning |
|---|---|---|
| `-PerfPlanName` | `Balanced` | Plan used while you work (name as shown by `powercfg /list`) |
| `-IdlePlanName` | `Power saver` | Plan used when idle |
| `-IdleSeconds` | `300` | Idle seconds before treating you as away |
| `-IdleCpuThreshold` | `15` | CPU load ceiling (%) for the idle decision |
| `-WakeSeconds` | `60` | Idle below this counts as "you're here" → switch back |
| `-WakeCpuThreshold` | `25` | CPU load (%) that forces the performance plan |
| `-PollSeconds` | `2` | Poll interval (seconds) |

## How to stop it

```powershell
Get-CimInstance Win32_Process |
  Where-Object { $_.CommandLine -like '*cpu-auto.ps1*' } |
  ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
```

## Known limitations

- **Keyboard and mouse only.** A long RDP session or unattended download with nobody touching input will be treated as idle — raise `-IdleSeconds` for that.
- Plans are matched by name, so quote names containing spaces.
- Needs an ordinary user account able to read `Win32_Processor`; no elevation required.

## Related finding: idle GPU not entering a low-power state

While measuring this box we also hit a separate idle-power issue worth documenting: an NVIDIA mining card (P106-100) sat at **P0, 29 W, 1506 MHz** at 0% utilization because its memory clock stayed pinned at 4006 MHz. Once the process holding GPU memory exited, it fell to **P8, 139 MHz / 405 MHz, ~9 W**.

Note that `nvidia-smi -lgc` and `-ac` both report "not supported" on mining BIOSes, and lowering the power limit (`-pl`) does **not** cause the P8 transition — we A/B tested it. Idle P-state is decided by whether something is using the card, not by the cap.

## License

MIT
