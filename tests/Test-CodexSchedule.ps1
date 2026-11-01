$ErrorActionPreference='Stop'
. "$PSScriptRoot/../scripts/codex_scheduler.ps1"
function Assert-Schedule($Value,$Message){if(-not $Value){throw $Message}}
$anchor=[DateTimeOffset]::Parse('2026-10-29T23:20:00Z')
$times=@(Get-CodexScheduleTimes $anchor $anchor)
Assert-Schedule ($times.Count -eq 6 -and $times[0].oslo -eq '2026-10-30T00:20:00+01:00') 'Initial Oslo anchor incorrect'
Assert-Schedule ($times[5].oslo -eq '2026-10-31T01:20:00+01:00') 'Daily reset introduced'
foreach($start in @('2027-03-27T23:20:00Z','2027-10-30T22:20:00Z')){
    $a=[DateTimeOffset]::Parse($start);$v=@(Get-CodexScheduleTimes $a $a)
    for($i=1;$i -lt $v.Count;$i++){
        Assert-Schedule ((([DateTimeOffset]::Parse($v[$i].utc))-([DateTimeOffset]::Parse($v[$i-1].utc))).TotalHours -eq 5) 'DST changed elapsed interval'
    }
    Assert-Schedule ($v[0].oslo.Substring(19) -ne $v[1].oslo.Substring(19)) 'DST offset change not represented'
}
$computed=Get-CodexInitialAnchor ([DateTimeOffset]::Parse('2026-10-29T21:00:00Z'))
Assert-Schedule ($computed -eq $anchor) 'Next local0020 calculation incorrect'
'PASS: initial Oslo0020, six continuous occurrences, both DST transitions and next-anchor selection'
