# 一键把 EHXToolbox-iOS 上传到 GitHub，触发 Actions 编译，并把未签名 IPA 下载到本地
#
# 用法：
#   pwsh -File tools/push_to_github.ps1 -Token "ghp_xxx"
#   pwsh -File tools/push_to_github.ps1 -Token "ghp_xxx" -Private
#
# Token 要求（classic PAT）：
#   https://github.com/settings/tokens/new?scopes=repo,workflow&description=ehx-ios-build
#   勾选 repo + workflow 即可，用完可随时在页面 Revoke。

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Token,
    [string]$RepoName = "ehx-toolbox",
    [string]$SourceDir = "",
    [string]$OutDir = "",
    [switch]$Private,
    [int]$TimeoutMinutes = 25
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$ApiBase = "https://api.github.com"
$Headers = @{
    Authorization          = "Bearer $Token"
    Accept                 = "application/vnd.github+json"
    "X-GitHub-Api-Version" = "2022-11-28"
    "User-Agent"           = "ehx-build-bot"
}

# ---------- 路径 ----------
$root = Split-Path -Parent (Split-Path -Parent $PSCommandPath)
if (-not $SourceDir) { $SourceDir = $root }
if (-not $OutDir) { $OutDir = Join-Path (Split-Path -Parent $root) "build-output" }
if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Force -Path $OutDir | Out-Null }

function Write-Step($msg) { Write-Host "==> $msg" -ForegroundColor Cyan }
function Write-Ok($msg) { Write-Host "    $msg" -ForegroundColor Green }
function Write-Warn2($msg) { Write-Host "    $msg" -ForegroundColor Yellow }

function Invoke-Api {
    param(
        [string]$Method,
        [string]$Path,
        $Body,
        [int[]]$ExpectCodes = @(200, 201, 202, 204)
    )
    $uri = if ($Path -like "http*") { $Path } else { "$ApiBase$Path" }
    $params = @{
        Uri         = $uri
        Method      = $Method
        Headers     = $Headers
        ErrorAction = "Stop"
    }
    if ($null -ne $Body) {
        $params.Body = ($Body | ConvertTo-Json -Depth 10 -Compress)
        $params.ContentType = "application/json; charset=utf-8"
    }
    try {
        return Invoke-RestMethod @params
    } catch {
        $code = 0
        try { $code = [int]$_.Exception.Response.StatusCode } catch { }
        $detail = ""
        try { $detail = $_.ErrorDetails.Message } catch { }
        if (-not $detail) { $detail = $_.Exception.Message }
        throw "API $Method $Path 失败 (HTTP $code): $detail"
    }
}

# ---------- 1. 校验 token ----------
Write-Step "校验 GitHub token"
$me = Invoke-Api -Method Get -Path "/user"
$owner = $me.login
Write-Ok "已登录账号: $owner"

try {
    $scopes = (Invoke-WebRequest -Uri "$ApiBase/user" -Headers $Headers -Method Get).Headers["X-OAuth-Scopes"]
    if ($scopes) { Write-Ok "token scopes: $scopes" }
} catch { }

# ---------- 2. 创建 / 复用仓库 ----------
Write-Step "准备仓库 $owner/$RepoName"
$repo = $null
try {
    $repo = Invoke-Api -Method Get -Path "/repos/$owner/$RepoName"
    Write-Warn2 "仓库已存在，将覆盖同名文件"
} catch {
    $repo = $null
}

if (-not $repo) {
    $payload = @{
        name        = $RepoName
        description = "EHX toolbox iOS wrapper - WebView shell"
        private     = [bool]$Private
        has_issues  = $false
        has_wiki    = $false
        auto_init   = $false
    }
    $repo = Invoke-Api -Method Post -Path "/user/repos" -Body $payload
    Write-Ok "仓库已创建: $($repo.html_url)"
} else {
    Write-Ok "复用现有仓库: $($repo.html_url)"
}

$branch = $repo.default_branch
if (-not $branch) { $branch = "main" }
Write-Ok "默认分支: $branch"

