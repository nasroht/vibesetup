param(
    [switch]$UserOnly,
    [switch]$SystemOnly,
    [switch]$ApplySystem,
    [switch]$RestartLogonUI,
    [switch]$CheckOnly,
    [switch]$Quiet
)

$ErrorActionPreference = "Stop"

$ExpectedLangTag = "nb"
$ExpectedKlid = "00000414"
$ExpectedInputTip = "0414:00000414"
$ExpectedHkl = [int]0x04140414
$ExpectedCtfLangKey = "0x00000414"
$AssemblyGuid = "{34745C63-B2F0-4784-8B67-5E12C8701A31}"
$ZeroGuid = "{00000000-0000-0000-0000-000000000000}"

$Identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$IsSystem = ($null -ne $Identity.User -and $Identity.User.Value -eq "S-1-5-18")
$Principal = New-Object Security.Principal.WindowsPrincipal($Identity)
$IsAdmin = $Principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if ($UserOnly -and $SystemOnly) {
    [Console]::Error.WriteLine("ERROR: -UserOnly and -SystemOnly cannot be combined.")
    exit 2
}

if ($IsSystem -or $SystemOnly) {
    $LogPath = "C:\ProgramData\VibeSetup\keyboard-guard.log"
} else {
    $LogPath = Join-Path $env:USERPROFILE ".config\vibesetup\keyboard-guard.log"
}

function Write-GuardMessage {
    param([string]$Message)
    if (-not $Quiet) {
        Write-Host $Message
    }
}

function Write-GuardLog {
    param([string]$Message)
    try {
        $parent = Split-Path -Path $LogPath -Parent
        if ($parent -and (-not (Test-Path -LiteralPath $parent))) {
            New-Item -Path $parent -ItemType Directory -Force | Out-Null
        }
        $ts = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
        Add-Content -LiteralPath $LogPath -Value "$ts $Message" -Encoding UTF8
    } catch {
        # Never abort keyboard remediation if log write fails
    }
}

function Ensure-RegistryKey {
    param([string]$LiteralPath)
    if (-not (Test-Path -LiteralPath $LiteralPath)) {
        New-Item -Path $LiteralPath -Force | Out-Null
    }
}

function Get-RegistryValueInfo {
    param(
        [string]$LiteralPath,
        [string]$Name
    )
    $result = @{
        Exists = $false
        Value  = $null
        Kind   = $null
    }
    if (-not (Test-Path -LiteralPath $LiteralPath)) {
        return $result
    }
    $key = $null
    try {
        $key = Get-Item -LiteralPath $LiteralPath -ErrorAction Stop
        $names = $key.GetValueNames()
        if ($names -contains $Name) {
            $result.Exists = $true
            $result.Value = $key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            $result.Kind = $key.GetValueKind($Name)
        }
    } finally {
        if ($null -ne $key) {
            $key.Close()
        }
    }
    return $result
}

function Get-RegistryValueNames {
    param([string]$LiteralPath)
    if (-not (Test-Path -LiteralPath $LiteralPath)) {
        return @()
    }
    $key = $null
    try {
        $key = Get-Item -LiteralPath $LiteralPath -ErrorAction Stop
        $names = $key.GetValueNames()
        if ($null -eq $names) {
            return @()
        }
        return @($names)
    } finally {
        if ($null -ne $key) {
            $key.Close()
        }
    }
}

function Get-RegistrySubKeyNames {
    param([string]$LiteralPath)
    if (-not (Test-Path -LiteralPath $LiteralPath)) {
        return @()
    }
    $key = $null
    try {
        $key = Get-Item -LiteralPath $LiteralPath -ErrorAction Stop
        $names = $key.GetSubKeyNames()
        if ($null -eq $names) {
            return @()
        }
        return @($names)
    } finally {
        if ($null -ne $key) {
            $key.Close()
        }
    }
}

function Test-IsZeroFourBytes {
    param($Value)
    if (-not ($Value -is [byte[]])) {
        return $false
    }
    if ($Value.Length -ne 4) {
        return $false
    }
    foreach ($b in $Value) {
        if ($b -ne 0) {
            return $false
        }
    }
    return $true
}

function Test-IsSingleStringArray {
    param(
        $Value,
        [string]$ExpectedItem
    )
    if (-not ($Value -is [string[]])) {
        return $false
    }
    if ($Value.Length -ne 1) {
        return $false
    }
    return ($Value[0] -ceq $ExpectedItem)
}

