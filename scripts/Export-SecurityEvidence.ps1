#Requires -Version 7.0
<#
One-time, operator-run collection. Reads security configuration; writes only a
new evidence directory. Never elevates itself or changes tasks/firewall policy.
Output is data-minimized PRIVATE staging, requiring human review before sharing.
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$OutputDirectory)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = [Security.Principal.WindowsPrincipal]::new($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Run manually in an administrator-owned PowerShell 7 session. No self-elevation is provided.'
}
$destination = [IO.Path]::GetFullPath($OutputDirectory)
if (Test-Path -LiteralPath $destination) { throw 'Output directory must not exist.' }
$null = New-Item -ItemType Directory -Path $destination
# Restrict the newly created output, not any existing host configuration.
$directoryAcl = [Security.AccessControl.DirectorySecurity]::new()
$directoryAcl.SetOwner($identity.User)
$directoryAcl.SetAccessRuleProtection($true, $false)
foreach ($sid in @($identity.User, [Security.Principal.SecurityIdentifier]::new('S-1-5-18'))) {
    $directoryAcl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new(
        $sid, 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow'))
}
Set-Acl -LiteralPath $destination -AclObject $directoryAcl
$started = [DateTime]::UtcNow.ToString('o')
$receipts = [Collections.Generic.List[object]]::new()

function Save-Section([string]$Name, [scriptblock]$Read) {
    try {
        $data = @(& $Read)
        $record = [ordered]@{ status='collected'; observed_at=[DateTime]::UtcNow.ToString('o'); data=$data }
        $receipts.Add([ordered]@{ section=$Name; status='collected'; count=$data.Count })
    } catch {
        # Exception messages may echo sensitive input. Keep type, ID and HRESULT only.
        $record = [ordered]@{ status='failed'; observed_at=[DateTime]::UtcNow.ToString('o')
            error_type=$_.Exception.GetType().FullName; error_id='SECTION_READ_FAILED'
            hresult=$_.Exception.HResult }
        $receipts.Add([ordered]@{ section=$Name; status='failed' })
    }
    $record | ConvertTo-Json -Depth 16 | Set-Content -LiteralPath (Join-Path $destination "$Name.json") -Encoding utf8
}

Save-Section 'profiles' {
    Get-NetFirewallProfile -PolicyStore ActiveStore | Select-Object Name,Enabled,
        DefaultInboundAction,DefaultOutboundAction,AllowInboundRules,AllowLocalFirewallRules,
        AllowLocalIPsecRules,AllowUnicastResponseToMulticast,DisabledInterfaceAliases
}
Save-Section 'interfaces' {
    Get-NetConnectionProfile | Select-Object InterfaceAlias,InterfaceIndex,NetworkCategory,IPv4Connectivity,IPv6Connectivity
}
Save-Section 'addresses' {
    Get-NetIPAddress | Select-Object InterfaceAlias,InterfaceIndex,AddressFamily,IPAddress,PrefixLength,AddressState
}
Save-Section 'listeners' {
    Get-NetTCPConnection -State Listen | Select-Object LocalAddress,LocalPort,OwningProcess
}
Save-Section 'udp' {
    Get-NetUDPEndpoint | Select-Object LocalAddress,LocalPort,OwningProcess
}
Save-Section 'rules' {
    # Include broad Any/protocol/application rules and blocks. Port-name filtering
    # would omit rules that can override an apparently narrow allow rule.
    foreach ($rule in @(Get-NetFirewallRule -PolicyStore ActiveStore -TracePolicyStore -Enabled True)) {
        [ordered]@{
            rule=($rule | Select-Object Name,DisplayName,Enabled,Direction,Action,Profile,
                EdgeTraversalPolicy,PolicyStoreSource,PolicyStoreSourceType,PrimaryStatus,EnforcementStatus,Owner)
            port=@($rule | Get-NetFirewallPortFilter | Select-Object Protocol,LocalPort,RemotePort,IcmpType,DynamicTarget)
            address=@($rule | Get-NetFirewallAddressFilter | Select-Object LocalAddress,RemoteAddress)
            application=@($rule | Get-NetFirewallApplicationFilter | Select-Object Program,Package)
            service=@($rule | Get-NetFirewallServiceFilter | Select-Object Service)
            interface=@($rule | Get-NetFirewallInterfaceFilter | Select-Object InterfaceAlias)
            interface_type=@($rule | Get-NetFirewallInterfaceTypeFilter | Select-Object InterfaceType)
            security=@($rule | Get-NetFirewallSecurityFilter | Select-Object Authentication,Encryption,
                OverrideBlockRules,LocalUser,RemoteUser,RemoteMachine)
        }
    }
}
Save-Section 'services' {
    # PathName is deliberately excluded: service command lines may contain keys.
    Get-CimInstance Win32_Service | Select-Object Name,StartName,StartMode,State,ProcessId
}
Save-Section 'tasks' {
    $scheduler = New-Object -ComObject 'Schedule.Service'
    $scheduler.Connect()
    foreach ($task in @(Get-ScheduledTask)) {
        # COM GetFolder rejects trailing separators on non-root task paths.
        $folderPath = $task.TaskPath.TrimEnd('\')
        if (-not $folderPath) { $folderPath = '\' }
        $registered = $scheduler.GetFolder($folderPath).GetTask($task.TaskName)
        [ordered]@{
            name=$task.TaskName; path=$task.TaskPath; state=[string]$task.State
            principal=($task.Principal | Select-Object UserId,GroupId,LogonType,RunLevel)
            # Owner + group + DACL, no SACL read privilege requested.
            security_descriptor=$registered.GetSecurityDescriptor(7)
            actions=@($task.Actions | Select-Object Execute,WorkingDirectory)
            arguments_omitted=$true
        }
    }
}
Save-Section 'listener-process-owners' {
    $processIds = @(@(Get-NetTCPConnection -State Listen).OwningProcess) + @(@(Get-NetUDPEndpoint).OwningProcess)
    foreach ($processId in @($processIds | Sort-Object -Unique)) {
        if ($processId -eq 0) { continue }
        $process = Get-CimInstance Win32_Process -Filter "ProcessId = $processId"
        if (-not $process) { throw 'Listener process exited during capture; recollection required.' }
        $owner = Invoke-CimMethod -InputObject $process -MethodName GetOwner
        if ($owner.ReturnValue -ne 0) { throw 'Process ownership lookup failed.' }
        [ordered]@{ pid=$processId; name=$process.Name; executable=$process.ExecutablePath
            owner_domain=$owner.Domain; owner_user=$owner.User }
    }
}
Save-Section 'task-file-acls' {
    foreach ($task in @(Get-ScheduledTask)) {
        $taskFile = Join-Path "$env:windir\System32\Tasks" ($task.TaskPath.TrimStart('\') + $task.TaskName)
        $acl = Get-Acl -LiteralPath $taskFile
        [ordered]@{ task=($task.TaskPath + $task.TaskName); owner=$acl.Owner; sddl=$acl.Sddl }
    }
}

$files = @(Get-ChildItem -LiteralPath $destination -File | ForEach-Object {
    [ordered]@{ name=$_.Name; sha256=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash }
})
[ordered]@{
    schema_version=1; platform='windows'; started_at=$started; finished_at=[DateTime]::UtcNow.ToString('o')
    elevated=$true; host_alias='miniwin'; powershell=$PSVersionTable.PSVersion.ToString()
    review_state='PRIVATE_UNREVIEWED'; sections=$receipts.ToArray(); files=$files
    limitations=@('No command arguments, credentials, environment or raw task XML exported.',
        'Identities, paths and addresses still require human sanitization.',
        'Referenced script/config and directory ACLs need a separately reviewed scoped export.',
        'Capture is not atomic; failures or process churn prevent a complete ownership claim.',
        'No reachability, public NAT, WFP third-party filters or tailnet policy proof.')
} | ConvertTo-Json -Depth 16 | Set-Content -LiteralPath (Join-Path $destination 'manifest.json') -Encoding utf8
if (@($receipts | Where-Object status -eq 'failed').Count) {
    Write-Warning 'Incomplete capture: inspect failed section records. Do not certify security acceptance.'
    exit 2
}
Write-Output 'Private capture complete. Review and sanitize before supplying a separate copy to Codex.'
