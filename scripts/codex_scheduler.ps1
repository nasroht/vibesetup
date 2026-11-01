# Dot-source these schedule helpers; registration is deliberately separate.
function Get-CodexScheduleTimes {
    param([DateTimeOffset]$Anchor, [DateTimeOffset]$Now, [int]$Count = 6)
    $zone=[TimeZoneInfo]::FindSystemTimeZoneById('Europe/Oslo')
    $steps=[math]::Max(0,[math]::Ceiling(($Now-$Anchor).TotalHours/5))
    for($i=0;$i -lt $Count;$i++) {
        $utc=$Anchor.AddHours(5*($steps+$i)).ToUniversalTime()
        [pscustomobject]@{utc=$utc.ToString('yyyy-MM-ddTHH:mm:ssZ');oslo=[TimeZoneInfo]::ConvertTime($utc,$zone).ToString('yyyy-MM-ddTHH:mm:sszzz')}
    }
}

function Get-CodexInitialAnchor {
    param([DateTimeOffset]$Now = [DateTimeOffset]::UtcNow)
    $zone=[TimeZoneInfo]::FindSystemTimeZoneById('Europe/Oslo')
    $local=[TimeZoneInfo]::ConvertTime($Now,$zone)
    $date=[DateTime]::SpecifyKind($local.Date.AddMinutes(20),[DateTimeKind]::Unspecified)
    $utc=[TimeZoneInfo]::ConvertTimeToUtc($date,$zone)
    if($utc -le $Now.UtcDateTime) { $utc=[TimeZoneInfo]::ConvertTimeToUtc($date.AddDays(1),$zone) }
    return ([DateTimeOffset]$utc)
}