function Invoke-KeyboardHiveAuditOrRepair {
    param(
        [string]$HiveRoot,
        [string]$HiveLabel,
        [bool]$IsCheckOnly
    )

    $drift = New-Object System.Collections.Generic.List[string]

    # 1. Keyboard Layout\Preload
    $preloadPath = "$HiveRoot\Keyboard Layout\Preload"
    if (-not (Test-Path -LiteralPath $preloadPath)) {
        $drift.Add("${HiveLabel}: missing Keyboard Layout\Preload")
        if (-not $IsCheckOnly) {
            Ensure-RegistryKey -LiteralPath $preloadPath
        }
    }
    $preloadOne = Get-RegistryValueInfo -LiteralPath $preloadPath -Name "1"
    if ((-not $preloadOne.Exists) -or ("$($preloadOne.Value)" -ne $ExpectedKlid)) {
        $actual = if ($preloadOne.Exists) { "$($preloadOne.Value)" } else { "<missing>" }
        $drift.Add("${HiveLabel}: Preload\1 is '$actual' (expected '$ExpectedKlid')")
        if (-not $IsCheckOnly) {
            Ensure-RegistryKey -LiteralPath $preloadPath
            Set-ItemProperty -LiteralPath $preloadPath -Name "1" -Value $ExpectedKlid -Type String
        }
    }
    foreach ($valName in (Get-RegistryValueNames -LiteralPath $preloadPath)) {
        if ($valName -eq "" -or $valName -eq "1") { continue }
        $info = Get-RegistryValueInfo -LiteralPath $preloadPath -Name $valName
        $drift.Add("${HiveLabel}: unexpected Preload entry '$valName'='$($info.Value)'")
        if (-not $IsCheckOnly) {
            Remove-ItemProperty -LiteralPath $preloadPath -Name $valName -Force
        }
    }

    # 2. Keyboard Layout\Substitutes (purge layout overrides such as 00000414 -> 00000480 Uyghur)
    $substPath = "$HiveRoot\Keyboard Layout\Substitutes"
    foreach ($valName in (Get-RegistryValueNames -LiteralPath $substPath)) {
        if ($valName -eq "") { continue }
        $info = Get-RegistryValueInfo -LiteralPath $substPath -Name $valName
        $drift.Add("${HiveLabel}: unexpected Substitutes override '$valName'='$($info.Value)'")
        if (-not $IsCheckOnly) {
            Remove-ItemProperty -LiteralPath $substPath -Name $valName -Force
        }
    }

    # 3. Keyboard Layout\Toggle (accept either string "3" or dword 3 so Windows 11 native type does not thrash)
    $togglePath = "$HiveRoot\Keyboard Layout\Toggle"
    if (-not (Test-Path -LiteralPath $togglePath)) {
        $drift.Add("${HiveLabel}: missing Keyboard Layout\Toggle")
        if (-not $IsCheckOnly) {
            Ensure-RegistryKey -LiteralPath $togglePath
        }
    }
    foreach ($toggleName in @("Hotkey", "Language Hotkey", "Layout Hotkey")) {
        $info = Get-RegistryValueInfo -LiteralPath $togglePath -Name $toggleName
        if ((-not $info.Exists) -or ("$($info.Value)" -ne "3")) {
            $actual = if ($info.Exists) { "$($info.Value)" } else { "<missing>" }
            $drift.Add("${HiveLabel}: Toggle\$toggleName is '$actual' (expected '3')")
            if (-not $IsCheckOnly) {
                Ensure-RegistryKey -LiteralPath $togglePath
                Set-ItemProperty -LiteralPath $togglePath -Name $toggleName -Value "3" -Type String
            }
        }
    }

    # 4. Control Panel\International\User Profile (preserve WindowsOverride, e.g., en-GB)
    $userProfilePath = "$HiveRoot\Control Panel\International\User Profile"
    if (-not (Test-Path -LiteralPath $userProfilePath)) {
        $drift.Add("${HiveLabel}: missing Control Panel\International\User Profile")
        if (-not $IsCheckOnly) {
            Ensure-RegistryKey -LiteralPath $userProfilePath
        }
    }
    $langsInfo = Get-RegistryValueInfo -LiteralPath $userProfilePath -Name "Languages"
    if ((-not $langsInfo.Exists) -or (-not (Test-IsSingleStringArray -Value $langsInfo.Value -ExpectedItem $ExpectedLangTag))) {
        $actual = if ($langsInfo.Exists) { ($langsInfo.Value -join ",") } else { "<missing>" }
        $drift.Add("${HiveLabel}: User Profile\Languages is '$actual' (expected '$ExpectedLangTag')")
        if (-not $IsCheckOnly) {
            Ensure-RegistryKey -LiteralPath $userProfilePath
            Set-ItemProperty -LiteralPath $userProfilePath -Name "Languages" -Value ([string[]]@($ExpectedLangTag)) -Type MultiString
        }
    }
    $imoInfo = Get-RegistryValueInfo -LiteralPath $userProfilePath -Name "InputMethodOverride"
    if ((-not $imoInfo.Exists) -or ("$($imoInfo.Value)" -ne $ExpectedInputTip)) {
        $actual = if ($imoInfo.Exists) { "$($imoInfo.Value)" } else { "<missing>" }
        $drift.Add("${HiveLabel}: User Profile\InputMethodOverride is '$actual' (expected '$ExpectedInputTip')")
        if (-not $IsCheckOnly) {
            Ensure-RegistryKey -LiteralPath $userProfilePath
            Set-ItemProperty -LiteralPath $userProfilePath -Name "InputMethodOverride" -Value $ExpectedInputTip -Type String
        }
    }
    foreach ($subName in (Get-RegistrySubKeyNames -LiteralPath $userProfilePath)) {
        if ($subName -eq $ExpectedLangTag) { continue }
        $drift.Add("${HiveLabel}: unexpected User Profile language subkey '$subName'")
        if (-not $IsCheckOnly) {
            Remove-Item -LiteralPath "$userProfilePath\$subName" -Recurse -Force
        }
    }
    $upLangPath = "$userProfilePath\$ExpectedLangTag"
    if (-not (Test-Path -LiteralPath $upLangPath)) {
        $drift.Add("${HiveLabel}: missing User Profile\$ExpectedLangTag")
        if (-not $IsCheckOnly) {
            Ensure-RegistryKey -LiteralPath $upLangPath
        }
    }
    $upTipInfo = Get-RegistryValueInfo -LiteralPath $upLangPath -Name $ExpectedInputTip
    if ((-not $upTipInfo.Exists) -or ("$($upTipInfo.Value)" -ne "1")) {
        $actual = if ($upTipInfo.Exists) { "$($upTipInfo.Value)" } else { "<missing>" }
        $drift.Add("${HiveLabel}: User Profile\$ExpectedLangTag\$ExpectedInputTip is '$actual' (expected '1')")
        if (-not $IsCheckOnly) {
            Ensure-RegistryKey -LiteralPath $upLangPath
            Set-ItemProperty -LiteralPath $upLangPath -Name $ExpectedInputTip -Value 1 -Type DWord
        }
    }
    foreach ($valName in (Get-RegistryValueNames -LiteralPath $upLangPath)) {
        if ($valName -match '^[0-9a-fA-F]{4}:[0-9a-fA-F]{8}$' -and $valName -ne $ExpectedInputTip) {
            $drift.Add("${HiveLabel}: unexpected User Profile\$ExpectedLangTag tip '$valName'")
            if (-not $IsCheckOnly) {
                Remove-ItemProperty -LiteralPath $upLangPath -Name $valName -Force
            }
        }
    }

    # 5. Control Panel\International\User Profile System Backup (preserve WindowsOverride)
    $backupPath = "$HiveRoot\Control Panel\International\User Profile System Backup"
    if (-not (Test-Path -LiteralPath $backupPath)) {
        $drift.Add("${HiveLabel}: missing User Profile System Backup")
        if (-not $IsCheckOnly) {
            Ensure-RegistryKey -LiteralPath $backupPath
        }
    }
    $backupLangsInfo = Get-RegistryValueInfo -LiteralPath $backupPath -Name "Languages"
    if ((-not $backupLangsInfo.Exists) -or (-not (Test-IsSingleStringArray -Value $backupLangsInfo.Value -ExpectedItem $ExpectedLangTag))) {
        $actual = if ($backupLangsInfo.Exists) { ($backupLangsInfo.Value -join ",") } else { "<missing>" }
        $drift.Add("${HiveLabel}: User Profile System Backup\Languages is '$actual' (expected '$ExpectedLangTag')")
        if (-not $IsCheckOnly) {
            Ensure-RegistryKey -LiteralPath $backupPath
            Set-ItemProperty -LiteralPath $backupPath -Name "Languages" -Value ([string[]]@($ExpectedLangTag)) -Type MultiString
        }
    }
    foreach ($subName in (Get-RegistrySubKeyNames -LiteralPath $backupPath)) {
        if ($subName -eq $ExpectedLangTag) { continue }
        $drift.Add("${HiveLabel}: unexpected User Profile System Backup subkey '$subName'")
        if (-not $IsCheckOnly) {
            Remove-Item -LiteralPath "$backupPath\$subName" -Recurse -Force
        }
    }
    $backupLangPath = "$backupPath\$ExpectedLangTag"
    if (-not (Test-Path -LiteralPath $backupLangPath)) {
        $drift.Add("${HiveLabel}: missing User Profile System Backup\$ExpectedLangTag")
        if (-not $IsCheckOnly) {
            Ensure-RegistryKey -LiteralPath $backupLangPath
        }
    }
    $backupTipInfo = Get-RegistryValueInfo -LiteralPath $backupLangPath -Name $ExpectedInputTip
    if ((-not $backupTipInfo.Exists) -or ("$($backupTipInfo.Value)" -ne "1")) {
        $actual = if ($backupTipInfo.Exists) { "$($backupTipInfo.Value)" } else { "<missing>" }
        $drift.Add("${HiveLabel}: User Profile System Backup\$ExpectedLangTag\$ExpectedInputTip is '$actual' (expected '1')")
        if (-not $IsCheckOnly) {
            Ensure-RegistryKey -LiteralPath $backupLangPath
            Set-ItemProperty -LiteralPath $backupLangPath -Name $ExpectedInputTip -Value 1 -Type DWord
        }
    }
    foreach ($valName in (Get-RegistryValueNames -LiteralPath $backupLangPath)) {
        if ($valName -match '^[0-9a-fA-F]{4}:[0-9a-fA-F]{8}$' -and $valName -ne $ExpectedInputTip) {
            $drift.Add("${HiveLabel}: unexpected User Profile System Backup\$ExpectedLangTag tip '$valName'")
            if (-not $IsCheckOnly) {
                Remove-ItemProperty -LiteralPath $backupLangPath -Name $valName -Force
            }
        }
    }

    # 6. Software\Microsoft\CTF\Assemblies
    $assembliesRoot = "$HiveRoot\Software\Microsoft\CTF\Assemblies"
    foreach ($langSub in (Get-RegistrySubKeyNames -LiteralPath $assembliesRoot)) {
        if ($langSub -ieq $ExpectedCtfLangKey) { continue }
        $drift.Add("${HiveLabel}: unexpected CTF\Assemblies language subkey '$langSub'")
        if (-not $IsCheckOnly) {
            Remove-Item -LiteralPath "$assembliesRoot\$langSub" -Recurse -Force
        }
    }
    $assemblyItemPath = "$assembliesRoot\$ExpectedCtfLangKey\$AssemblyGuid"
    if (-not (Test-Path -LiteralPath $assemblyItemPath)) {
        $drift.Add("${HiveLabel}: missing CTF\Assemblies\$ExpectedCtfLangKey\$AssemblyGuid")
        if (-not $IsCheckOnly) {
            Ensure-RegistryKey -LiteralPath $assemblyItemPath
        }
    }
    $asmHklInfo = Get-RegistryValueInfo -LiteralPath $assemblyItemPath -Name "KeyboardLayout"
    if ((-not $asmHklInfo.Exists) -or ([int]$asmHklInfo.Value -ne $ExpectedHkl)) {
        $actual = if ($asmHklInfo.Exists) { ("0x{0:X8}" -f ([int]$asmHklInfo.Value)) } else { "<missing>" }
        $drift.Add("${HiveLabel}: CTF\Assemblies KeyboardLayout is $actual (expected 0x04140414)")
        if (-not $IsCheckOnly) {
            Ensure-RegistryKey -LiteralPath $assemblyItemPath
            Set-ItemProperty -LiteralPath $assemblyItemPath -Name "KeyboardLayout" -Value $ExpectedHkl -Type DWord
        }
    }
    foreach ($guidVal in @("Default", "Profile")) {
        $gInfo = Get-RegistryValueInfo -LiteralPath $assemblyItemPath -Name $guidVal
        if ((-not $gInfo.Exists) -or ("$($gInfo.Value)" -ne $ZeroGuid)) {
            $actual = if ($gInfo.Exists) { "$($gInfo.Value)" } else { "<missing>" }
            $drift.Add("${HiveLabel}: CTF\Assemblies\$guidVal is '$actual' (expected '$ZeroGuid')")
            if (-not $IsCheckOnly) {
                Ensure-RegistryKey -LiteralPath $assemblyItemPath
                Set-ItemProperty -LiteralPath $assemblyItemPath -Name $guidVal -Value $ZeroGuid -Type String
            }
        }
    }

    # 7. Software\Microsoft\CTF\SortOrder\Language
    $sortLangPath = "$HiveRoot\Software\Microsoft\CTF\SortOrder\Language"
    if (-not (Test-Path -LiteralPath $sortLangPath)) {
        $drift.Add("${HiveLabel}: missing CTF\SortOrder\Language")
        if (-not $IsCheckOnly) {
            Ensure-RegistryKey -LiteralPath $sortLangPath
        }
    }
    $sortZeroInfo = Get-RegistryValueInfo -LiteralPath $sortLangPath -Name "00000000"
    if ((-not $sortZeroInfo.Exists) -or ("$($sortZeroInfo.Value)" -ne $ExpectedKlid)) {
        $actual = if ($sortZeroInfo.Exists) { "$($sortZeroInfo.Value)" } else { "<missing>" }
        $drift.Add("${HiveLabel}: CTF\SortOrder\Language\00000000 is '$actual' (expected '$ExpectedKlid')")
        if (-not $IsCheckOnly) {
            Ensure-RegistryKey -LiteralPath $sortLangPath
            Set-ItemProperty -LiteralPath $sortLangPath -Name "00000000" -Value $ExpectedKlid -Type String
        }
    }
    foreach ($valName in (Get-RegistryValueNames -LiteralPath $sortLangPath)) {
        if ($valName -eq "" -or $valName -eq "00000000") { continue }
        $drift.Add("${HiveLabel}: unexpected CTF\SortOrder\Language entry '$valName'")
        if (-not $IsCheckOnly) {
            Remove-ItemProperty -LiteralPath $sortLangPath -Name $valName -Force
        }
    }

    # 8. Software\Microsoft\CTF\SortOrder\AssemblyItem (purge 0x00000444 Tatar Cyrillic, 0x00000409, 0x00000809, etc.)
    $sortAsmRoot = "$HiveRoot\Software\Microsoft\CTF\SortOrder\AssemblyItem"
    foreach ($langSub in (Get-RegistrySubKeyNames -LiteralPath $sortAsmRoot)) {
        if ($langSub -ieq $ExpectedCtfLangKey) { continue }
        $drift.Add("${HiveLabel}: unexpected CTF\SortOrder\AssemblyItem subkey '$langSub'")
        if (-not $IsCheckOnly) {
            Remove-Item -LiteralPath "$sortAsmRoot\$langSub" -Recurse -Force
        }
    }
    $sortAsmLeaf = "$sortAsmRoot\$ExpectedCtfLangKey\$AssemblyGuid\00000000"
    if (-not (Test-Path -LiteralPath $sortAsmLeaf)) {
        $drift.Add("${HiveLabel}: missing CTF\SortOrder\AssemblyItem\$ExpectedCtfLangKey\$AssemblyGuid\00000000")
        if (-not $IsCheckOnly) {
            Ensure-RegistryKey -LiteralPath $sortAsmLeaf
        }
    }
    $sortAsmHkl = Get-RegistryValueInfo -LiteralPath $sortAsmLeaf -Name "KeyboardLayout"
    if ((-not $sortAsmHkl.Exists) -or ([int]$sortAsmHkl.Value -ne $ExpectedHkl)) {
        $actual = if ($sortAsmHkl.Exists) { ("0x{0:X8}" -f ([int]$sortAsmHkl.Value)) } else { "<missing>" }
        $drift.Add("${HiveLabel}: CTF\SortOrder\AssemblyItem KeyboardLayout is $actual (expected 0x04140414)")
        if (-not $IsCheckOnly) {
            Ensure-RegistryKey -LiteralPath $sortAsmLeaf
            Set-ItemProperty -LiteralPath $sortAsmLeaf -Name "KeyboardLayout" -Value $ExpectedHkl -Type DWord
        }
    }
    foreach ($guidVal in @("CLSID", "Profile")) {
        $gInfo = Get-RegistryValueInfo -LiteralPath $sortAsmLeaf -Name $guidVal
        if ((-not $gInfo.Exists) -or ("$($gInfo.Value)" -ne $ZeroGuid)) {
            $actual = if ($gInfo.Exists) { "$($gInfo.Value)" } else { "<missing>" }
            $drift.Add("${HiveLabel}: CTF\SortOrder\AssemblyItem\$guidVal is '$actual' (expected '$ZeroGuid')")
            if (-not $IsCheckOnly) {
                Ensure-RegistryKey -LiteralPath $sortAsmLeaf
                Set-ItemProperty -LiteralPath $sortAsmLeaf -Name $guidVal -Value $ZeroGuid -Type String
            }
        }
    }

    return $drift.ToArray()
}

