param(
    [Parameter(Mandatory = $true)]
    [string]$TaskFile,

    [ValidateSet("read-only", "workspace-write", "danger-full-access")]
    [string]$Sandbox = "workspace-write",

    [string]$Model = "gpt-6.2-sol",

    [ValidateSet("low", "medium", "high")]
    [string]$ReasoningEffort = "medium",

    [string]$OutputFile = ""
)

$ErrorActionPreference = "Stop"
[Console]::InputEncoding = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

function Resolve-CodexBinary {
    $cmd = Get-Command codex -ErrorAction SilentlyContinue
    if ($cmd) {
        return $cmd.Source
    }

    $extRoot = Join-Path $env:USERPROFILE ".vscode\extensions"
    if (Test-Path $extRoot) {
        $candidates = Get-ChildItem -Path $extRoot -Directory -Filter "openai.chatgpt-*" -ErrorAction SilentlyContinue |
            Sort-Object Name -Descending
        foreach ($dir in $candidates) {
            $exe = Join-Path $dir.FullName "bin\windows-x86_64\codex.exe"
            if (Test-Path $exe) {
                return $exe
            }
        }
    }

    throw "未找到 codex.exe。请安装 Codex CLI 或检查 VS Code OpenAI 扩展目录。"
}

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$resolvedTask = if ([System.IO.Path]::IsPathRooted($TaskFile)) {
    $TaskFile
} else {
    Join-Path $repoRoot $TaskFile
}

if (-not (Test-Path $resolvedTask)) {
    throw "任务单不存在: $resolvedTask"
}

$codexExe = Resolve-CodexBinary
Write-Host "[ACE Coordinator] Using Codex: $codexExe"

$taskName = [System.IO.Path]::GetFileNameWithoutExtension($resolvedTask)
if ([string]::IsNullOrWhiteSpace($OutputFile)) {
    $reportDir = Join-Path $repoRoot "docs\tasks\reports"
    if (-not (Test-Path $reportDir)) {
        New-Item -ItemType Directory -Path $reportDir -Force | Out-Null
    }
    $OutputFile = Join-Path $reportDir "$taskName-report.md"
}

$taskRelPath = $resolvedTask.Replace($repoRoot, "").TrimStart("\", "/")
$prompt = @"
你是 ACE Music Player 项目的执行工程师（Codex）。
请按以下顺序完成本次书面任务：
1. 先阅读仓库根目录的 AGENTS.md 和 docs/ARCHITECTURE.md，严格遵守规范与架构约束。
2. 阅读并完整执行任务单：$taskRelPath
3. 只修改与本任务直接相关的文件，禁止越界改动。
4. 在最终回复中用简洁中文汇报：
   - 修改/新增的文件清单
   - 执行过的验证命令及结果
   - 任何需要注意的问题或给架构师的建议
"@

$argsList = @(
    "exec",
    "-C", $repoRoot,
    "--trust",
    "-s", $Sandbox,
    "-c", 'approval_policy="never"',
    "-c", 'windows.sandbox="unelevated"',
    "-c", "model_reasoning_effort=`"$ReasoningEffort`"",
    "-o", $OutputFile
)

if (-not [string]::IsNullOrWhiteSpace($Model)) {
    $argsList += @("-m", $Model)
}

$argsList += "-"

Write-Host "[ACE Coordinator] Dispatching task: $taskRelPath"
Write-Host "[ACE Coordinator] Report output: $OutputFile"

$prompt | & $codexExe @argsList
$exitCode = $LASTEXITCODE

if ($exitCode -ne 0) {
    throw "Codex 执行失败，退出码: $exitCode"
}

Write-Host "[ACE Coordinator] Codex finished successfully."
