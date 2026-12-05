#!/usr/bin/env pwsh

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$RepoName = "side_myworking"
$RepoUrl = "https://github.com/minegishirei/side_myworking.git"
$RepoPath = Join-Path $HOME $RepoName

if (-not (Test-Path $RepoPath)) {
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        throw "Git is required to download $RepoName."
    }

    git clone $RepoUrl $RepoPath
    if ($LASTEXITCODE -ne 0) {
        throw "Could not clone $RepoName."
    }
}

$DotfilesPath = Join-Path $RepoPath "dotfiles"
$ExtensionsPath = Join-Path $DotfilesPath "extensions.txt"
if (-not (Test-Path $ExtensionsPath) -or
    -not (Test-Path (Join-Path $DotfilesPath "settings.json")) -or
    -not (Test-Path (Join-Path $DotfilesPath "keybindings.json"))) {
    throw "$RepoPath exists but is not a usable $RepoName checkout. It was left unchanged."
}

$VSCode = Get-Command code -ErrorAction SilentlyContinue
if (-not $VSCode) {
    Write-Host "The VS Code CLI (code) was not found. The repository is ready at $RepoPath."
    return
}

$VSCodeUserDir = Join-Path $env:APPDATA "Code\User"
New-Item -ItemType Directory -Force -Path $VSCodeUserDir | Out-Null
$BackupSuffix = Get-Date -Format "yyyyMMdd-HHmmssfff"

foreach ($FileName in @("settings.json", "keybindings.json")) {
    $Source = Join-Path $DotfilesPath $FileName
    $Target = Join-Path $VSCodeUserDir $FileName

    if (Test-Path $Target) {
        $Existing = Get-Item $Target -Force
        if ($Existing.LinkType) {
            throw "$Target is a symbolic link. It was left unchanged; handle it manually before installing."
        }

        $Backup = "$Target.backup.$BackupSuffix"
        Move-Item -LiteralPath $Target -Destination $Backup
        Write-Host "Preserved the previous file at $Backup."
    }

    Copy-Item -LiteralPath $Source -Destination $Target
    Write-Host "Installed $FileName."
}

$SnippetSource = Join-Path $DotfilesPath "snippets\markdown.json"
$SnippetDir = Join-Path $VSCodeUserDir "snippets"
$SnippetTarget = Join-Path $SnippetDir "markdown.json"
New-Item -ItemType Directory -Force -Path $SnippetDir | Out-Null
if (Test-Path $SnippetTarget) {
    $ExistingSnippet = Get-Item $SnippetTarget -Force
    if ($ExistingSnippet.LinkType) {
        throw "$SnippetTarget is a symbolic link. It was left unchanged; handle it manually before installing."
    }

    $SnippetBackup = "$SnippetTarget.backup.$BackupSuffix"
    Move-Item -LiteralPath $SnippetTarget -Destination $SnippetBackup
    Write-Host "Preserved the previous file at $SnippetBackup."
}
Copy-Item -LiteralPath $SnippetSource -Destination $SnippetTarget
Write-Host "Installed Markdown snippets."

Get-Content $ExtensionsPath | ForEach-Object {
    $Extension = $_.Trim()
    if ($Extension -and -not $Extension.StartsWith("#")) {
        & $VSCode.Source --install-extension $Extension
        if ($LASTEXITCODE -ne 0) {
            throw "Could not install VS Code extension $Extension."
        }
    }
}

Write-Host "Installation complete. Previous VS Code settings are preserved as timestamped backups."