function Invoke-UserKeyboardAuditOrRepair {
    param([bool]$IsCheckOnly)

    $drift = New-Object System.Collections.Generic.List[string]

    # Language list & DefaultInputMethodOverride (only rewrite when drifted)
    $langList = @(Get-WinUserLanguageList)
    $firstTips = @()
    if ($langList.Count -eq 1 -and $null -ne $langList[0].InputMethodTips) {
        $firstTips = @($langList[0].InputMethodTips)
    }
    $langListOk = (
        $langList.Count -eq 1 -and
        $langList[0].LanguageTag -eq $ExpectedLangTag -and
        $firstTips.Count -eq 1 -and
        $firstTips[0] -eq $ExpectedInputTip
    )
    if (-not $langListOk) {
        $actualTags = ($langList | ForEach-Object { "$($_.LanguageTag)[$((@($_.InputMethodTips)) -join ',')]" }) -join "; "
        $drift.Add("HKCU: WinUserLanguageList is '$actualTags' (expected '$ExpectedLangTag[$ExpectedInputTip]')")
        if (-not $IsCheckOnly) {
            $newList = New-WinUserLanguageList $ExpectedLangTag
            if ($Quiet) {
                Set-WinUserLanguageList $newList -Force -WarningAction SilentlyContinue
            } else {
                Set-WinUserLanguageList $newList -Force
            }
        }
    }

    $defOverride = Get-WinDefaultInputMethodOverride
    $defOverrideOk = ($null -ne $defOverride -and $defOverride.InputMethodTip -eq $ExpectedInputTip)
    if (-not $defOverrideOk) {
        $actualTip = if ($null -ne $defOverride) { "$($defOverride.InputMethodTip)" } else { "<none>" }
        $drift.Add("HKCU: DefaultInputMethodOverride is '$actualTip' (expected '$ExpectedInputTip')")
        if (-not $IsCheckOnly) {
            Set-WinDefaultInputMethodOverride -InputTip $ExpectedInputTip
        }
    }

    # Core HKCU registry hive checks & scrub
    $hiveDrift = @(Invoke-KeyboardHiveAuditOrRepair -HiveRoot "Registry::HKEY_CURRENT_USER" -HiveLabel "HKCU" -IsCheckOnly $IsCheckOnly)
    foreach ($item in $hiveDrift) {
        $drift.Add($item)
    }

    # Internal input method hotkey triggers (disabled = 4 zero bytes)
    $hotkeys = @("00000010", "00000011", "00000012", "00000070", "00000071", "00000072")
    $zeroBytes = [byte[]](0x00, 0x00, 0x00, 0x00)
    foreach ($hk in $hotkeys) {
        $hkPath = "Registry::HKEY_CURRENT_USER\Control Panel\Input Method\Hot Keys\$hk"
        $km = Get-RegistryValueInfo -LiteralPath $hkPath -Name "Key Modifiers"
        $vk = Get-RegistryValueInfo -LiteralPath $hkPath -Name "Virtual Key"
        $kmOk = ($km.Exists -and (Test-IsZeroFourBytes -Value $km.Value))
        $vkOk = ($vk.Exists -and (Test-IsZeroFourBytes -Value $vk.Value))
        if ((-not $kmOk) -or (-not $vkOk)) {
            $drift.Add("HKCU: Input Method\Hot Keys\$hk is non-zero or missing")
            if (-not $IsCheckOnly) {
                Ensure-RegistryKey -LiteralPath $hkPath
                Set-ItemProperty -LiteralPath $hkPath -Name "Key Modifiers" -Value $zeroBytes -Type Binary
                Set-ItemProperty -LiteralPath $hkPath -Name "Virtual Key" -Value $zeroBytes -Type Binary
            }
        }
    }

    # Accessibility flags (StickyKeys 506, FilterKeys 122, ToggleKeys 58)
    $accTargets = @(
        @{ SubKey = "StickyKeys"; Expected = "506" },
        @{ SubKey = "Keyboard Response"; Expected = "122" },
        @{ SubKey = "ToggleKeys"; Expected = "58" }
    )
    foreach ($acc in $accTargets) {
        $accPath = "Registry::HKEY_CURRENT_USER\Control Panel\Accessibility\$($acc.SubKey)"
        $flagInfo = Get-RegistryValueInfo -LiteralPath $accPath -Name "Flags"
        if ((-not $flagInfo.Exists) -or ("$($flagInfo.Value)" -ne $acc.Expected)) {
            $actual = if ($flagInfo.Exists) { "$($flagInfo.Value)" } else { "<missing>" }
            $drift.Add("HKCU: Accessibility\$($acc.SubKey)\Flags is '$actual' (expected '$($acc.Expected)')")
            if (-not $IsCheckOnly) {
                Ensure-RegistryKey -LiteralPath $accPath
                Set-ItemProperty -LiteralPath $accPath -Name "Flags" -Value $acc.Expected -Type String
            }
        }
    }

    # Live Win32 HKL allowlist guard (only 0x04140414 allowed)
    if (-not ("VibeKeyboardNative" -as [type])) {
        Add-Type @"
using System;
using System.Runtime.InteropServices;

public class VibeKeyboardNative {
    [DllImport("user32.dll")]
    public static extern int GetKeyboardLayoutList(int nBuff, [Out] IntPtr[] lpList);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern IntPtr LoadKeyboardLayout(string pwszKLID, uint Flags);

    [DllImport("user32.dll")]
    public static extern bool UnloadKeyboardLayout(IntPtr hkl);
}
"@
    }

    $hklCount = [VibeKeyboardNative]::GetKeyboardLayoutList(0, $null)
    $hkls = @()
    if ($hklCount -gt 0) {
        $arr = New-Object IntPtr[] $hklCount
        [void][VibeKeyboardNative]::GetKeyboardLayoutList($hklCount, $arr)
        $hkls = @($arr)
    }

    $hasExpectedHkl = $false
    $unwantedHkls = New-Object System.Collections.Generic.List[IntPtr]
    foreach ($h in $hkls) {
        $raw = $h.ToInt64() -band 0xFFFFFFFF
        if ($raw -eq ($ExpectedHkl -band 0xFFFFFFFF)) {
            $hasExpectedHkl = $true
        } else {
            $drift.Add(("Session: unexpected loaded HKL 0x{0:X8}" -f $raw))
            $unwantedHkls.Add($h)
        }
    }
    if (-not $hasExpectedHkl) {
        $drift.Add("Session: expected HKL 0x04140414 is not loaded")
    }
    if ((-not $IsCheckOnly) -and ((-not $hasExpectedHkl) -or $unwantedHkls.Count -gt 0)) {
        [void][VibeKeyboardNative]::LoadKeyboardLayout($ExpectedKlid, 1)
        foreach ($badHkl in $unwantedHkls) {
            [void][VibeKeyboardNative]::UnloadKeyboardLayout($badHkl)
        }
    }

    return $drift.ToArray()
}

