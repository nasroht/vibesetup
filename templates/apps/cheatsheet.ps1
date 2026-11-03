<#
.SYNOPSIS
    cheatsheet - Sovereign AI Mesh & Desktop Cheat Sheet CLI for Windows
.DESCRIPTION
    Renders a Catppuccin Mocha terminal dashboard or toggles the floating HUD overlay.
#>

[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [Alias("g", "hud")]
    [switch]$Gui,

    [Parameter()]
    [Alias("j")]
    [switch]$Json
)

# Set UTF-8 encoding for box drawing characters
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$repoDir = if (Test-Path "$HOME\Documents\antigravity\vibesetup") { "$HOME\Documents\antigravity\vibesetup" } elseif (Test-Path "$env:USERPROFILE\Documents\antigravity\vibesetup") { "$env:USERPROFILE\Documents\antigravity\vibesetup" } else { "C:\Scripts" }

if ($Json) {
    $jsonPath = Join-Path $repoDir "templates\cheatsheet.json"
    if (-not (Test-Path $jsonPath)) {
        $jsonPath = "C:\Scripts\cheatsheet.json"
    }
    if (Test-Path $jsonPath) {
        Get-Content $jsonPath -Raw
    }
    exit 0
}

if ($Gui) {
    $htmlPath = "C:\Scripts\cheatsheet.html"
    if (-not (Test-Path $htmlPath)) {
        $htmlPath = Join-Path $repoDir "templates\cheatsheet.html"
    }
    if (Test-Path $htmlPath) {
        Start-Process $htmlPath
    } else {
        Add-Type -AssemblyName System.Windows.Forms
        [System.Windows.Forms.SendKeys]::SendWait("%<")
    }
    exit 0
}

# ANSI 24-bit TrueColor sequences (Catppuccin Mocha palette)
$esc = [char]27
$reset    = "$esc[0m"
$bold     = "$esc[1m"
$dim      = "$esc[2m"

$mauve    = "$esc[38;2;203;166;247m"
$blue     = "$esc[38;2;137;180;250m"
$lavender = "$esc[38;2;180;190;254m"
$sapphire = "$esc[38;2;116;199;236m"
$green    = "$esc[38;2;166;227;161m"
$peach    = "$esc[38;2;250;179;135m"
$yellow   = "$esc[38;2;249;226;175m"
$red      = "$esc[38;2;243;139;168m"
$text     = "$esc[38;2;205;214;244m"
$subtext  = "$esc[38;2;166;173;200m"

$bar = "─" * 76

Write-Host ""
Write-Host "$bold$mauve⚡ Sovereign AI Mesh & Desktop Cheat Sheet (Windows 11 & Cross-Device)$reset"
Write-Host "$subtext`Central Gateway: $sapphire`http://mac-llm:4000/v1$subtext  |  HUD Overlay: $yellow`Alt + <$subtext  |  Run $yellow`cheatsheet -Gui$subtext for web HUD$reset"
Write-Host ""

# Section 1: Workspaces & Window Snapping (Unified Hyprland / Komorebi Binds)
Write-Host "$bold$blue┌── 🚀 Workspaces & Desktops (Win + 1..6) $($bar.Substring(0, 40))┐$reset"
Write-Host "$blue│$reset  ${lavender}Win + 1$reset        Desktop 1: Web (Browsers)"
Write-Host "$blue│$reset  ${lavender}Win + 2$reset        Desktop 2: Code (VS Code / OpenCode / Codex / Paseo)"
Write-Host "$blue│$reset  ${lavender}Win + 3$reset        Desktop 3: Term (PowerShell / Terminal)"
Write-Host "$blue│$reset  ${lavender}Win + 4$reset        Desktop 4: Gaming (WoW / Steam / Battle.net - Un-tiled)"
Write-Host "$blue│$reset  ${lavender}Win + 5$reset        Desktop 5: Discord"
Write-Host "$blue│$reset  ${lavender}Win + 6$reset        Desktop 6: Spotify"
Write-Host "$blue│$reset  ${lavender}Win + Shift + 1..6$reset Move active window to Desktop N"
Write-Host "$blue│$reset  ${lavender}Win + Arrows$reset   Navigate focus (Left / Right / Up / Down)"
Write-Host "$blue│$reset  ${lavender}Win+Shift+Arrows$reset Move active window direction"
Write-Host "$blue│$reset  ${lavender}Win + Shift + Enter$reset Promote window to master stack"
Write-Host "$blue│$reset  ${lavender}Win + Q$reset        Launch Terminal (Ghostty / Windows Terminal)"
Write-Host "$blue│$reset  ${lavender}Win + C$reset        Close active window"
Write-Host "$blue│$reset  ${lavender}Win + V$reset        Toggle Floating window"
Write-Host "$blue│$reset  ${lavender}Win + M$reset        Toggle Fullscreen / Monocle"
Write-Host "$blue│$reset  ${lavender}Win + Space$reset    App Search / Launcher (Flow / Wofi)"
Write-Host "$blue│$reset  ${lavender}Win + L$reset        Lock workstation (Windows Lock / Hyprlock)"
Write-Host "$blue│$reset  ${lavender}Win + < or \$reset   Toggle this Cheatsheet HUD"
Write-Host "$blue│$reset  ${lavender}Alt + Space$reset    Dropdown Quake terminal"
Write-Host "$blue│$reset  ${lavender}Win + A$reset        Audio Mixer (EarTrumpet / pwvucontrol)"
Write-Host "$blue│$reset  ${lavender}Win + Ctrl + A$reset Instant Audio Output switch (Headphones / Speakers)"
Write-Host "$blue└───$bar┘$reset"
Write-Host ""