# ---------- 3. 上传文件 ----------
Write-Step "收集工程文件"
$skipPattern = '\\(\.git|build|Payload|DerivedData|__pycache__)(\\|$)'
$allFiles = Get-ChildItem -Path $SourceDir -Recurse -File -Force | Where-Object {
    $_.FullName -notmatch $skipPattern -and
    $_.Extension -ne ".ipa" -and
    $_.Name -ne ".DS_Store"
}

# workflow 文件最后传：这样推送过程中不会反复触发构建
$normalFiles = @($allFiles | Where-Object { $_.FullName -notmatch '\\\.github\\workflows\\' })
$wfFiles = @($allFiles | Where-Object { $_.FullName -match '\\\.github\\workflows\\' })
$ordered = @($normalFiles + $wfFiles)

Write-Ok "共 $($ordered.Count) 个文件（其中 workflow $($wfFiles.Count) 个）"

$i = 0
$sw = [System.Diagnostics.Stopwatch]::StartNew()
foreach ($file in $ordered) {
    $i++
    $rel = $file.FullName.Substring($SourceDir.Length).TrimStart('\', '/') -replace '\\', '/'
    $encodedRel = ($rel -split '/' | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/'
    $contentUri = "/repos/$owner/$RepoName/contents/$encodedRel"

    $b64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($file.FullName))
    $body = @{
        message = "add $rel"
        content = $b64
        branch  = $branch
    }

    try {
        Invoke-Api -Method Put -Path $contentUri -Body $body | Out-Null
    } catch {
        # 文件已存在时要带 sha 才能覆盖
        $sha = $null
        try {
            $existing = Invoke-Api -Method Get -Path $contentUri
            if ($existing -and $existing.sha) { $sha = $existing.sha }
        } catch { }
        if (-not $sha) {
            Write-Warn2 ("失败: {0} -> {1}" -f $rel, $_.Exception.Message)
            throw
        }
        $body.sha = $sha
        Invoke-Api -Method Put -Path $contentUri -Body $body | Out-Null
    }
    Write-Host ("    [{0}/{1}] {2}" -f $i, $ordered.Count, $rel)
}
$sw.Stop()
Write-Ok ("上传完成，耗时 {0:N1} 秒" -f $sw.Elapsed.TotalSeconds)

# ---------- 4. 触发 workflow ----------
Write-Step "触发 GitHub Actions 编译"
$wfId = "build-ipa.yml"
$dispatched = $false
for ($try = 1; $try -le 6; $try++) {
    try {
        Invoke-Api -Method Post -Path "/repos/$owner/$RepoName/actions/workflows/$wfId/dispatches" -Body @{ ref = $branch } | Out-Null
        $dispatched = $true
        Write-Ok "已触发 workflow_dispatch"
        break
    } catch {
        if ($try -eq 6) {
            Write-Warn2 "直接触发失败（可能是 GitHub 还没索引到 workflow），改为等待 push 触发的自动运行"
        } else {
            Start-Sleep -Seconds 8
        }
    }
}

# ---------- 5. 等待运行 ----------
Write-Step "等待编译（macOS runner，约 3-6 分钟）"
$deadline = (Get-Date).AddMinutes($TimeoutMinutes)
$run = $null
Start-Sleep -Seconds 10

while ((Get-Date) -lt $deadline) {
    try {
        $resp = Invoke-Api -Method Get -Path "/repos/$owner/$RepoName/actions/runs?per_page=10"
        $candidates = @($resp.workflow_runs | Where-Object {
            $_.path -like "*build-ipa.yml*" -and $_.head_branch -eq $branch
        } | Sort-Object created_at -Descending)

        if ($candidates.Count -gt 0) {
            $run = $candidates[0]
            Write-Host ("    运行 #{0} 状态: {1} / {2}" -f $run.run_number, $run.status, $run.conclusion)
            if ($run.status -eq "completed") { break }
        } else {
            Write-Host "    还没有运行记录，继续等待…"
        }
    } catch {
        Write-Warn2 "查询运行状态失败: $($_.Exception.Message)"
    }
    Start-Sleep -Seconds 15
}

if (-not $run) { throw "超时：没有找到 Actions 运行记录" }
if ($run.status -ne "completed") { throw "超时：编译还没结束（运行 #$($run.run_number) 仍未完成）" }
if ($run.conclusion -ne "success") {
    throw "编译失败（结论: $($run.conclusion)）。查看日志: $($run.html_url)"
}
Write-Ok "编译成功: $($run.html_url)"

# ---------- 6. 下载 artifact ----------
Write-Step "下载 IPA 产物"
$arts = Invoke-Api -Method Get -Path "/repos/$owner/$RepoName/actions/runs/$($run.id)/artifacts"
$artifact = @($arts.artifacts | Where-Object { $_.name -like "*ipa*" }) | Select-Object -First 1
if (-not $artifact) { throw "运行里没有找到 ipa artifact" }
Write-Ok "artifact: $($artifact.name) ($([math]::Round($artifact.size_in_bytes/1MB,2)) MB)"

$dlUrl = "https://api.github.com/repos/$owner/$RepoName/actions/artifacts/$($artifact.id)/zip"
$zipPath = Join-Path $OutDir "artifact.zip"
if (Test-Path $zipPath) { Remove-Item $zipPath -Force }

$handler = [System.Net.Http.HttpClientHandler]::new()
$handler.AllowAutoRedirect = $false
$client = [System.Net.Http.HttpClient]::new($handler)
try {
    $req = [System.Net.Http.HttpRequestMessage]::new([System.Net.Http.HttpMethod]::Get, $dlUrl)
    $null = $req.Headers.TryAddWithoutValidation("Authorization", "Bearer $Token")
    $null = $req.Headers.TryAddWithoutValidation("Accept", "application/vnd.github+json")
    $null = $req.Headers.TryAddWithoutValidation("User-Agent", "ehx-build-bot")

    $resp = $client.SendAsync($req).GetAwaiter().GetResult()
    $code = [int]$resp.StatusCode
    if ($code -eq 200) {
        $bytes = $resp.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()
        [IO.File]::WriteAllBytes($zipPath, $bytes)
    } elseif ($code -ge 300 -and $code -lt 400) {
        $loc = $resp.Headers.Location.AbsoluteUri
        Write-Host "    跟随重定向下载…"
        Invoke-WebRequest -Uri $loc -OutFile $zipPath -UseBasicParsing
    } else {
        throw "下载 artifact 失败 HTTP $code"
    }
} finally {
    $client.Dispose()
}

# ---------- 7. 解包 IPA ----------
Write-Step "解包"
$unzipDir = Join-Path $OutDir "unzipped"
if (Test-Path $unzipDir) { Remove-Item $unzipDir -Recurse -Force }
Expand-Archive -Path $zipPath -DestinationPath $unzipDir -Force

$ipa = Get-ChildItem -Path $unzipDir -Recurse -Filter *.ipa | Select-Object -First 1
if (-not $ipa) { throw "artifact 里没有 ipa 文件" }

$finalIpa = Join-Path $OutDir $ipa.Name
if (Test-Path $finalIpa) { Remove-Item $finalIpa -Force }
Move-Item $ipa.FullName $finalIpa -Force
Remove-Item $zipPath -Force -ErrorAction SilentlyContinue
Remove-Item $unzipDir -Recurse -Force -ErrorAction SilentlyContinue

Write-Host ""
Write-Host "================ 完成 ================" -ForegroundColor Green
Write-Host "IPA 文件   : $finalIpa" -ForegroundColor Green
Write-Host "大小       : $([math]::Round((Get-Item $finalIpa).Length/1MB,2)) MB"
Write-Host "仓库地址   : $($repo.html_url)"
Write-Host "编译记录   : $($run.html_url)"
Write-Host "=====================================" -ForegroundColor Green