function Invoke-SystemKeyboardAuditOrRepair {
    param(
        [bool]$IsCheckOnly,
        [bool]$ShouldRestartLogonUI
    )

    if ($IsCheckOnly) {
        return @(Invoke-KeyboardHiveAuditOrRepair -HiveRoot "Registry::HKEY_USERS\.DEFAULT" -HiveLabel "HKU\.DEFAULT" -IsCheckOnly $true)
    }

    if (-not ($IsAdmin -or $IsSystem)) {
        [Console]::Error.WriteLine("ERROR: Modifying HKEY_USERS\.DEFAULT (Welcome Screen) requires Administrator or NT AUTHORITY\SYSTEM privileges.")
        exit 2
    }

    $preDrift = @(Invoke-KeyboardHiveAuditOrRepair -HiveRoot "Registry::HKEY_USERS\.DEFAULT" -HiveLabel "HKU\.DEFAULT" -IsCheckOnly $true)

    if ($IsAdmin -and (-not $IsSystem)) {
        Copy-UserInternationalSettingsToSystem -WelcomeScreen $true -NewUser $true
    }

    $postCopyDrift = @(Invoke-KeyboardHiveAuditOrRepair -HiveRoot "Registry::HKEY_USERS\.DEFAULT" -HiveLabel "HKU\.DEFAULT" -IsCheckOnly $false)

    $combined = New-Object System.Collections.Generic.List[string]
    foreach ($item in $preDrift) {
        $combined.Add($item)
    }
    foreach ($item in $postCopyDrift) {
        if (-not $combined.Contains($item)) {
            $combined.Add($item)
        }
    }

    if ($combined.Count -gt 0 -and $ShouldRestartLogonUI) {
        $logonProcs = Get-Process -Name "LogonUI" -ErrorAction SilentlyContinue
        if ($logonProcs) {
            Stop-Process -Name "LogonUI" -Force -ErrorAction SilentlyContinue
            Write-GuardLog "Restarted LogonUI.exe after repairing HKU\.DEFAULT drift ($($combined.Count) item(s))."
            Write-GuardMessage "Restarted LogonUI.exe so Lock Screen reloads Norwegian (00000414)."
        }
    }

    return $combined.ToArray()
}

