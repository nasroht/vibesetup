# 1. Set Norwegian (nb) as the ONLY keyboard layout and default override
$list = New-WinUserLanguageList nb
Set-WinUserLanguageList $list -Force
Set-WinDefaultInputMethodOverride -InputTip "0414:00000414"

# 2. Disable Keyboard Layout and Language Toggle shortcuts (Alt+Shift, Ctrl+Shift)
# Value "3" = Disabled
if (-not (Test-Path "HKCU:\Keyboard Layout\Toggle")) {
    New-Item -Path "HKCU:\Keyboard Layout\Toggle" -Force | Out-Null
}
Set-ItemProperty -Path "HKCU:\Keyboard Layout\Toggle" -Name "Hotkey" -Value "3" -Type String
Set-ItemProperty -Path "HKCU:\Keyboard Layout\Toggle" -Name "Language Hotkey" -Value "3" -Type String
Set-ItemProperty -Path "HKCU:\Keyboard Layout\Toggle" -Name "Layout Hotkey" -Value "3" -Type String

# Disable all internal input method hotkey triggers in registry
$hotkeys = @("00000010", "00000011", "00000012", "00000070", "00000071", "00000072")
foreach ($hk in $hotkeys) {
    $path = "HKCU:\Control Panel\Input Method\Hot Keys\$hk"
    if (-not (Test-Path $path)) {
        New-Item -Path $path -Force | Out-Null
    }
    Set-ItemProperty -Path $path -Name "Key Modifiers" -Value ([byte[]](0x00, 0x00, 0x00, 0x00)) -Type Binary
    Set-ItemProperty -Path $path -Name "Virtual Key" -Value ([byte[]](0x00, 0x00, 0x00, 0x00)) -Type Binary
}

# 3. Disable Sticky Keys (5x Shift), Filter Keys (8s Shift), and Toggle Keys (5s NumLock)
# StickyKeys Flags: 506 disables the 5-shift trigger & turns it OFF (default was 510)
Set-ItemProperty -Path "HKCU:\Control Panel\Accessibility\StickyKeys" -Name "Flags" -Value "506" -Type String

# Keyboard Response (FilterKeys) Flags: 122 disables 8s shift trigger & turns it OFF (default was 126)
Set-ItemProperty -Path "HKCU:\Control Panel\Accessibility\Keyboard Response" -Name "Flags" -Value "122" -Type String

# ToggleKeys Flags: 58 disables 5s NumLock trigger & turns it OFF (default was 62)
Set-ItemProperty -Path "HKCU:\Control Panel\Accessibility\ToggleKeys" -Name "Flags" -Value "58" -Type String

Write-Host "Language and accessibility settings applied successfully."
