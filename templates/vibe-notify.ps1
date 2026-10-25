[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Title = "Sovereign AI Mesh",

    [Parameter(Position = 1)]
    [string]$Message = "Notification",

    [Parameter(Position = 2)]
    [int]$Sync = 1
)

# 1. Local Windows Toast Notification (WinRT Native)
try {
    [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
    $template = [Windows.UI.Notifications.ToastTemplateType]::ToastText02
    $xml = [Windows.UI.Notifications.ToastNotificationManager]::GetTemplateContent($template)
    $textNodes = $xml.GetElementsByTagName("text")
    $textNodes[0].AppendChild($xml.CreateTextNode($Title)) | Out-Null
    $textNodes[1].AppendChild($xml.CreateTextNode($Message)) | Out-Null
    $toast = [Windows.UI.Notifications.ToastNotification]::new($xml)
    $notifier = [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier("Sovereign.AI.Mesh")
    $notifier.Show($toast)
} catch {
    [System.Media.SystemSounds]::Asterisk.Play()
}

# 2. Forward to Mac Gateway if requested
if ($Sync -eq 1) {
    Start-Job -ScriptBlock {
        param($t, $m)
        ssh -o ConnectTimeout=2 -o BatchMode=yes mac "~/.local/bin/vibe-notify.sh '$t' '$m' 'Glass' 0" 2>$null
    } -ArgumentList $Title, $Message | Out-Null
}
