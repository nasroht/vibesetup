<#
.SYNOPSIS
    VibeSetup Sovereign AI Control Center - Desktop GUI for Windows (miniwin).
.DESCRIPTION
    Native PowerShell + WPF (XAML) control dashboard for local inference, generative media,
    mesh orchestration, and developer toolchain management. Built with Catppuccin Mocha aesthetics.
#>

[CmdletBinding()]
param()

$ProgressPreference = 'SilentlyContinue'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

# Clean XAML definition
[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="⚡ VibeSetup Sovereign AI Control Center"
        Height="780" Width="1060"
        WindowStartupLocation="CenterScreen"
        Background="#1E1E2E"
        Foreground="#CDD6F4"
        FontFamily="Segoe UI">
    <Window.Resources>
        <!-- Card Style -->
        <Style x:Key="CardBorder" TargetType="Border">
            <Setter Property="Background" Value="#181825"/>
            <Setter Property="CornerRadius" Value="8"/>
            <Setter Property="BorderBrush" Value="#313244"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="16"/>
            <Setter Property="Margin" Value="6"/>
        </Style>

        <!-- Button Style Base -->
        <Style TargetType="Button">
            <Setter Property="Foreground" Value="#CDD6F4"/>
            <Setter Property="Background" Value="#313244"/>
            <Setter Property="BorderBrush" Value="#45475A"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="FontSize" Value="12"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Padding" Value="10,6"/>
            <Setter Property="Margin" Value="4"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="border" Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="6" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="border" Property="Background" Value="#45475A"/>
                                <Setter TargetName="border" Property="BorderBrush" Value="#89B4FA"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="border" Property="Background" Value="#585B70"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <!-- Accent Blue Button -->
        <Style x:Key="PrimaryButton" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
            <Setter Property="Background" Value="#1E3A5F"/>
            <Setter Property="BorderBrush" Value="#89B4FA"/>
            <Setter Property="Foreground" Value="#89B4FA"/>
        </Style>

        <!-- Accent Green Button -->
        <Style x:Key="SuccessButton" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
            <Setter Property="Background" Value="#1C3B2B"/>
            <Setter Property="BorderBrush" Value="#A6E3A1"/>
            <Setter Property="Foreground" Value="#A6E3A1"/>
        </Style>

        <!-- Accent Peach/Warning Button -->
        <Style x:Key="WarningButton" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
            <Setter Property="Background" Value="#3D2B1F"/>
            <Setter Property="BorderBrush" Value="#FAB387"/>
            <Setter Property="Foreground" Value="#FAB387"/>
        </Style>

        <!-- Accent Red Button -->
        <Style x:Key="DangerButton" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
            <Setter Property="Background" Value="#3D1E24"/>
            <Setter Property="BorderBrush" Value="#F38BA8"/>
            <Setter Property="Foreground" Value="#F38BA8"/>
        </Style>
    </Window.Resources>

    <Grid Margin="12">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="200"/>
        </Grid.RowDefinitions>

        <!-- Top Header Bar -->
        <Border Grid.Row="0" Background="#11111B" CornerRadius="8" Padding="14,10" Margin="6,0,6,8" BorderBrush="#313244" BorderThickness="1">
            <Grid>
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <StackPanel Grid.Column="0">
                    <TextBlock Text="⚡ VIBESETUP SOVEREIGN AI CONTROL CENTER" FontSize="16" FontWeight="Bold" Foreground="#CBA6F7"/>
                    <TextBlock Text="Node: miniwin (NVIDIA RTX 5080)  •  Gateway: http://mac-llm:4000/v1" FontSize="11" Foreground="#A6ADC8" Margin="0,2,0,0"/>
                </StackPanel>
                <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                    <Button Name="BtnRefresh" Content="🔄 Refresh Status" Style="{StaticResource PrimaryButton}" Height="30"/>
                    <Button Name="BtnOpenWeb" Content="🌐 Open WebUI" Height="30"/>
                </StackPanel>
            </Grid>
        </Border>

        <!-- Main Content Grid: 4 Cards -->
        <Grid Grid.Row="1">
            <Grid.ColumnDefinitions>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="*"/>
            </Grid.ColumnDefinitions>
            <Grid.RowDefinitions>
                <RowDefinition Height="*"/>
                <RowDefinition Height="*"/>
            </Grid.RowDefinitions>

            <!-- Card 1: Local LLM Inference (LM Studio & Qwen 14B) -->
            <Border Grid.Row="0" Grid.Column="0" Style="{StaticResource CardBorder}">
                <DockPanel LastChildFill="True">
                    <TextBlock DockPanel.Dock="Top" Text="🧠 Local LLM Inference (vibe-fast)" FontSize="13" FontWeight="Bold" Foreground="#89B4FA" Margin="0,0,0,6"/>
                    <TextBlock Name="TxtLmsStatus" DockPanel.Dock="Top" Text="Status: Checking..." FontSize="11" Foreground="#A6ADC8" Margin="0,0,0,10"/>
                    
                    <WrapPanel Orientation="Horizontal" VerticalAlignment="Bottom">
                        <Button Name="BtnStartLms" Content="▶ Start Server (:1234)" Style="{StaticResource SuccessButton}"/>
                        <Button Name="BtnStopLms" Content="⏹ Stop Server" Style="{StaticResource DangerButton}"/>
                        <Button Name="BtnGetQwen" Content="📥 Download 14B Q5_K_M"/>
                        <Button Name="BtnGpuQuery" Content="📊 Query GPU / VRAM"/>
                    </WrapPanel>
                </DockPanel>
            </Border>

            <!-- Card 2: Generative Media (FLUX.2 & Wan 2.1 Video) -->
            <Border Grid.Row="0" Grid.Column="1" Style="{StaticResource CardBorder}">
                <DockPanel LastChildFill="True">
                    <TextBlock DockPanel.Dock="Top" Text="🎨 Generative Media (FLUX.2 + Wan 2.1)" FontSize="13" FontWeight="Bold" Foreground="#FAB387" Margin="0,0,0,6"/>
                    <TextBlock Name="TxtMediaStatus" DockPanel.Dock="Top" Text="FLUX: :8800  |  ComfyUI: :8188" FontSize="11" Foreground="#A6ADC8" Margin="0,0,0,10"/>
                    
                    <WrapPanel Orientation="Horizontal" VerticalAlignment="Bottom">
                        <Button Name="BtnLaunchFlux" Content="🖼 Open FLUX UI (:8800)" Style="{StaticResource PrimaryButton}"/>
                        <Button Name="BtnLaunchComfy" Content="🎬 Open ComfyUI (:8188)" Style="{StaticResource PrimaryButton}"/>
                        <Button Name="BtnStartComfy" Content="▶ Start Video Stack" Style="{StaticResource SuccessButton}"/>
                        <Button Name="BtnStopComfy" Content="⏹ Stop Video Stack" Style="{StaticResource DangerButton}"/>
                        <Button Name="BtnGenWallpaper" Content="🌌 Generate 8K Wallpaper"/>
                    </WrapPanel>
                </DockPanel>
            </Border>

            <!-- Card 3: Mesh Orchestration & Synchronization -->
            <Border Grid.Row="1" Grid.Column="0" Style="{StaticResource CardBorder}">
                <DockPanel LastChildFill="True">
                    <TextBlock DockPanel.Dock="Top" Text="🌐 Mesh Orchestration &amp; Sync" FontSize="13" FontWeight="Bold" Foreground="#A6E3A1" Margin="0,0,0,6"/>
                    <TextBlock Name="TxtMeshStatus" DockPanel.Dock="Top" Text="Tailscale: Connected  |  Gateway: Checking..." FontSize="11" Foreground="#A6ADC8" Margin="0,0,0,10"/>
                    
                    <WrapPanel Orientation="Horizontal" VerticalAlignment="Bottom">
                        <Button Name="BtnSyncLocal" Content="🔄 vibe-sync (Local)" Style="{StaticResource PrimaryButton}"/>
                        <Button Name="BtnSyncMesh" Content="📡 vibe-sync (Mesh SSH)"/>
                        <Button Name="BtnTailscaleStatus" Content="📶 Tailscale Status"/>
                        <Button Name="BtnFixAccessibility" Content="⌨ Fix Accessibility / Sticky Keys"/>
                    </WrapPanel>
                </DockPanel>
            </Border>

            <!-- Card 4: Developer Toolchain Health -->
            <Border Grid.Row="1" Grid.Column="1" Style="{StaticResource CardBorder}">
                <DockPanel LastChildFill="True">
                    <TextBlock DockPanel.Dock="Top" Text="🛠 Developer Toolchain &amp; Configs" FontSize="13" FontWeight="Bold" Foreground="#CBA6F7" Margin="0,0,0,6"/>
                    <TextBlock Name="TxtToolsStatus" DockPanel.Dock="Top" Text="Scanning installed tools..." FontSize="11" Foreground="#A6ADC8" Margin="0,0,0,10"/>
                    
                    <WrapPanel Orientation="Horizontal" VerticalAlignment="Bottom">
                        <Button Name="BtnDeployConfigs" Content="🚀 Redeploy Configs &amp; Shims" Style="{StaticResource PrimaryButton}"/>
                        <Button Name="BtnTestMCP" Content="🔌 Test LiteLLM MCP"/>
                        <Button Name="BtnOpenCheatsheet" Content="📋 Open Cheatsheet"/>
                        <Button Name="BtnOpenCode" Content="💻 Launch OpenCode"/>
                    </WrapPanel>
                </DockPanel>
            </Border>
        </Grid>

        <!-- Bottom Log Output Console -->
        <Border Grid.Row="2" Background="#11111B" CornerRadius="8" Padding="12" Margin="6,8,6,0" BorderBrush="#313244" BorderThickness="1">
            <DockPanel LastChildFill="True">
                <DockPanel DockPanel.Dock="Top" Margin="0,0,0,6">
                    <TextBlock Text="📟 System Console Output" FontSize="11" FontWeight="Bold" Foreground="#89B4FA"/>
                    <Button Name="BtnClearLog" Content="Clear Output" HorizontalAlignment="Right" Padding="8,2" FontSize="10" Margin="0"/>
                </DockPanel>
                <TextBox Name="TxtConsole" Background="#11111B" Foreground="#CDD6F4" BorderThickness="0"
                         FontFamily="Consolas" FontSize="11" TextWrapping="Wrap"
                         VerticalScrollBarVisibility="Auto" IsReadOnly="True"/>
            </DockPanel>
        </Border>
    </Grid>
</Window>
"@

# Read XAML
$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [System.Windows.Markup.XamlReader]::Load($reader)

# Find UI Elements
$txtConsole        = $window.FindName("TxtConsole")
$txtLmsStatus      = $window.FindName("TxtLmsStatus")
$txtMediaStatus    = $window.FindName("TxtMediaStatus")
$txtMeshStatus     = $window.FindName("TxtMeshStatus")
$txtToolsStatus    = $window.FindName("TxtToolsStatus")

$btnRefresh        = $window.FindName("BtnRefresh")
$btnOpenWeb        = $window.FindName("BtnOpenWeb")
$btnClearLog       = $window.FindName("BtnClearLog")

$btnStartLms       = $window.FindName("BtnStartLms")
$btnStopLms        = $window.FindName("BtnStopLms")
$btnGetQwen        = $window.FindName("BtnGetQwen")
$btnGpuQuery       = $window.FindName("BtnGpuQuery")

$btnLaunchFlux     = $window.FindName("BtnLaunchFlux")
$btnLaunchComfy    = $window.FindName("BtnLaunchComfy")
$btnStartComfy     = $window.FindName("BtnStartComfy")
$btnStopComfy      = $window.FindName("BtnStopComfy")
$btnGenWallpaper   = $window.FindName("BtnGenWallpaper")

$btnSyncLocal      = $window.FindName("BtnSyncLocal")
$btnSyncMesh       = $window.FindName("BtnSyncMesh")
$btnTailscaleStatus= $window.FindName("BtnTailscaleStatus")
$btnFixAccessibility = $window.FindName("BtnFixAccessibility")

$btnDeployConfigs  = $window.FindName("BtnDeployConfigs")
$btnTestMCP        = $window.FindName("BtnTestMCP")
$btnOpenCheatsheet = $window.FindName("BtnOpenCheatsheet")
$btnOpenCode       = $window.FindName("BtnOpenCode")

# Helper Functions
function Test-FastPort([string]$hostName, [int]$port, [int]$timeoutMs = 150) {
    try {
        $tcp = New-Object System.Net.Sockets.TcpClient
        $iar = $tcp.BeginConnect($hostName, $port, $null, $null)
        if ($iar.AsyncWaitHandle.WaitOne($timeoutMs, $false)) {
            $tcp.EndConnect($iar)
            $tcp.Close()
            return $true
        }
        $tcp.Close()
    } catch {}
    return $false
}

function Append-Log([string]$text) {
    $time = (Get-Date).ToString("HH:mm:ss")
    $txtConsole.AppendText("[$time] $text`r`n")
    $txtConsole.ScrollToEnd()
    [System.Windows.Threading.Dispatcher]::CurrentDispatcher.Invoke([Action]{}, [System.Windows.Threading.DispatcherPriority]::Render)
}

function Update-DashboardStatus() {
    Append-Log "Refreshing system service status..."

    # 1. LM Studio Status
    $lmsProc = Get-Process -Name "*LM Studio*" -ErrorAction SilentlyContinue
    $lmsPort = Test-FastPort "127.0.0.1" 1234 150

    if ($lmsPort) {
        $txtLmsStatus.Text = "Status: ONLINE (:1234 active & listening)"
        $txtLmsStatus.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#A6E3A1")
    } elseif ($lmsProc) {
        $txtLmsStatus.Text = "Status: APP OPEN (Server not listening on :1234)"
        $txtLmsStatus.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#FAB387")
    } else {
        $txtLmsStatus.Text = "Status: OFFLINE"
        $txtLmsStatus.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#F38BA8")
    }

    # 2. Generative Media Ports (Fast non-blocking socket test)
    $fluxOnline = Test-FastPort "127.0.0.1" 8800 150
    $comfyOnline = Test-FastPort "127.0.0.1" 8188 150
    $txtMediaStatus.Text = "FLUX (:8800): $(if ($fluxOnline) {'ONLINE'} else {'OFFLINE'})  |  ComfyUI (:8188): $(if ($comfyOnline) {'ONLINE'} else {'OFFLINE'})"
    
    # 3. Mesh & Gateway Status
    $gwOnline = $false
    if (Test-FastPort "mac-llm" 4000 200) {
        try {
            $res = Invoke-RestMethod -Uri "http://mac-llm:4000/health/readiness" -TimeoutSec 1 -ErrorAction SilentlyContinue
            $gwOnline = $true
        } catch {}
    }
    $txtMeshStatus.Text = "Tailscale: Connected  |  LiteLLM Gateway: $(if ($gwOnline) {'ONLINE (mac-llm:4000)'} else {'Standby / Fallback'})"

    # 4. Toolchain Scan
    $tools = @("go", "python", "uv", "opencode", "gitleaks", "mods", "aichat", "starship", "pwsh")
    $found = 0
    foreach ($t in $tools) {
        if (Get-Command $t -ErrorAction SilentlyContinue) { $found++ }
    }
    $txtToolsStatus.Text = "Toolchain Health: $found / $($tools.Count) tools active in PATH"
    Append-Log "Status check complete. Found $found/$($tools.Count) CLI tools."
}

# Button Click Handlers
$btnClearLog.Add_Click({
    $txtConsole.Clear()
})

$btnRefresh.Add_Click({
    Update-DashboardStatus
})

$btnOpenWeb.Add_Click({
    Append-Log "Opening Open WebUI Studio..."
    Start-Process "http://miniwin:8080"
})

$btnStartLms.Add_Click({
    Append-Log "Starting LM Studio local inference server on port 1234..."
    $lmsExe = "$HOME\.lmstudio\bin\lms.exe"
    if (Test-Path $lmsExe) {
        $out = & $lmsExe server start --port 1234 --bind 0.0.0.0 --cors 2>&1
        Append-Log $out
    } else {
        Append-Log "Error: lms.exe not found at $lmsExe"
    }
    Update-DashboardStatus
})

$btnStopLms.Add_Click({
    Append-Log "Stopping LM Studio server..."
    $lmsExe = "$HOME\.lmstudio\bin\lms.exe"
    if (Test-Path $lmsExe) {
        $out = & $lmsExe server stop 2>&1
        Append-Log $out
    }
    Update-DashboardStatus
})

$btnGetQwen.Add_Click({
    Append-Log "Downloading Qwen2.5-Coder-14B-Instruct Q5_K_M via LM Studio..."
    $lmsExe = "$HOME\.lmstudio\bin\lms.exe"
    if (Test-Path $lmsExe) {
        Start-Process $lmsExe -ArgumentList "get -y qwen2.5-coder-14b-instruct@q5_k_m" -NoNewWindow
        Append-Log "Model download initiated in background."
    }
})

$btnGpuQuery.Add_Click({
    Append-Log "Querying NVIDIA RTX 5080..."
    if (Get-Command nvidia-smi -ErrorAction SilentlyContinue) {
        $out = & nvidia-smi --query-gpu=name,temperature.gpu,utilization.gpu,memory.used,memory.total --format=csv,noheader 2>&1
        Append-Log "GPU: $out"
    } else {
        Append-Log "Error: nvidia-smi not found in PATH."
    }
})

$btnLaunchFlux.Add_Click({
    Append-Log "Launching FLUX.2 Web Studio at http://miniwin:8800..."
    Start-Process "http://miniwin:8800"
})

$btnLaunchComfy.Add_Click({
    Append-Log "Launching ComfyUI Studio at http://127.0.0.1:8188..."
    Start-Process "http://127.0.0.1:8188"
})

$btnStartComfy.Add_Click({
    Append-Log "Starting ComfyUI Wan 2.1 Video Generation Stack..."
    if (Test-Path "C:\Scripts\start-comfyui.ps1") {
        & "C:\Scripts\start-comfyui.ps1"
        Append-Log "ComfyUI service started in background. Access at http://127.0.0.1:8188"
    } else {
        Append-Log "Error: C:\Scripts\start-comfyui.ps1 not found."
    }
    Update-DashboardStatus
})

$btnStopComfy.Add_Click({
    Append-Log "Stopping ComfyUI video stack..."
    if (Test-Path "C:\Scripts\start-comfyui.ps1") {
        & "C:\Scripts\start-comfyui.ps1" -Stop
        Append-Log "ComfyUI stopped."
    }
    Update-DashboardStatus
})

$btnGenWallpaper.Add_Click({
    Append-Log "Initiating 8K Wallpaper generation via vibe-img..."
    if (Test-Path "C:\Scripts\vibe-img.ps1") {
        Start-Process pwsh.exe -ArgumentList "-NoProfile -Command `"`& 'C:\Scripts\vibe-img.ps1' wallpaper -Prompt 'cyberpunk neon city rain ultra high detail'; Read-Host 'Press Enter to close'`""
        Append-Log "Wallpaper job launched in terminal window."
    }
})

$btnSyncLocal.Add_Click({
    Append-Log "Running vibe-sync (LocalOnly)..."
    if (Test-Path "C:\Scripts\vibe-sync.ps1") {
        $out = & "C:\Scripts\vibe-sync.ps1" -LocalOnly 2>&1
        Append-Log ($out -join "`r`n")
    }
    Update-DashboardStatus
})

$btnSyncMesh.Add_Click({
    Append-Log "Running vibe-sync across full mesh..."
    if (Test-Path "C:\Scripts\vibe-sync.ps1") {
        Start-Process pwsh.exe -ArgumentList "-NoProfile -Command `"`& 'C:\Scripts\vibe-sync.ps1'; Read-Host 'Press Enter to close'`""
        Append-Log "Mesh sync launched in console."
    }
})

$btnTailscaleStatus.Add_Click({
    Append-Log "Querying Tailscale status..."
    if (Get-Command tailscale -ErrorAction SilentlyContinue) {
        $out = & tailscale status 2>&1
        Append-Log ($out -join "`r`n")
    } else {
        Append-Log "Tailscale CLI not detected."
    }
})

$btnFixAccessibility.Add_Click({
    Append-Log "Applying keyboard accessibility flags (suppressing Sticky Keys)..."
    if (Test-Path "C:\Scripts\fix-keyboard-and-accessibility.ps1") {
        & "C:\Scripts\fix-keyboard-and-accessibility.ps1"
        Append-Log "Sticky keys suppressed and Norwegian keyboard locked."
    }
})

$btnDeployConfigs.Add_Click({
    Append-Log "Redeploying configurations and Scoop shims..."
    $py = (Get-Command python -ErrorAction SilentlyContinue).Source
    $repo = Split-Path -Parent $PSScriptRoot
    if (Test-Path "$repo\scripts\render_configs.py") {
        $out = & $py "$repo\scripts\render_configs.py" --deploy 2>&1
        Append-Log ($out -join "`r`n")
    }
    Update-DashboardStatus
})

$btnTestMCP.Add_Click({
    Append-Log "Verifying LiteLLM MCP server script..."
    if (Test-Path "C:\Scripts\litellm-mcp.py") {
        Append-Log "MCP Server detected: C:\Scripts\litellm-mcp.py"
        Append-Log "Antigravity config: C:\Users\$env:USERNAME\.gemini\config\mcp_config.json"
    }
})

$btnOpenCheatsheet.Add_Click({
    Append-Log "Launching Catppuccin Cheatsheet Viewer..."
    Start-Process "C:\Scripts\cheatsheet.html"
})

$btnOpenCode.Add_Click({
    Append-Log "Launching OpenCode..."
    Start-Process pwsh.exe -ArgumentList "-NoProfile -Command opencode"
})

# Initial Load
$window.Add_ContentRendered({
    Append-Log "Control Center initialized. Ready."
    [System.Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvoke([Action]{
        Update-DashboardStatus
    }, [System.Windows.Threading.DispatcherPriority]::Background)
})

# Show Window
$window.ShowDialog() | Out-Null