# Section 2: vibe-img 4 Options
Write-Host "$bold$peach┌── 🎨 vibe-img Unified Imaging CLI (FLUX.2 Klein 4B + Real-ESRGAN x4) $($bar.Substring(0, 9))┐$reset"
Write-Host "$peach│$reset  ${green}1. wallpaper$reset  $bold`16:9 + Real-ESRGAN x4 neural upscale to 8K (7680x4288):$reset"
Write-Host "$peach│$reset     ${subtext}vibe-img wallpaper -Prompt `"cyberpunk neon skyscrapers at dusk`"$reset"
Write-Host "$peach│$reset  ${green}2. icon$reset       $bold`1024x1024 + rembg transparency + multi-res Windows .ico:$reset"
Write-Host "$peach│$reset     ${subtext}vibe-img icon -Prompt `"shield gaming badge`" -Output `"badge`"$reset"
Write-Host "$peach│$reset  ${green}3. generate$reset   $bold`Custom aspect ratios (1:1, 16:9, 9:16, 4:3, 21:9):$reset"
Write-Host "$peach│$reset     ${subtext}vibe-img generate -Prompt `"retro synthwave sunset`" -Aspect 16:9$reset"
Write-Host "$peach│$reset  ${green}4. edit$reset       $bold`Image-to-image / multi-reference condition editing:$reset"
Write-Host "$peach│$reset     ${subtext}vibe-img edit -Input `"photo.png`" -Prompt `"add neon visor and rain reflections`"$reset"
Write-Host "$peach│$reset  $dim`Runs on RTX 5080 speed node; files default to current working directory.$reset"
Write-Host "$peach└───$bar┘$reset"
Write-Host ""

# Section 3: Sovereign Models
Write-Host "$bold$sapphire┌── ⚡ Sovereign AI Models & Inference Grid $($bar.Substring(0, 35))┐$reset"
Write-Host "$sapphire│$reset  ${lavender}vibe-fast$reset      $bold`Qwen3 14B Q4_K_M$reset (RTX 5080, native tools, 24,576-token context)"
Write-Host "$sapphire│$reset  ${lavender}vibe-deep$reset      $bold`Qwen3 30B MoE$reset (Mac M2 Pro, 24,576-token context)"
Write-Host "$sapphire│$reset  ${lavender}vibe-research$reset  $bold`BigBang-v1 21GB$reset (research/JIT acceptance pending; no cloud fallback)"
Write-Host "$sapphire│$reset     ${subtext}aichat -m litellm:vibe-research `"Deep comparative analysis of eBPF vs DPDK`"$reset"
Write-Host "$sapphire│$reset     ${subtext}mods -m vibe-research `"Literature synthesis`"$reset"
Write-Host "$sapphire└───$bar┘$reset"
Write-Host ""

# Section 4: AI Tools Stack
Write-Host "$bold$mauve┌── 🤖 AI Tools Stack (CLI & IDE Agents) $($bar.Substring(0, 38))┐$reset"
Write-Host "$mauve│$reset  ${green}opencode$reset       Autonomous coding agent: ${subtext}opencode$reset"
Write-Host "$mauve│$reset  ${green}mods$reset           Unix piping & CLI reasoning: ${subtext}cat log.txt | mods -m vibe-fast `"find bug`"$reset"
Write-Host "$mauve│$reset  ${green}aichat$reset         Instant terminal REPL: ${subtext}aichat -m litellm:vibe-fast$reset"
Write-Host "$mauve│$reset  ${green}Continue$reset       VS Code inline code edits (${lavender}Ctrl+I$reset) & chat (${lavender}Ctrl+L$reset)"
Write-Host "$mauve│$reset  ${green}Roo Code$reset       Autonomous multi-tool agent in VS Code sidebar"
Write-Host "$mauve└───$bar┘$reset"
Write-Host ""

# Section 5: Coffee Mode & Parachute
Write-Host "$bold$yellow┌── ☕ Coffee Mode & Stall Parachute $($bar.Substring(0, 42))┐$reset"
Write-Host "$yellow│$reset  ${text}Busy GPU / Swapping$reset   Coding request queued in memory up to 60s"
Write-Host "$yellow│$reset  ${text}Audio / Banners$reset       Instant Mac chime (${lavender}Glass.aiff$reset) & Windows Action Center toast"
Write-Host "$yellow│$reset  ${text}Inactivity Guard$reset      Local-only routing; no automatic cloud fallback"
Write-Host "$yellow└───$bar┘$reset"
Write-Host ""