# --- Entrypoint dispatch ---

if ($CheckOnly) {
    $allDrift = New-Object System.Collections.Generic.List[string]
    if (-not $SystemOnly -and (-not $IsSystem)) {
        foreach ($d in @(Invoke-UserKeyboardAuditOrRepair -IsCheckOnly $true)) {
            $allDrift.Add($d)
        }
    }
    if (-not $UserOnly) {
        foreach ($d in @(Invoke-SystemKeyboardAuditOrRepair -IsCheckOnly $true -ShouldRestartLogonUI $false)) {
            $allDrift.Add($d)
        }
    }

    if ($allDrift.Count -eq 0) {
        Write-GuardMessage "OK: 0 keyboard/input drift items detected."
        exit 0
    } else {
        Write-GuardMessage "DRIFT DETECTED ($($allDrift.Count) item(s)):"
        foreach ($d in $allDrift) {
            Write-GuardMessage "  - $d"
        }
        exit 1
    }
}

if ($SystemOnly) {
    $sysDrift = @(Invoke-SystemKeyboardAuditOrRepair -IsCheckOnly $false -ShouldRestartLogonUI $RestartLogonUI.IsPresent)
    if ($sysDrift.Count -gt 0) {
        Write-GuardLog "Repaired HKU\.DEFAULT drift ($($sysDrift.Count)): $($sysDrift -join ' | ')"
        Write-GuardMessage "Repaired $($sysDrift.Count) HKU\.DEFAULT keyboard drift item(s)."
    } else {
        Write-GuardMessage "HKU\.DEFAULT keyboard configuration already clean."
    }
    exit 0
}

