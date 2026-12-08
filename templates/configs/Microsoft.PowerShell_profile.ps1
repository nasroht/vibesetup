# PowerShell Profile ($PROFILE) - Catppuccin Mocha + Starship + Autosuggestions + eza + Dynamic Tab Title

# 0. Force UTF-8 Encoding so Starship Powerline Nerd Font glyphs render without mojibake
chcp 65001 | Out-Null
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::InputEncoding  = [System.Text.Encoding]::UTF8
$OutputEncoding           = [System.Text.Encoding]::UTF8

# Mesh Environment Variables
$gatewayKeyPath = Join-Path $HOME '.config/vibesetup/litellm.key'
if (Test-Path -LiteralPath $gatewayKeyPath) {
    $env:LITELLM_API_KEY = ([IO.File]::ReadAllText($gatewayKeyPath)).Trim()
}

# 0b. Fastfetch System Banner
if ($host.Name -eq 'ConsoleHost' -and [Environment]::UserInteractive) {
    if (Get-Command fastfetch -ErrorAction SilentlyContinue) {
        fastfetch
    }
}

# 1. Starship Prompt (uses ~/.config/starship.toml)
if (Get-Command starship -ErrorAction SilentlyContinue) {
    $env:STARSHIP_CONFIG = "$HOME\.config\starship.toml"
    Invoke-Expression (&starship init powershell)
}

# 2. Zsh-style Fish Autosuggestions & Catppuccin Mocha Syntax Highlighting (PSReadLine)
Import-Module PSReadLine
Set-PSReadLineOption -EditMode Windows
if ($PSVersionTable.PSVersion.Major -ge 7) {
    Set-PSReadLineOption -PredictionSource HistoryAndPlugin
    Set-PSReadLineOption -PredictionViewStyle InlineView
    Set-PSReadLineOption -Colors @{
        Command            = '#89B4FA' # Blue
        Parameter          = '#FAB387' # Peach
        Operator           = '#89DCEB' # Sky
        Variable           = '#F5E0DC' # Rosewater
        String             = '#A6E3A1' # Green
        Number             = '#FAB387' # Peach
        Type               = '#F9E2AF' # Yellow
        Comment            = '#6C7086' # Overlay0
        Keyword            = '#CBA6F7' # Mauve
        InlinePrediction   = '#585B70' # Surface2
    }
}

# 2b. Dynamic Windows Terminal Tab Title
# Intercepts Enter to dynamically set tab title to the active running command,
# then restores tab title to the current folder when returning to the prompt.
Set-PSReadLineKeyHandler -Chord Enter -ScriptBlock {
    $line = $null
    $cursor = $null
    [Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$line, [ref]$cursor)
    if ($line -and $line.Trim()) {
        $firstWord = ($line.Trim() -split '\s+')[0]
        $cmdName = [System.IO.Path]::GetFileNameWithoutExtension($firstWord)
        if ($cmdName) {
            $host.UI.RawUI.WindowTitle = "$cmdName"
        }
    }
    [Microsoft.PowerShell.PSConsoleReadLine]::AcceptLine()
}

# Hook prompt function to reset tab title when idle at prompt
if (Test-Path function:prompt) {
    $__origPrompt = $function:prompt
    function prompt {
        $folder = Split-Path -Leaf (Get-Location)
        if (-not $folder) { $folder = (Get-Location).Path }
        $host.UI.RawUI.WindowTitle = "pwsh: $folder"
        & $__origPrompt
    }
}

# 3. Modern ls alias (eza) & Catppuccin Mocha TUI Suite (bat, fzf, fastfetch, yazi, bottom)
if (Get-Command eza -ErrorAction SilentlyContinue) {
    Remove-Item Alias:ls -Force -ErrorAction SilentlyContinue
    function ll { eza --long --header --group --git --icons @args }
    function ls { eza --icons @args }
}

$env:BAT_THEME = "Catppuccin Mocha"
$env:FZF_DEFAULT_OPTS = "--color=bg+:#313244,bg:#1e1e2e,spinner:#f5e0dc,hl:#f38ba8 --color=fg:#cdd6f4,header:#f38ba8,info:#cba6f7,pointer:#f5e0dc --color=marker:#b4befe,fg+:#cdd6f4,prompt:#cba6f7,hl+:#f38ba8 --color=selected-bg:#45475a --color=border:#6c7086,label:#cdd6f4"

function ff { fastfetch @args }

if (Get-Command btm -ErrorAction SilentlyContinue) {
    Set-Alias -Name top -Value btm
}

function y {
    $tmp = [System.IO.Path]::GetTempFileName()
    yazi @args --cwd-file="$tmp"
    $cwd = Get-Content -Path $tmp -Encoding UTF8 -ErrorAction SilentlyContinue
    if (-not [String]::IsNullOrEmpty($cwd) -and $cwd -ne $PWD.Path) {
        Set-Location -LiteralPath $cwd
    }
    Remove-Item -Path $tmp -Force -ErrorAction SilentlyContinue
}

# 4. Sovereign AI Mesh CLI Helpers
if (-not ($env:PATH -split ';').Contains("C:\Scripts")) {
    $env:PATH = "$env:PATH;C:\Scripts"
}
function vibe-search { & "C:\Scripts\vibe-search.ps1" @args }
function vibe-deck   { & "C:\Scripts\vibe-deck.ps1" @args }
