# 在 Windows 10/11 上一键编译原生无黑框 Vault 文件库.exe 并打包便携版 ZIP
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
$OutDir = Join-Path $Root "dist\Vault-Windows-x64"
$ZipPath = Join-Path $Root "dist\Vault-2.0.0-Windows-x64.zip"

if (Test-Path $OutDir) { Remove-Item -Recurse -Force $OutDir }
New-Item -ItemType Directory -Force -Path (Join-Path $OutDir "server") | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $OutDir "runtime") | Out-Null

# 复制前端与服务端文件
foreach ($f in @("server.js","index.html","styles.css","app.js","vault-import.js","package.json")) {
  Copy-Item (Join-Path $Root $f) (Join-Path $OutDir "server\$f") -Force
}
Copy-Item (Join-Path $PSScriptRoot "Start-Vault.vbs") $OutDir -Force
Copy-Item (Join-Path $PSScriptRoot "Start-Vault.bat") $OutDir -Force

# 编译原生 .exe（使用 Windows 内置 .NET Framework 4.0 csc.exe）
$csc = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (Test-Path $csc) {
  & $csc /target:winexe /optimize+ /r:System.Windows.Forms.dll "/out:$OutDir\Vault 文件库.exe" (Join-Path $PSScriptRoot "VaultLauncher.cs")
  Write-Host "已生成原生启动器: $OutDir\Vault 文件库.exe"
}

# 复制本机 node.exe 作为内置运行时
$nodeCmd = Get-Command node.exe -ErrorAction SilentlyContinue
if ($nodeCmd) {
  Copy-Item $nodeCmd.Source (Join-Path $OutDir "runtime\node.exe") -Force
  Write-Host "已内置便携版 node.exe"
}

if (Test-Path $ZipPath) { Remove-Item -Force $ZipPath }
Compress-Archive -Path "$OutDir\*" -DestinationPath $ZipPath -Force
Write-Host "打包完成: $ZipPath"