if ($UserOnly) {
    $userDrift = @(Invoke-UserKeyboardAuditOrRepair -IsCheckOnly $false)
    if ($userDrift.Count -gt 0) {
        Write-GuardLog "Repaired HKCU/session drift ($($userDrift.Count)): $($userDrift -join ' | ')"
        Write-GuardMessage "Repaired $($userDrift.Count) HKCU/session keyboard drift item(s)."
    } else {
        Write-GuardMessage "HKCU/session keyboard configuration already clean."
    }
    exit 0
}

# Default mode: if running as SYSTEM, act as -SystemOnly; otherwise repair HKCU and handle system scope by privilege.
if ($IsSystem) {
    $sysDrift = @(Invoke-SystemKeyboardAuditOrRepair -IsCheckOnly $false -ShouldRestartLogonUI $RestartLogonUI.IsPresent)
    if ($sysDrift.Count -gt 0) {
        Write-GuardLog "Repaired HKU\.DEFAULT drift as SYSTEM ($($sysDrift.Count)): $($sysDrift -join ' | ')"
        Write-GuardMessage "Repaired $($sysDrift.Count) HKU\.DEFAULT keyboard drift item(s)."
    } else {
        Write-GuardMessage "HKU\.DEFAULT keyboard configuration already clean."
    }
    exit 0
}

