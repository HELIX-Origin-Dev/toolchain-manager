# ==============================================================================
# Shared UI, Banner, Confirmation & Pause Helpers
# ==============================================================================

function Write-ActionBanner {
    param([Parameter(Mandatory)][string]$Title)
    Write-Host ''
    Write-Host "  $Title" -ForegroundColor Cyan
    Write-Host ('  ' + ('-' * 76)) -ForegroundColor DarkGray
    Write-Host ''
}

function Confirm-PtmAction {
    param(
        [Parameter(Mandatory)][string]$Prompt,
        [switch]$DefaultYes
    )
    $suffix = if ($DefaultYes) { '[Y/n]' } else { '[y/N]' }
    $ans = (Read-Host "  $Prompt $suffix").Trim()
    if ([string]::IsNullOrWhiteSpace($ans)) { return [bool]$DefaultYes }
    return ($ans -match '^[yY](es)?$')
}

function Wait-PtmFinish {
    param([switch]$NoPause)
    if ($NoPause -or $env:PTM_NO_PAUSE -eq '1') { return }
    Write-Host ''
    Write-Host '  Press any key to continue...' -ForegroundColor DarkGray -NoNewline
    try {
        if (-not [Console]::IsInputRedirected) {
            $null = [Console]::ReadKey($true)
            Write-Host ''
            return
        }
    } catch {}
    Read-Host | Out-Null
}
