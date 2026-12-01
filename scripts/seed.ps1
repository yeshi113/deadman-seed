# seed.ps1 —— 休眠种子：打包 / 唤醒 / 心跳（Windows，通用版）
#
# 用法：
#   powershell -File seed.ps1 pack     -Source <助手目录> -Out <种子目录> [-Password <密码>]
#   powershell -File seed.ps1 wake     -Seed <种子.7z> -Target <恢复目录> [-Password <密码>]
#   powershell -File seed.ps1 heartbeat -Out <种子目录>
#
# 设计约束（照做，别改）：
#   - 只用 7z 加密（连文件名一起 -mhe=on），不自己造格式
#   - 密码从参数或环境变量 SEED_PASSWORD 取，**不写进任何文件**
#   - 本脚本不联网：推仓库是 git 的事，脚本只管磁盘

param(
  [Parameter(Position = 0)][ValidateSet('pack', 'wake', 'heartbeat')] [string]$Command = 'pack',
  [string]$Source = '',
  [string]$Out = '.',
  [string]$Seed = '',
  [string]$Target = '',
  [string]$Password = ''
)

$ErrorActionPreference = 'Stop'
$sz7z = @('C:\Program Files\7-Zip\7z.exe', '/usr/bin/7z', '/usr/local/bin/7z', "$PSScriptRoot\7zr.exe") |
  Where-Object { Test-Path $_ } | Select-Object -First 1

if (-not $Password -and $env:SEED_PASSWORD) { $Password = $env:SEED_PASSWORD }

function Resolve-7z {
  if (-not $sz7z) { throw '没找到 7z。装 7-Zip，或把 7z.exe / 7zr.exe 放到脚本同目录。' }
  return $sz7z
}

function New-Heartbeat([string]$dir) {
  $hb = @{
    at      = (Get-Date -Format 'o')
    epoch   = [DateTimeOffset]::Now.ToUnixTimeSeconds()
    machine = $env:COMPUTERNAME
    note    = '本地还活着。这个文件超过阈值没更新，云端就可以认为本地不在了。'
  } | ConvertTo-Json -Depth 4
  [IO.File]::WriteAllText((Join-Path $dir '心跳.json'), $hb, (New-Object Text.UTF8Encoding($false)))
  Write-Host "心跳已更新：$(Join-Path $dir '心跳.json')"
}

switch ($Command) {
  'pack' {
    if (-not $Source -or -not (Test-Path $Source)) { throw 'pack: 要给 -Source（助手的工作目录）' }
    if ($Password.Length -lt 8) { throw 'pack: 密码至少 8 位（可以走 -Password 或 $env:SEED_PASSWORD）' }
    New-Item -ItemType Directory -Force -Path $Out | Out-Null
    $z = Resolve-7z
    $stamp = Get-Date -Format 'yyyyMMdd-HHmm'
    $plain = Join-Path $env:TEMP ("seed-src-$stamp.zip")
    $seedPath = Join-Path $Out '种子.7z'
    Remove-Item $plain, $seedPath -Force -ErrorAction SilentlyContinue
    Write-Host "打包 $Source …"
    Compress-Archive -Path (Join-Path $Source '*') -DestinationPath $plain -CompressionLevel Optimal
    & $z a -t7z -mhe=on "-p$Password" '-mx=0' $seedPath $plain | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "7z 加密失败 ($LASTEXITCODE)" }
    Remove-Item $plain -Force -ErrorAction SilentlyContinue
    $mb = [math]::Round((Get-Item $seedPath).Length / 1MB, 2)
    Write-Host "种子完成：$seedPath（$mb MB，已加密）"
    New-Heartbeat $Out
  }

  'heartbeat' {
    if (-not (Test-Path $Out)) { throw 'heartbeat: -Out 指向种子目录' }
    New-Heartbeat $Out
  }

  'wake' {
    if (-not $Seed) { $Seed = Join-Path $Out '种子.7z' }
    if (-not (Test-Path $Seed)) { throw "wake: 找不到 $Seed" }
    if (-not $Password) { $Password = Read-Host '输入种子密码' }
    if (-not $Target) { throw 'wake: 要给 -Target（恢复到哪）' }
    $z = Resolve-7z
    $tmp = Join-Path $env:TEMP ("seed-wake-" + (Get-Date -Format 'yyyyMMddHHmmss'))
    New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    Write-Host '解密中…'
    & $z x "-p$Password" '-y' "-o$tmp" $Seed | Out-Null
    if ($LASTEXITCODE -ne 0) { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue; throw '密码不对，或包坏了' }
    $zip = Get-ChildItem $tmp -Filter '*.zip' | Select-Object -First 1
    if (-not $zip) { throw '包里没有 zip' }
    New-Item -ItemType Directory -Force -Path $Target | Out-Null
    Expand-Archive -LiteralPath $zip.FullName -DestinationPath $Target -Force
    Write-Host "已恢复：$Target"
    $start = Join-Path $Target 'START-HERE.md'
    if (Test-Path $start) {
      Write-Host ''
      Write-Host '--- START-HERE.md 前 20 行 ---'
      Get-Content $start -Encoding UTF8 -TotalCount 20 | ForEach-Object { Write-Host ('  ' + $_) }
    }
    Write-Host "临时目录（可删）：$tmp"
  }
}