if ($ApplySystem -and (-not $IsAdmin)) {
    [Console]::Error.WriteLine("ERROR: -ApplySystem requires Administrator privileges.")
    exit 2
}

$userRepaired = @(Invoke-UserKeyboardAuditOrRepair -IsCheckOnly $false)
if ($userRepaired.Count -gt 0) {
    Write-GuardLog "Repaired HKCU/session drift ($($userRepaired.Count)): $($userRepaired -join ' | ')"
    Write-GuardMessage "Repaired $($userRepaired.Count) HKCU/session keyboard drift item(s)."
} else {
    Write-GuardMessage "HKCU/session keyboard configuration already clean."
}

if ($ApplySystem -or $IsAdmin) {
    $sysRepaired = @(Invoke-SystemKeyboardAuditOrRepair -IsCheckOnly $false -ShouldRestartLogonUI $RestartLogonUI.IsPresent)
    if ($sysRepaired.Count -gt 0) {
        Write-GuardLog "Repaired HKU\.DEFAULT drift ($($sysRepaired.Count)): $($sysRepaired -join ' | ')"
        Write-GuardMessage "Repaired $($sysRepaired.Count) HKU\.DEFAULT keyboard drift item(s)."
    } else {
        Write-GuardMessage "HKU\.DEFAULT keyboard configuration already clean."
    }
} else {
    $remainingSys = @(Invoke-SystemKeyboardAuditOrRepair -IsCheckOnly $true -ShouldRestartLogonUI $false)
    if ($remainingSys.Count -gt 0) {
        Write-GuardMessage "WARNING: $($remainingSys.Count) Welcome Screen (HKU\.DEFAULT) drift item(s) remain and require elevation."
        Write-GuardMessage "Run in an elevated Administrator PowerShell: powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\Scripts\register-keyboard-guard-task.ps1"
    }
}

exit 0
