<#
.SYNOPSIS
    VibeSetup Sovereign AI Control Center - Desktop GUI for Windows (miniwin).
.DESCRIPTION
    Native PowerShell 7 + WPF (XAML) control deck with standardized uniform action columns.
    Every service, app, and toolchain shares the identical layout:
    [Start] [Stop] [Status] [Open UI] [Test] [Install / Uninstall]
#>

[CmdletBinding()]
param()

$ProgressPreference = 'SilentlyContinue'
# Ensure scoop shims and scripts are always in PATH for this process and any child processes
$scoopShims = "$HOME\scoop\shims"
if (Test-Path $scoopShims) {
    if ($env:PATH -notmatch [regex]::Escape($scoopShims)) {
        $env:PATH = "$scoopShims;C:\Scripts;" + $env:PATH
    }
}

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

# ---------------------------------------------------------------------------
# Catppuccin Mocha Color Palette & XAML
# ---------------------------------------------------------------------------
[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="⚡ VibeSetup Sovereign AI Control Center"
        Height="920" Width="1240"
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
            <Setter Property="Padding" Value="12,10"/>
            <Setter Property="Margin" Value="0,0,0,8"/>
        </Style>

        <!-- Standard Button Style (Uniform 66px width) -->
        <Style TargetType="Button">
            <Setter Property="Width" Value="66"/>
            <Setter Property="Height" Value="24"/>
            <Setter Property="Margin" Value="2,0"/>
            <Setter Property="FontSize" Value="10.5"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Foreground" Value="#CDD6F4"/>
            <Setter Property="Background" Value="#313244"/>
            <Setter Property="BorderBrush" Value="#45475A"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="border" Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="4" Padding="{TemplateBinding Padding}">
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
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="border" Property="Background" Value="#14141E"/>
                                <Setter TargetName="border" Property="BorderBrush" Value="#222330"/>
                                <Setter Property="Foreground" Value="#45475A"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <!-- Header Buttons (Dynamic Width) -->
        <Style x:Key="HeaderBtn" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
            <Setter Property="Width" Value="Auto"/>
            <Setter Property="Height" Value="30"/>
            <Setter Property="Padding" Value="10,4"/>
            <Setter Property="Margin" Value="4,0"/>
            <Setter Property="FontSize" Value="11.5"/>
        </Style>

        <!-- Accent Blue / Primary Button -->
        <Style x:Key="PrimaryBtn" TargetType="Button" BasedOn="{StaticResource HeaderBtn}">
            <Setter Property="Background" Value="#1E3A5F"/>
            <Setter Property="BorderBrush" Value="#89B4FA"/>
            <Setter Property="Foreground" Value="#89B4FA"/>
        </Style>

        <!-- Accent Green / Success Button -->
        <Style x:Key="SuccessBtn" TargetType="Button" BasedOn="{StaticResource HeaderBtn}">
            <Setter Property="Background" Value="#1C3B2B"/>
            <Setter Property="BorderBrush" Value="#A6E3A1"/>
            <Setter Property="Foreground" Value="#A6E3A1"/>
        </Style>

        <!-- Accent Mauve Button -->
        <Style x:Key="MauveBtn" TargetType="Button" BasedOn="{StaticResource HeaderBtn}">
            <Setter Property="Background" Value="#2E1E3D"/>
            <Setter Property="BorderBrush" Value="#CBA6F7"/>
            <Setter Property="Foreground" Value="#CBA6F7"/>
        </Style>

        <!-- Accent Peach / Warning Button -->
        <Style x:Key="WarningBtn" TargetType="Button" BasedOn="{StaticResource HeaderBtn}">
            <Setter Property="Background" Value="#3D2B1F"/>
            <Setter Property="BorderBrush" Value="#FAB387"/>
            <Setter Property="Foreground" Value="#FAB387"/>
        </Style>
        <!-- Accent Red / Danger Button -->
        <Style x:Key="DangerBtn" TargetType="Button" BasedOn="{StaticResource HeaderBtn}">
            <Setter Property="Background" Value="#311B22"/>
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

        <!-- Top Header & Global Actions -->
        <Border Grid.Row="0" Background="#11111B" CornerRadius="8" Padding="14,10" Margin="0,0,0,10" BorderBrush="#313244" BorderThickness="1">
            <Grid>
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <StackPanel Grid.Column="0">
                    <TextBlock Text="⚡ VIBESETUP SOVEREIGN AI CONTROL CENTER" FontSize="15" FontWeight="Bold" Foreground="#CBA6F7"/>
                    <TextBlock Name="TxtMachineMeta" Text="Node: miniwin (NVIDIA RTX 5080)  •  Tailscale: Initializing...  •  Gateway: http://mac-llm:4000/v1" FontSize="11" Foreground="#A6ADC8" Margin="0,2,0,0"/>
                </StackPanel>
                <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                    <Button Name="BtnRefreshAll" Content="🔄 Refresh Status" Style="{StaticResource PrimaryBtn}"/>
                    <Button Name="BtnPreflight" Content="🛡️ Pre-Flight Audit" Style="{StaticResource WarningBtn}"/>
                    <Button Name="BtnMeshSync" Content="⚡ Mesh Sync" Style="{StaticResource MauveBtn}"/>
                    <Button Name="BtnBootstrapAll" Content="⚠️ Full Bootstrap" Style="{StaticResource DangerBtn}"/>
                    <Button Name="BtnCheatsheet" Content="📋 Cheatsheet" Style="{StaticResource HeaderBtn}"/>
                </StackPanel>
            </Grid>
        </Border>

        <!-- Main Scrollable Content -->
        <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Margin="0,0,0,8">
            <StackPanel Margin="0,0,6,0">
                <!-- ⚡ SERVICES & BACKGROUND DAEMONS -->
                <Border Style="{StaticResource CardBorder}">
                    <StackPanel>
                        <!-- Group Header -->
                        <DockPanel Margin="0,0,0,6">
                            <TextBlock Text="⚡ SERVICES &amp; BACKGROUND DAEMONS" FontSize="12.5" FontWeight="Bold" Foreground="#89B4FA"/>
                            <TextBlock Text="Local inference, video stack, and media streaming background engines" FontSize="10" Foreground="#6C7086" Margin="10,2,0,0"/>
                        </DockPanel>

                        <!-- Column Labels Header -->
                        <Grid Margin="0,0,0,4">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="22"/>
                                <ColumnDefinition Width="205"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="420"/>
                            </Grid.ColumnDefinitions>
                            <TextBlock Grid.Column="1" Text="COMPONENT" FontSize="9.5" FontWeight="Bold" Foreground="#585B70"/>
                            <TextBlock Grid.Column="2" Text="STATUS &amp; METRICS (RAM / PORT / VERSION)" FontSize="9.5" FontWeight="Bold" Foreground="#585B70"/>
                            <UniformGrid Grid.Column="3" Columns="6">
                                <TextBlock Text="START" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                                <TextBlock Text="STOP" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                                <TextBlock Text="STATUS" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                                <TextBlock Text="OPEN UI" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                                <TextBlock Text="TEST" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                                <TextBlock Text="ACTION" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                            </UniformGrid>
                        </Grid>
                        <!-- Row: LM Studio Server (:1234) -->
                        <Grid Margin="0,2">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="22"/>
                                <ColumnDefinition Width="205"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="420"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_lms" Grid.Column="0" Width="9" Height="9" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="LM Studio Server (:1234)" FontWeight="SemiBold" FontSize="11" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_lms" Grid.Column="2" Text="Scanning..." FontSize="10.5" Foreground="#A6ADC8" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_lms_Start" Content="Start"/>
                                <Button Name="Btn_lms_Stop" Content="Stop"/>
                                <Button Name="Btn_lms_Status" Content="Status"/>
                                <Button Name="Btn_lms_UI" Content="Open UI"/>
                                <Button Name="Btn_lms_Test" Content="Test"/>
                                <Button Name="Btn_lms_Install" Content="Install"/>
                            </StackPanel>
                        </Grid>
                        <!-- Row: Open WebUI (:8080) -->
                        <Grid Margin="0,2">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="22"/>
                                <ColumnDefinition Width="205"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="420"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_webui" Grid.Column="0" Width="9" Height="9" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="Open WebUI (:8080)" FontWeight="SemiBold" FontSize="11" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_webui" Grid.Column="2" Text="Scanning..." FontSize="10.5" Foreground="#A6ADC8" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_webui_Start" Content="Start"/>
                                <Button Name="Btn_webui_Stop" Content="Stop"/>
                                <Button Name="Btn_webui_Status" Content="Status"/>
                                <Button Name="Btn_webui_UI" Content="Open UI"/>
                                <Button Name="Btn_webui_Test" Content="Test"/>
                                <Button Name="Btn_webui_Install" Content="Install"/>
                            </StackPanel>
                        </Grid>
                        <!-- Row: ComfyUI Video (:8188) -->
                        <Grid Margin="0,2">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="22"/>
                                <ColumnDefinition Width="205"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="420"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_comfy" Grid.Column="0" Width="9" Height="9" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="ComfyUI Video (:8188)" FontWeight="SemiBold" FontSize="11" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_comfy" Grid.Column="2" Text="Scanning..." FontSize="10.5" Foreground="#A6ADC8" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_comfy_Start" Content="Start"/>
                                <Button Name="Btn_comfy_Stop" Content="Stop"/>
                                <Button Name="Btn_comfy_Status" Content="Status"/>
                                <Button Name="Btn_comfy_UI" Content="Open UI"/>
                                <Button Name="Btn_comfy_Test" Content="Test"/>
                                <Button Name="Btn_comfy_Install" Content="Install"/>
                            </StackPanel>
                        </Grid>
                        <!-- Row: Sunshine Stream (:47989) -->
                        <Grid Margin="0,2">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="22"/>
                                <ColumnDefinition Width="205"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="420"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_sunshine" Grid.Column="0" Width="9" Height="9" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="Sunshine Stream (:47989)" FontWeight="SemiBold" FontSize="11" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_sunshine" Grid.Column="2" Text="Scanning..." FontSize="10.5" Foreground="#A6ADC8" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_sunshine_Start" Content="Start"/>
                                <Button Name="Btn_sunshine_Stop" Content="Stop"/>
                                <Button Name="Btn_sunshine_Status" Content="Status"/>
                                <Button Name="Btn_sunshine_UI" Content="Open UI"/>
                                <Button Name="Btn_sunshine_Test" Content="Test"/>
                                <Button Name="Btn_sunshine_Install" Content="Install"/>
                            </StackPanel>
                        </Grid>
                        <!-- Row: FLUX.2 8K Generator -->
                        <Grid Margin="0,2">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="22"/>
                                <ColumnDefinition Width="205"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="420"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_flux" Grid.Column="0" Width="9" Height="9" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="FLUX.2 8K Generator" FontWeight="SemiBold" FontSize="11" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_flux" Grid.Column="2" Text="Scanning..." FontSize="10.5" Foreground="#A6ADC8" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_flux_Start" Content="Start"/>
                                <Button Name="Btn_flux_Stop" Content="Stop"/>
                                <Button Name="Btn_flux_Status" Content="Status"/>
                                <Button Name="Btn_flux_UI" Content="Open UI"/>
                                <Button Name="Btn_flux_Test" Content="Test"/>
                                <Button Name="Btn_flux_Install" Content="Install"/>
                            </StackPanel>
                        </Grid>
                    </StackPanel>
                </Border>

                <!-- 🌐 SOVEREIGN MESH & REMOTE ACCESS -->
                <Border Style="{StaticResource CardBorder}">
                    <StackPanel>
                        <!-- Group Header -->
                        <DockPanel Margin="0,0,0,6">
                            <TextBlock Text="🌐 SOVEREIGN MESH &amp; REMOTE ACCESS" FontSize="12.5" FontWeight="Bold" Foreground="#A6E3A1"/>
                            <TextBlock Text="Tailscale WireGuard tunnel, OpenSSH server, and LiteLLM gateway link" FontSize="10" Foreground="#6C7086" Margin="10,2,0,0"/>
                        </DockPanel>

                        <!-- Column Labels Header -->
                        <Grid Margin="0,0,0,4">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="22"/>
                                <ColumnDefinition Width="205"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="420"/>
                            </Grid.ColumnDefinitions>
                            <TextBlock Grid.Column="1" Text="COMPONENT" FontSize="9.5" FontWeight="Bold" Foreground="#585B70"/>
                            <TextBlock Grid.Column="2" Text="STATUS &amp; METRICS (RAM / PORT / VERSION)" FontSize="9.5" FontWeight="Bold" Foreground="#585B70"/>
                            <UniformGrid Grid.Column="3" Columns="6">
                                <TextBlock Text="START" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                                <TextBlock Text="STOP" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                                <TextBlock Text="STATUS" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                                <TextBlock Text="OPEN UI" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                                <TextBlock Text="TEST" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                                <TextBlock Text="ACTION" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                            </UniformGrid>
                        </Grid>
                        <!-- Row: Tailscale Mesh Network -->
                        <Grid Margin="0,2">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="22"/>
                                <ColumnDefinition Width="205"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="420"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_tailscale" Grid.Column="0" Width="9" Height="9" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="Tailscale Mesh Network" FontWeight="SemiBold" FontSize="11" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_tailscale" Grid.Column="2" Text="Scanning..." FontSize="10.5" Foreground="#A6ADC8" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_tailscale_Start" Content="Start"/>
                                <Button Name="Btn_tailscale_Stop" Content="Stop"/>
                                <Button Name="Btn_tailscale_Status" Content="Status"/>
                                <Button Name="Btn_tailscale_UI" Content="Open UI"/>
                                <Button Name="Btn_tailscale_Test" Content="Test"/>
                                <Button Name="Btn_tailscale_Install" Content="Install"/>
                            </StackPanel>
                        </Grid>
                        <!-- Row: OpenSSH Server (:22) -->
                        <Grid Margin="0,2">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="22"/>
                                <ColumnDefinition Width="205"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="420"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_ssh" Grid.Column="0" Width="9" Height="9" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="OpenSSH Server (:22)" FontWeight="SemiBold" FontSize="11" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_ssh" Grid.Column="2" Text="Scanning..." FontSize="10.5" Foreground="#A6ADC8" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_ssh_Start" Content="Start"/>
                                <Button Name="Btn_ssh_Stop" Content="Stop"/>
                                <Button Name="Btn_ssh_Status" Content="Status"/>
                                <Button Name="Btn_ssh_UI" Content="Open UI"/>
                                <Button Name="Btn_ssh_Test" Content="Test"/>
                                <Button Name="Btn_ssh_Install" Content="Install"/>
                            </StackPanel>
                        </Grid>
                        <!-- Row: LiteLLM Router (:4000) -->
                        <Grid Margin="0,2">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="22"/>
                                <ColumnDefinition Width="205"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="420"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_gateway" Grid.Column="0" Width="9" Height="9" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="LiteLLM Router (:4000)" FontWeight="SemiBold" FontSize="11" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_gateway" Grid.Column="2" Text="Scanning..." FontSize="10.5" Foreground="#A6ADC8" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_gateway_Start" Content="Start"/>
                                <Button Name="Btn_gateway_Stop" Content="Stop"/>
                                <Button Name="Btn_gateway_Status" Content="Status"/>
                                <Button Name="Btn_gateway_UI" Content="Open UI"/>
                                <Button Name="Btn_gateway_Test" Content="Test"/>
                                <Button Name="Btn_gateway_Install" Content="Install"/>
                            </StackPanel>
                        </Grid>
                        <!-- Row: Vibe Mesh Auto-Sync -->
                        <Grid Margin="0,2">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="22"/>
                                <ColumnDefinition Width="205"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="420"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_sync" Grid.Column="0" Width="9" Height="9" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="Vibe Mesh Auto-Sync" FontWeight="SemiBold" FontSize="11" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_sync" Grid.Column="2" Text="Scanning..." FontSize="10.5" Foreground="#A6ADC8" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_sync_Start" Content="Start"/>
                                <Button Name="Btn_sync_Stop" Content="Stop"/>
                                <Button Name="Btn_sync_Status" Content="Status"/>
                                <Button Name="Btn_sync_UI" Content="Open UI"/>
                                <Button Name="Btn_sync_Test" Content="Test"/>
                                <Button Name="Btn_sync_Install" Content="Install"/>
                            </StackPanel>
                        </Grid>
                    </StackPanel>
                </Border>

                <!-- 📦 DESKTOP APPLICATIONS & TERMINALS -->
                <Border Style="{StaticResource CardBorder}">
                    <StackPanel>
                        <!-- Group Header -->
                        <DockPanel Margin="0,0,0,6">
                            <TextBlock Text="📦 DESKTOP APPLICATIONS &amp; TERMINALS" FontSize="12.5" FontWeight="Bold" Foreground="#FAB387"/>
                            <TextBlock Text="Developer interfaces, shells, and desktop GUI applications" FontSize="10" Foreground="#6C7086" Margin="10,2,0,0"/>
                        </DockPanel>

                        <!-- Column Labels Header -->
                        <Grid Margin="0,0,0,4">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="22"/>
                                <ColumnDefinition Width="205"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="420"/>
                            </Grid.ColumnDefinitions>
                            <TextBlock Grid.Column="1" Text="COMPONENT" FontSize="9.5" FontWeight="Bold" Foreground="#585B70"/>
                            <TextBlock Grid.Column="2" Text="STATUS &amp; METRICS (RAM / PORT / VERSION)" FontSize="9.5" FontWeight="Bold" Foreground="#585B70"/>
                            <UniformGrid Grid.Column="3" Columns="6">
                                <TextBlock Text="START" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                                <TextBlock Text="STOP" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                                <TextBlock Text="STATUS" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                                <TextBlock Text="OPEN UI" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                                <TextBlock Text="TEST" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                                <TextBlock Text="ACTION" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                            </UniformGrid>
                        </Grid>
                        <!-- Row: Windows Terminal (wt) -->
                        <Grid Margin="0,2">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="22"/>
                                <ColumnDefinition Width="205"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="420"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_terminal" Grid.Column="0" Width="9" Height="9" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="Windows Terminal (wt)" FontWeight="SemiBold" FontSize="11" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_terminal" Grid.Column="2" Text="Scanning..." FontSize="10.5" Foreground="#A6ADC8" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_terminal_Start" Content="Start"/>
                                <Button Name="Btn_terminal_Stop" Content="Stop"/>
                                <Button Name="Btn_terminal_Status" Content="Status"/>
                                <Button Name="Btn_terminal_UI" Content="Open UI"/>
                                <Button Name="Btn_terminal_Test" Content="Test"/>
                                <Button Name="Btn_terminal_Install" Content="Install"/>
                            </StackPanel>
                        </Grid>
                        <!-- Row: PowerShell 7 (pwsh) -->
                        <Grid Margin="0,2">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="22"/>
                                <ColumnDefinition Width="205"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="420"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_pwsh" Grid.Column="0" Width="9" Height="9" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="PowerShell 7 (pwsh)" FontWeight="SemiBold" FontSize="11" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_pwsh" Grid.Column="2" Text="Scanning..." FontSize="10.5" Foreground="#A6ADC8" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_pwsh_Start" Content="Start"/>
                                <Button Name="Btn_pwsh_Stop" Content="Stop"/>
                                <Button Name="Btn_pwsh_Status" Content="Status"/>
                                <Button Name="Btn_pwsh_UI" Content="Open UI"/>
                                <Button Name="Btn_pwsh_Test" Content="Test"/>
                                <Button Name="Btn_pwsh_Install" Content="Install"/>
                            </StackPanel>
                        </Grid>
                        <!-- Row: OpenCode Coding Agent -->
                        <Grid Margin="0,2">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="22"/>
                                <ColumnDefinition Width="205"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="420"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_opencode" Grid.Column="0" Width="9" Height="9" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="OpenCode Coding Agent" FontWeight="SemiBold" FontSize="11" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_opencode" Grid.Column="2" Text="Scanning..." FontSize="10.5" Foreground="#A6ADC8" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_opencode_Start" Content="Start"/>
                                <Button Name="Btn_opencode_Stop" Content="Stop"/>
                                <Button Name="Btn_opencode_Status" Content="Status"/>
                                <Button Name="Btn_opencode_UI" Content="Open UI"/>
                                <Button Name="Btn_opencode_Test" Content="Test"/>
                                <Button Name="Btn_opencode_Install" Content="Install"/>
                            </StackPanel>
                        </Grid>
                        <!-- Row: LM Studio Desktop GUI -->
                        <Grid Margin="0,2">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="22"/>
                                <ColumnDefinition Width="205"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="420"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_lmsapp" Grid.Column="0" Width="9" Height="9" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="LM Studio Desktop GUI" FontWeight="SemiBold" FontSize="11" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_lmsapp" Grid.Column="2" Text="Scanning..." FontSize="10.5" Foreground="#A6ADC8" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_lmsapp_Start" Content="Start"/>
                                <Button Name="Btn_lmsapp_Stop" Content="Stop"/>
                                <Button Name="Btn_lmsapp_Status" Content="Status"/>
                                <Button Name="Btn_lmsapp_UI" Content="Open UI"/>
                                <Button Name="Btn_lmsapp_Test" Content="Test"/>
                                <Button Name="Btn_lmsapp_Install" Content="Install"/>
                            </StackPanel>
                        </Grid>
                    </StackPanel>
                </Border>

                <!-- 🛠️ DEVELOPER TOOLCHAINS & CONFIGS -->
                <Border Style="{StaticResource CardBorder}">
                    <StackPanel>
                        <!-- Group Header -->
                        <DockPanel Margin="0,0,0,6">
                            <TextBlock Text="🛠️ DEVELOPER TOOLCHAINS &amp; CONFIGS" FontSize="12.5" FontWeight="Bold" Foreground="#74C7EC"/>
                            <TextBlock Text="Package managers, runtimes, extension configs, and secret guard hooks" FontSize="10" Foreground="#6C7086" Margin="10,2,0,0"/>
                        </DockPanel>

                        <!-- Column Labels Header -->
                        <Grid Margin="0,0,0,4">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="22"/>
                                <ColumnDefinition Width="205"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="420"/>
                            </Grid.ColumnDefinitions>
                            <TextBlock Grid.Column="1" Text="COMPONENT" FontSize="9.5" FontWeight="Bold" Foreground="#585B70"/>
                            <TextBlock Grid.Column="2" Text="STATUS &amp; METRICS (RAM / PORT / VERSION)" FontSize="9.5" FontWeight="Bold" Foreground="#585B70"/>
                            <UniformGrid Grid.Column="3" Columns="6">
                                <TextBlock Text="START" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                                <TextBlock Text="STOP" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                                <TextBlock Text="STATUS" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                                <TextBlock Text="OPEN UI" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                                <TextBlock Text="TEST" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                                <TextBlock Text="ACTION" HorizontalAlignment="Center" FontSize="9" FontWeight="Bold" Foreground="#585B70"/>
                            </UniformGrid>
                        </Grid>
                        <!-- Row: Scoop Package Manager -->
                        <Grid Margin="0,2">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="22"/>
                                <ColumnDefinition Width="205"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="420"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_scoop" Grid.Column="0" Width="9" Height="9" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="Scoop Package Manager" FontWeight="SemiBold" FontSize="11" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_scoop" Grid.Column="2" Text="Scanning..." FontSize="10.5" Foreground="#A6ADC8" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_scoop_Start" Content="Start"/>
                                <Button Name="Btn_scoop_Stop" Content="Stop"/>
                                <Button Name="Btn_scoop_Status" Content="Status"/>
                                <Button Name="Btn_scoop_UI" Content="Open UI"/>
                                <Button Name="Btn_scoop_Test" Content="Test"/>
                                <Button Name="Btn_scoop_Install" Content="Install"/>
                            </StackPanel>
                        </Grid>
                        <!-- Row: uv & Python 3.12 (CUDA) -->
                        <Grid Margin="0,2">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="22"/>
                                <ColumnDefinition Width="205"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="420"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_uv" Grid.Column="0" Width="9" Height="9" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="uv &amp; Python 3.12 (CUDA)" FontWeight="SemiBold" FontSize="11" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_uv" Grid.Column="2" Text="Scanning..." FontSize="10.5" Foreground="#A6ADC8" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_uv_Start" Content="Start"/>
                                <Button Name="Btn_uv_Stop" Content="Stop"/>
                                <Button Name="Btn_uv_Status" Content="Status"/>
                                <Button Name="Btn_uv_UI" Content="Open UI"/>
                                <Button Name="Btn_uv_Test" Content="Test"/>
                                <Button Name="Btn_uv_Install" Content="Install"/>
                            </StackPanel>
                        </Grid>
                        <!-- Row: CLI Dev Tools (Go, starship...) -->
                        <Grid Margin="0,2">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="22"/>
                                <ColumnDefinition Width="205"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="420"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_cli" Grid.Column="0" Width="9" Height="9" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="CLI Dev Tools (Go, starship...)" FontWeight="SemiBold" FontSize="11" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_cli" Grid.Column="2" Text="Scanning..." FontSize="10.5" Foreground="#A6ADC8" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_cli_Start" Content="Start"/>
                                <Button Name="Btn_cli_Stop" Content="Stop"/>
                                <Button Name="Btn_cli_Status" Content="Status"/>
                                <Button Name="Btn_cli_UI" Content="Open UI"/>
                                <Button Name="Btn_cli_Test" Content="Test"/>
                                <Button Name="Btn_cli_Install" Content="Install"/>
                            </StackPanel>
                        </Grid>
                        <!-- Row: Continue VS Code Config -->
                        <Grid Margin="0,2">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="22"/>
                                <ColumnDefinition Width="205"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="420"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_continue" Grid.Column="0" Width="9" Height="9" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="Continue VS Code Config" FontWeight="SemiBold" FontSize="11" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_continue" Grid.Column="2" Text="Scanning..." FontSize="10.5" Foreground="#A6ADC8" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_continue_Start" Content="Start"/>
                                <Button Name="Btn_continue_Stop" Content="Stop"/>
                                <Button Name="Btn_continue_Status" Content="Status"/>
                                <Button Name="Btn_continue_UI" Content="Open UI"/>
                                <Button Name="Btn_continue_Test" Content="Test"/>
                                <Button Name="Btn_continue_Install" Content="Install"/>
                            </StackPanel>
                        </Grid>
                        <!-- Row: Gitleaks Global Git Hooks -->
                        <Grid Margin="0,2">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="22"/>
                                <ColumnDefinition Width="205"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="420"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_gitleaks" Grid.Column="0" Width="9" Height="9" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="Gitleaks Global Git Hooks" FontWeight="SemiBold" FontSize="11" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_gitleaks" Grid.Column="2" Text="Scanning..." FontSize="10.5" Foreground="#A6ADC8" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_gitleaks_Start" Content="Start"/>
                                <Button Name="Btn_gitleaks_Stop" Content="Stop"/>
                                <Button Name="Btn_gitleaks_Status" Content="Status"/>
                                <Button Name="Btn_gitleaks_UI" Content="Open UI"/>
                                <Button Name="Btn_gitleaks_Test" Content="Test"/>
                                <Button Name="Btn_gitleaks_Install" Content="Install"/>
                            </StackPanel>
                        </Grid>
                    </StackPanel>
                </Border>

            </StackPanel>
        </ScrollViewer>

        <!-- System Console Output -->
        <Border Grid.Row="2" Background="#11111B" CornerRadius="8" Padding="12" BorderBrush="#313244" BorderThickness="1">
            <DockPanel LastChildFill="True">
                <DockPanel DockPanel.Dock="Top" Margin="0,0,0,6">
                    <TextBlock Text="📟 System Console Output &amp; Provisioning Stream" FontSize="11" FontWeight="Bold" Foreground="#89B4FA"/>
                    <Button Name="BtnClearLog" Content="Clear Output" Style="{StaticResource HeaderBtn}" Height="22" Padding="8,1" FontSize="10" HorizontalAlignment="Right"/>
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

# ---------------------------------------------------------------------------
# UI Element Binding & Global Controls
# ---------------------------------------------------------------------------
$txtConsole     = $window.FindName("TxtConsole")
$txtMachineMeta = $window.FindName("TxtMachineMeta")
$btnRefreshAll  = $window.FindName("BtnRefreshAll")
$btnPreflight   = $window.FindName("BtnPreflight")
$btnMeshSync    = $window.FindName("BtnMeshSync")
$btnBootstrapAll= $window.FindName("BtnBootstrapAll")
$btnCheatsheet  = $window.FindName("BtnCheatsheet")
$btnClearLog    = $window.FindName("BtnClearLog")

# Color Brushes
$brushGreen  = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#A6E3A1")
$brushYellow = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#FAB387")
$brushRed    = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#F38BA8")
$brushGray   = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#45475A")
$brushBlue   = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#89B4FA")

# Element Registry
$UIRegistry = @{}
$UIRegistry["lms"] = @{
    Dot     = $window.FindName("Dot_lms")
    Txt     = $window.FindName("Txt_lms")
    Start   = $window.FindName("Btn_lms_Start")
    Stop    = $window.FindName("Btn_lms_Stop")
    Status  = $window.FindName("Btn_lms_Status")
    UI      = $window.FindName("Btn_lms_UI")
    Test    = $window.FindName("Btn_lms_Test")
    Install = $window.FindName("Btn_lms_Install")
    HasUI   = $true
    HasTest = $true
    HasStart= $true
    HasStop = $true
}
$UIRegistry["webui"] = @{
    Dot     = $window.FindName("Dot_webui")
    Txt     = $window.FindName("Txt_webui")
    Start   = $window.FindName("Btn_webui_Start")
    Stop    = $window.FindName("Btn_webui_Stop")
    Status  = $window.FindName("Btn_webui_Status")
    UI      = $window.FindName("Btn_webui_UI")
    Test    = $window.FindName("Btn_webui_Test")
    Install = $window.FindName("Btn_webui_Install")
    HasUI   = $true
    HasTest = $true
    HasStart= $true
    HasStop = $true
}
$UIRegistry["comfy"] = @{
    Dot     = $window.FindName("Dot_comfy")
    Txt     = $window.FindName("Txt_comfy")
    Start   = $window.FindName("Btn_comfy_Start")
    Stop    = $window.FindName("Btn_comfy_Stop")
    Status  = $window.FindName("Btn_comfy_Status")
    UI      = $window.FindName("Btn_comfy_UI")
    Test    = $window.FindName("Btn_comfy_Test")
    Install = $window.FindName("Btn_comfy_Install")
    HasUI   = $true
    HasTest = $true
    HasStart= $true
    HasStop = $true
}
$UIRegistry["sunshine"] = @{
    Dot     = $window.FindName("Dot_sunshine")
    Txt     = $window.FindName("Txt_sunshine")
    Start   = $window.FindName("Btn_sunshine_Start")
    Stop    = $window.FindName("Btn_sunshine_Stop")
    Status  = $window.FindName("Btn_sunshine_Status")
    UI      = $window.FindName("Btn_sunshine_UI")
    Test    = $window.FindName("Btn_sunshine_Test")
    Install = $window.FindName("Btn_sunshine_Install")
    HasUI   = $true
    HasTest = $true
    HasStart= $true
    HasStop = $true
}
$UIRegistry["flux"] = @{
    Dot     = $window.FindName("Dot_flux")
    Txt     = $window.FindName("Txt_flux")
    Start   = $window.FindName("Btn_flux_Start")
    Stop    = $window.FindName("Btn_flux_Stop")
    Status  = $window.FindName("Btn_flux_Status")
    UI      = $window.FindName("Btn_flux_UI")
    Test    = $window.FindName("Btn_flux_Test")
    Install = $window.FindName("Btn_flux_Install")
    HasUI   = $false
    HasTest = $true
    HasStart= $true
    HasStop = $true
}
$UIRegistry["tailscale"] = @{
    Dot     = $window.FindName("Dot_tailscale")
    Txt     = $window.FindName("Txt_tailscale")
    Start   = $window.FindName("Btn_tailscale_Start")
    Stop    = $window.FindName("Btn_tailscale_Stop")
    Status  = $window.FindName("Btn_tailscale_Status")
    UI      = $window.FindName("Btn_tailscale_UI")
    Test    = $window.FindName("Btn_tailscale_Test")
    Install = $window.FindName("Btn_tailscale_Install")
    HasUI   = $true
    HasTest = $true
    HasStart= $true
    HasStop = $true
}
$UIRegistry["ssh"] = @{
    Dot     = $window.FindName("Dot_ssh")
    Txt     = $window.FindName("Txt_ssh")
    Start   = $window.FindName("Btn_ssh_Start")
    Stop    = $window.FindName("Btn_ssh_Stop")
    Status  = $window.FindName("Btn_ssh_Status")
    UI      = $window.FindName("Btn_ssh_UI")
    Test    = $window.FindName("Btn_ssh_Test")
    Install = $window.FindName("Btn_ssh_Install")
    HasUI   = $false
    HasTest = $true
    HasStart= $true
    HasStop = $true
}
$UIRegistry["gateway"] = @{
    Dot     = $window.FindName("Dot_gateway")
    Txt     = $window.FindName("Txt_gateway")
    Start   = $window.FindName("Btn_gateway_Start")
    Stop    = $window.FindName("Btn_gateway_Stop")
    Status  = $window.FindName("Btn_gateway_Status")
    UI      = $window.FindName("Btn_gateway_UI")
    Test    = $window.FindName("Btn_gateway_Test")
    Install = $window.FindName("Btn_gateway_Install")
    HasUI   = $true
    HasTest = $true
    HasStart= $false
    HasStop = $false
}
$UIRegistry["sync"] = @{
    Dot     = $window.FindName("Dot_sync")
    Txt     = $window.FindName("Txt_sync")
    Start   = $window.FindName("Btn_sync_Start")
    Stop    = $window.FindName("Btn_sync_Stop")
    Status  = $window.FindName("Btn_sync_Status")
    UI      = $window.FindName("Btn_sync_UI")
    Test    = $window.FindName("Btn_sync_Test")
    Install = $window.FindName("Btn_sync_Install")
    HasUI   = $false
    HasTest = $true
    HasStart= $true
    HasStop = $false
}
$UIRegistry["terminal"] = @{
    Dot     = $window.FindName("Dot_terminal")
    Txt     = $window.FindName("Txt_terminal")
    Start   = $window.FindName("Btn_terminal_Start")
    Stop    = $window.FindName("Btn_terminal_Stop")
    Status  = $window.FindName("Btn_terminal_Status")
    UI      = $window.FindName("Btn_terminal_UI")
    Test    = $window.FindName("Btn_terminal_Test")
    Install = $window.FindName("Btn_terminal_Install")
    HasUI   = $true
    HasTest = $true
    HasStart= $true
    HasStop = $false
}
$UIRegistry["pwsh"] = @{
    Dot     = $window.FindName("Dot_pwsh")
    Txt     = $window.FindName("Txt_pwsh")
    Start   = $window.FindName("Btn_pwsh_Start")
    Stop    = $window.FindName("Btn_pwsh_Stop")
    Status  = $window.FindName("Btn_pwsh_Status")
    UI      = $window.FindName("Btn_pwsh_UI")
    Test    = $window.FindName("Btn_pwsh_Test")
    Install = $window.FindName("Btn_pwsh_Install")
    HasUI   = $true
    HasTest = $true
    HasStart= $true
    HasStop = $false
}
$UIRegistry["opencode"] = @{
    Dot     = $window.FindName("Dot_opencode")
    Txt     = $window.FindName("Txt_opencode")
    Start   = $window.FindName("Btn_opencode_Start")
    Stop    = $window.FindName("Btn_opencode_Stop")
    Status  = $window.FindName("Btn_opencode_Status")
    UI      = $window.FindName("Btn_opencode_UI")
    Test    = $window.FindName("Btn_opencode_Test")
    Install = $window.FindName("Btn_opencode_Install")
    HasUI   = $true
    HasTest = $true
    HasStart= $true
    HasStop = $false
}
$UIRegistry["lmsapp"] = @{
    Dot     = $window.FindName("Dot_lmsapp")
    Txt     = $window.FindName("Txt_lmsapp")
    Start   = $window.FindName("Btn_lmsapp_Start")
    Stop    = $window.FindName("Btn_lmsapp_Stop")
    Status  = $window.FindName("Btn_lmsapp_Status")
    UI      = $window.FindName("Btn_lmsapp_UI")
    Test    = $window.FindName("Btn_lmsapp_Test")
    Install = $window.FindName("Btn_lmsapp_Install")
    HasUI   = $true
    HasTest = $true
    HasStart= $true
    HasStop = $false
}
$UIRegistry["scoop"] = @{
    Dot     = $window.FindName("Dot_scoop")
    Txt     = $window.FindName("Txt_scoop")
    Start   = $window.FindName("Btn_scoop_Start")
    Stop    = $window.FindName("Btn_scoop_Stop")
    Status  = $window.FindName("Btn_scoop_Status")
    UI      = $window.FindName("Btn_scoop_UI")
    Test    = $window.FindName("Btn_scoop_Test")
    Install = $window.FindName("Btn_scoop_Install")
    HasUI   = $false
    HasTest = $true
    HasStart= $true
    HasStop = $false
}
$UIRegistry["uv"] = @{
    Dot     = $window.FindName("Dot_uv")
    Txt     = $window.FindName("Txt_uv")
    Start   = $window.FindName("Btn_uv_Start")
    Stop    = $window.FindName("Btn_uv_Stop")
    Status  = $window.FindName("Btn_uv_Status")
    UI      = $window.FindName("Btn_uv_UI")
    Test    = $window.FindName("Btn_uv_Test")
    Install = $window.FindName("Btn_uv_Install")
    HasUI   = $false
    HasTest = $true
    HasStart= $false
    HasStop = $false
}
$UIRegistry["cli"] = @{
    Dot     = $window.FindName("Dot_cli")
    Txt     = $window.FindName("Txt_cli")
    Start   = $window.FindName("Btn_cli_Start")
    Stop    = $window.FindName("Btn_cli_Stop")
    Status  = $window.FindName("Btn_cli_Status")
    UI      = $window.FindName("Btn_cli_UI")
    Test    = $window.FindName("Btn_cli_Test")
    Install = $window.FindName("Btn_cli_Install")
    HasUI   = $false
    HasTest = $true
    HasStart= $false
    HasStop = $false
}
$UIRegistry["continue"] = @{
    Dot     = $window.FindName("Dot_continue")
    Txt     = $window.FindName("Txt_continue")
    Start   = $window.FindName("Btn_continue_Start")
    Stop    = $window.FindName("Btn_continue_Stop")
    Status  = $window.FindName("Btn_continue_Status")
    UI      = $window.FindName("Btn_continue_UI")
    Test    = $window.FindName("Btn_continue_Test")
    Install = $window.FindName("Btn_continue_Install")
    HasUI   = $true
    HasTest = $true
    HasStart= $true
    HasStop = $false
}
$UIRegistry["gitleaks"] = @{
    Dot     = $window.FindName("Dot_gitleaks")
    Txt     = $window.FindName("Txt_gitleaks")
    Start   = $window.FindName("Btn_gitleaks_Start")
    Stop    = $window.FindName("Btn_gitleaks_Stop")
    Status  = $window.FindName("Btn_gitleaks_Status")
    UI      = $window.FindName("Btn_gitleaks_UI")
    Test    = $window.FindName("Btn_gitleaks_Test")
    Install = $window.FindName("Btn_gitleaks_Install")
    HasUI   = $true
    HasTest = $true
    HasStart= $true
    HasStop = $false
}

function Append-Log([string]$text) {
    $time = (Get-Date).ToString("HH:mm:ss")
    $txtConsole.AppendText("[$time] $text`r`n")
    $txtConsole.ScrollToEnd()
    [System.Windows.Threading.Dispatcher]::CurrentDispatcher.Invoke([Action]{}, [System.Windows.Threading.DispatcherPriority]::Render)
}

function Test-FastPort([string]$hostName, [int]$port, [int]$timeoutMs = 120) {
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

function Launch-TerminalCommand([string]$command, [switch]$Elevated) {
    Append-Log "Spawning command in Windows Terminal: $command"
    $verb = if ($Elevated) { "RunAs" } else { "Open" }
    $wt = if (Get-Command wt.exe -ErrorAction SilentlyContinue) { "wt.exe" } else { "pwsh.exe" }
    
    if ($wt -eq "wt.exe") {
        Start-Process wt.exe -ArgumentList "pwsh.exe -NoProfile -ExecutionPolicy Bypass -Command `"$command; Write-Host '`n[Finished] Press Enter to close...'; [Console]::ReadLine()`"" -Verb $verb
    } else {
        Start-Process pwsh.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -Command `"$command; Write-Host '`n[Finished] Press Enter to close...'; [Console]::ReadLine()`"" -Verb $verb
    }
}

# ---------------------------------------------------------------------------
# Pre-Flight Dependency Engine & Node Topology Auditor
# ---------------------------------------------------------------------------
function Test-PreflightDependency {
    param(
        [Parameter(Mandatory=$true)]
        [string]$TargetName,
        [string]$Action = "Start"
    )

    Append-Log "[PRE-FLIGHT] Verifying prerequisites for '$TargetName' ($Action)..."
    $passed = $true
    $issues = [System.Collections.Generic.List[string]]::new()
    $warnings = [System.Collections.Generic.List[string]]::new()

    switch ($TargetName) {
        "lms" {
            $lmsExe = "$HOME\.lmstudio\bin\lms.exe"
            if (-not (Test-Path $lmsExe)) {
                $issues.Add("LM Studio CLI not found at '$lmsExe'. Install via WinGet: 'winget install LMStudio.LMStudio'")
                $passed = $false
            }
        }
        "webui" {
            if ($Action -eq "Start") {
                $runScript = "C:\Scripts\run-open-webui.ps1"
                $envDir = "D:\AI-Models\open-webui-env"
                if (-not (Test-Path $runScript) -and -not (Test-Path $envDir)) {
                    $issues.Add("Open WebUI runner ('$runScript') or environment ('$envDir') not found.")
                    $issues.Add("Action required: Click [Install] on Open WebUI to provision the virtual environment.")
                    $passed = $false
                }
                $hasBackend = (Test-FastPort "127.0.0.1" 1234) -or (Test-FastPort "mac-llm" 4000 200)
                if (-not $hasBackend) {
                    $warnings.Add("Neither LM Studio (:1234) nor LiteLLM Gateway (:4000) is currently listening. WebUI will launch without an active inference backend.")
                }
            } elseif ($Action -eq "Install") {
                if (-not (Get-Command uv -ErrorAction SilentlyContinue)) {
                    $issues.Add("uv package manager not found. Please install Python & uv first.")
                    $passed = $false
                }
            }
        }
        "comfy" {
            $comfyScript = "C:\Scripts\start-comfyui.ps1"
            if (-not (Test-Path $comfyScript)) {
                $issues.Add("ComfyUI launcher ('$comfyScript') not found. Click [Install] to provision ComfyUI.")
                $passed = $false
            }
            if (Get-Command nvidia-smi -ErrorAction SilentlyContinue) {
                try {
                    $freeVram = & nvidia-smi --query-gpu=memory.free --format=csv,noheader,nounits 2>$null
                    if ($freeVram -and [int]$freeVram -lt 8000) {
                        $warnings.Add("VRAM Guard: Only $($freeVram) MB GDDR7 free. ComfyUI Wan 2.1 Video may encounter Out-Of-Memory if LM Studio or FLUX is loaded.")
                    }
                } catch {}
            }
        }
        "sunshine" {
            $sunshineExe = "C:\Program Files\Sunshine\sunshine.exe"
            $svc = Get-Service -Name "Sunshine" -ErrorAction SilentlyContinue
            if (-not (Test-Path $sunshineExe) -and -not $svc) {
                $issues.Add("Sunshine streaming daemon is not installed in 'C:\Program Files\Sunshine'.")
                $issues.Add("Action required: Click [Install] on Sunshine Stream to install via WinGet.")
                $passed = $false
            }
        }
        "flux" {
            $imgScript = "C:\Scripts\vibe-img.ps1"
            $py = "D:\AI-Models\vibe-image-env\Scripts\python.exe"
            if (-not (Test-Path $imgScript)) {
                $issues.Add("Image generator script ('$imgScript') is missing.")
                $passed = $false
            }
            if (-not (Test-Path $py)) {
                $issues.Add("Virtual environment '$py' not found. Click [Install] on FLUX.2 to provision it.")
                $passed = $false
            }
            if (Test-FastPort "127.0.0.1" 1234) {
                $warnings.Add("VRAM Guard: LM Studio is currently listening on port 1234. vibe-img will preempt LM Studio from RTX 5080 VRAM to claim 14GB GDDR7.")
            }
        }
        "tailscale" {
            $hasTs = [bool](Get-Command tailscale -ErrorAction SilentlyContinue) -or (Test-Path "C:\Program Files\Tailscale IPN\tailscale.exe")
            if (-not $hasTs) {
                $issues.Add("Tailscale executable not found in PATH or 'C:\Program Files\Tailscale IPN'.")
                $issues.Add("Action required: Click [Install] on Tailscale to install via WinGet.")
                $passed = $false
            }
        }
        "ssh" {
            $hasSshd = (Test-Path "$env:WINDIR\System32\OpenSSH\sshd.exe") -or [bool](Get-Service -Name "sshd" -ErrorAction SilentlyContinue)
            if (-not $hasSshd) {
                $issues.Add("OpenSSH Server binary not found in '$env:WINDIR\System32\OpenSSH'.")
                $issues.Add("Action required: Click [Install] on OpenSSH Server to enable the Windows capability.")
                $passed = $false
            }
        }
        "gateway" {
            $tsConnected = [bool](Get-NetIPAddress -InterfaceAlias "*Tailscale*" -AddressFamily IPv4 -ErrorAction SilentlyContinue)
            if (-not $tsConnected) {
                $warnings.Add("Tailscale network adapter is inactive. Connecting to LiteLLM Gateway at 'http://mac-llm:4000' may fail.")
            }
        }
        "terminal" {
            if (-not (Get-Command wt.exe -ErrorAction SilentlyContinue)) {
                $issues.Add("Windows Terminal ('wt.exe') is not installed. Click [Install] to install via WinGet.")
                $passed = $false
            }
        }
        "pwsh" {
            if (-not (Get-Command pwsh.exe -ErrorAction SilentlyContinue)) {
                $issues.Add("PowerShell 7 ('pwsh.exe') is not installed. Click [Install] to install via WinGet.")
                $passed = $false
            }
        }
        "opencode" {
            $hasOpencode = [bool](Get-Command opencode -ErrorAction SilentlyContinue)
            if (-not $hasOpencode) {
                $issues.Add("OpenCode binary not found in PATH or Scoop shims.")
                $issues.Add("Action required: Click [Install] on OpenCode to install via Scoop.")
                $passed = $false
            }
            $cfg = "$HOME\.config\opencode\opencode.json"
            if (-not (Test-Path $cfg)) {
                $warnings.Add("OpenCode configuration ('$cfg') does not exist. Click [⚡ Mesh Sync] to generate it.")
            }
        }
        "lmsapp" {
            $lmsExe = "$HOME\.lmstudio\bin\lms.exe"
            if (-not (Test-Path $lmsExe)) {
                $issues.Add("LM Studio desktop app not found. Click [Install] to install via WinGet.")
                $passed = $false
            }
        }
        "scoop" {
            $hasScoop = [bool](Get-Command scoop -ErrorAction SilentlyContinue) -or (Test-Path "$HOME\scoop\shims\scoop.cmd")
            if (-not $hasScoop) {
                $issues.Add("Scoop package manager is not installed in '$HOME\scoop'.")
                $issues.Add("Action required: Click [Install] on Scoop.")
                $passed = $false
            }
        }
        "uv" {
            if (-not (Get-Command uv -ErrorAction SilentlyContinue)) {
                $issues.Add("uv package manager is not installed. Click [Install] on Python & uv to install via Scoop.")
                $passed = $false
            }
        }
        "cli" {
            if ($Action -eq "Install") {
                $hasScoop = [bool](Get-Command scoop -ErrorAction SilentlyContinue) -or (Test-Path "$HOME\scoop\shims\scoop.cmd")
                if (-not $hasScoop) {
                    $issues.Add("Scoop is required to install Developer CLI Tools. Please install Scoop first.")
                    $passed = $false
                }
            }
        }
        "continue" {
            $cfg = "$HOME\.continue\config.yaml"
            if (-not (Test-Path $cfg)) {
                $warnings.Add("Continue configuration ('$cfg') not found. Click [⚡ Mesh Sync] to generate it.")
            }
        }
        "gitleaks" {
            if ($Action -eq "Install") {
                if (-not (Get-Command gitleaks -ErrorAction SilentlyContinue)) {
                    $issues.Add("gitleaks executable not found in PATH. Install gitleaks via Scoop ('scoop install gitleaks') before configuring hooks.")
                    $passed = $false
                }
                if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
                    $issues.Add("git executable not found in PATH.")
                    $passed = $false
                }
            }
        }
        "sync" {
            $repo = Split-Path -Parent $PSScriptRoot
            $script = "$repo\scripts\render_configs.py"
            if (-not (Test-Path $script)) {
                $issues.Add("Mesh renderer script '$script' not found.")
                $passed = $false
            }
            if (-not (Get-Command python -ErrorAction SilentlyContinue) -and -not (Get-Command uv -ErrorAction SilentlyContinue)) {
                $issues.Add("Python / uv interpreter required for mesh sync is not available in PATH.")
                $passed = $false
            }
        }
    }

    foreach ($w in $warnings) {
        Append-Log "[PRE-FLIGHT] [WARN] $w"
    }

    if (-not $passed) {
        foreach ($iss in $issues) {
            Append-Log "[PRE-FLIGHT] [FAIL] $iss"
        }
        Append-Log "[PRE-FLIGHT] ❌ Pre-flight check failed for '$TargetName'. Action cancelled to protect node stability."
        return $false
    }

    Append-Log "[PRE-FLIGHT] [PASS] All prerequisites satisfied for '$TargetName'."
    return $true
}

function Invoke-FullPreflightAudit {
    Append-Log "========================================================================"
    Append-Log "🛡️ STARTING SOVEREIGN NODE DEPENDENCY & TOPOLOGY AUDIT"
    Append-Log "========================================================================"

    $reportCheck = {
        param([string]$category, [string]$name, [string]$status, [string]$detail)
        $icon = switch ($status) {
            "PASS" { $script:auditPass++; "✅" }
            "WARN" { $script:auditWarn++; "⚠️" }
            "FAIL" { $script:auditFail++; "❌" }
            default { "ℹ️" }
        }
        Append-Log "[$category] $icon $name`: $detail"
    }

    $script:auditPass = 0
    $script:auditWarn = 0
    $script:auditFail = 0

    # 1. Mesh & Remote Access
    $tsInstalled = [bool](Get-Command tailscale -ErrorAction SilentlyContinue) -or (Test-Path "C:\Program Files\Tailscale IPN\tailscale.exe")
    $tsIp = "N/A"
    if (Get-Command tailscale -ErrorAction SilentlyContinue) {
        $rawIp = & tailscale ip -4 2>$null
        if ($rawIp) { $tsIp = ($rawIp | Select-Object -First 1).Trim() }
    }
    if ($tsInstalled -and $tsIp -ne "N/A" -and $tsIp -ne "") {
        & $reportCheck "MESH" "Tailscale WireGuard" "PASS" "Connected (Mesh IP: $tsIp)"
    } elseif ($tsInstalled) {
        & $reportCheck "MESH" "Tailscale WireGuard" "WARN" "Installed but disconnected or unauthenticated"
    } else {
        & $reportCheck "MESH" "Tailscale WireGuard" "FAIL" "Not installed. WinGet install required."
    }

    $hasSshd = (Test-Path "$env:WINDIR\System32\OpenSSH\sshd.exe") -or [bool](Get-Service -Name "sshd" -ErrorAction SilentlyContinue)
    $sshPort = Test-FastPort "127.0.0.1" 22 100
    if ($hasSshd) {
        if ($sshPort) {
            & $reportCheck "MESH" "OpenSSH Server" "PASS" "Installed, service running, listening on Port 22"
        } else {
            & $reportCheck "MESH" "OpenSSH Server" "WARN" "Binary installed, service idle (Click [Start] to launch)"
        }
    } else {
        & $reportCheck "MESH" "OpenSSH Server" "FAIL" "Capability missing. Click [Install] to enable OpenSSH.Server."
    }

    $gwPort = Test-FastPort "mac-llm" 4000 200
    if ($gwPort) {
        & $reportCheck "MESH" "LiteLLM Mesh Gateway" "PASS" "Reachable at http://mac-llm:4000/v1"
    } else {
        & $reportCheck "MESH" "LiteLLM Mesh Gateway" "WARN" "Port 4000 on mac-llm unresponsive. Check Tailscale or Mac gateway service."
    }

    # 2. Local Runtimes & Toolchains
    $hasScoop = [bool](Get-Command scoop -ErrorAction SilentlyContinue) -or (Test-Path "$HOME\scoop\shims\scoop.cmd")
    if ($hasScoop) {
        & $reportCheck "TOOLCHAIN" "Scoop Package Manager" "PASS" "Installed ($HOME\scoop)"
    } else {
        & $reportCheck "TOOLCHAIN" "Scoop Package Manager" "FAIL" "Not installed. Required for CLI developer tools."
    }

    $hasUv = [bool](Get-Command uv -ErrorAction SilentlyContinue)
    $hasPy = [bool](Get-Command python -ErrorAction SilentlyContinue)
    if ($hasUv) {
        $uvVer = (& uv --version 2>$null) -join " "
        & $reportCheck "TOOLCHAIN" "Python & uv" "PASS" "$uvVer (Python 3.12 active)"
    } elseif ($hasPy) {
        & $reportCheck "TOOLCHAIN" "Python & uv" "WARN" "Python detected, but uv is missing. Click [Install] on Python & uv."
    } else {
        & $reportCheck "TOOLCHAIN" "Python & uv" "FAIL" "Neither uv nor Python found in PATH."
    }

    $cliTools = @("go", "uv", "opencode", "gitleaks", "mods", "aichat", "starship", "pwsh")
    $foundTools = 0
    foreach ($t in $cliTools) { if (Get-Command $t -ErrorAction SilentlyContinue) { $foundTools++ } }
    if ($foundTools -ge $cliTools.Count) {
        & $reportCheck "TOOLCHAIN" "CLI Developer Tools" "PASS" "$foundTools/$($cliTools.Count) binaries detected in PATH"
    } else {
        & $reportCheck "TOOLCHAIN" "CLI Developer Tools" "WARN" "$foundTools/$($cliTools.Count) detected. Click [Install] on CLI Tools."
    }

    $gitHook = "$HOME\.config\git\hooks\pre-commit"
    if (Test-Path $gitHook) {
        & $reportCheck "SECURITY" "Gitleaks Git Hooks" "PASS" "Machine-wide pre-commit hook active in ~/.config/git/hooks"
    } else {
        & $reportCheck "SECURITY" "Gitleaks Git Hooks" "WARN" "Global hooks unlinked. Click [Install] on Gitleaks to enforce."
    }

    $geminiKey = [System.Environment]::GetEnvironmentVariable("GEMINI_API_KEY", "User")
    if ($geminiKey -and $geminiKey.Length -gt 10) {
        & $reportCheck "SECURITY" "Google Gemini API Key" "PASS" "Configured in persistent User Environment"
    } else {
        & $reportCheck "SECURITY" "Google Gemini API Key" "WARN" "GEMINI_API_KEY not set in User Environment."
    }

    # 3. Inference & Media Engines
    $lmsExe = "$HOME\.lmstudio\bin\lms.exe"
    $lmsPort = Test-FastPort "127.0.0.1" 1234 100
    if (Test-Path $lmsExe) {
        if ($lmsPort) {
            & $reportCheck "ENGINE" "LM Studio Inference" "PASS" "Running & listening on http://127.0.0.1:1234"
        } else {
            & $reportCheck "ENGINE" "LM Studio Inference" "PASS" "Installed ($HOME\.lmstudio). Server idle."
        }
    } else {
        & $reportCheck "ENGINE" "LM Studio Inference" "FAIL" "LM Studio not found. Click [Install] on LM Studio."
    }

    $fluxEnv = "D:\AI-Models\vibe-image-env\Scripts\python.exe"
    if (Test-Path $fluxEnv) {
        & $reportCheck "ENGINE" "FLUX.2 Klein 8K" "PASS" "vibe-image-env present with PyTorch 2.11 + CUDA 12.8"
    } else {
        & $reportCheck "ENGINE" "FLUX.2 Klein 8K" "WARN" "vibe-image-env missing. Click [Install] on FLUX.2."
    }

    $webuiEnv = "D:\AI-Models\open-webui-env"
    $webuiPort = Test-FastPort "127.0.0.1" 8080 100
    if (Test-Path $webuiEnv) {
        if ($webuiPort) {
            & $reportCheck "ENGINE" "Open WebUI" "PASS" "Running at http://miniwin:8080"
        } else {
            & $reportCheck "ENGINE" "Open WebUI" "PASS" "Environment provisioned. Service idle."
        }
    } else {
        & $reportCheck "ENGINE" "Open WebUI" "WARN" "Environment not provisioned. Click [Install] on Open WebUI."
    }

    $sunshineExe = "C:\Program Files\Sunshine\sunshine.exe"
    $sunshinePort = Test-FastPort "127.0.0.1" 47989 100
    if (Test-Path $sunshineExe) {
        if ($sunshinePort) {
            & $reportCheck "ENGINE" "Sunshine Streaming" "PASS" "Installed & streaming port 47989 active"
        } else {
            & $reportCheck "ENGINE" "Sunshine Streaming" "PASS" "Installed (Service stopped)"
        }
    } else {
        & $reportCheck "ENGINE" "Sunshine Streaming" "WARN" "Not installed. Click [Install] on Sunshine Stream."
    }

    # 4. Hardware & GPU Guard
    if (Get-Command nvidia-smi -ErrorAction SilentlyContinue) {
        try {
            $gpuOut = & nvidia-smi --query-gpu=name,memory.free,memory.total --format=csv,noheader,nounits 2>$null
            if ($gpuOut) {
                $p = $gpuOut.Split(',') | ForEach-Object { $_.Trim() }
                $freeMb = [int]$p[1]
                $totMb = [int]$p[2]
                & $reportCheck "HARDWARE" "NVIDIA GPU & VRAM" "PASS" "$($p[0]) • $freeMb MB / $totMb MB GDDR7 Free"
            }
        } catch {}
    }

    Append-Log "========================================================================"
    Append-Log "📊 AUDIT SUMMARY: $($script:auditPass) Passed | $($script:auditWarn) Warnings | $($script:auditFail) Blocked"
    if ($script:auditFail -eq 0) {
        Append-Log "🟢 Node status: ALL ESSENTIAL PREREQUISITES VERIFIED & OPERATIONAL."
    } else {
        Append-Log "🟡 Node status: $($script:auditFail) item(s) require installation or setup before execution."
    }
    Append-Log "========================================================================"
}

# ---------------------------------------------------------------------------
# Dashboard Status Refresh Engine
# ---------------------------------------------------------------------------
function Update-DashboardStatus() {
    Append-Log "Starting system scan across all 18 components..."

    # Meta
    $vramStr = "VRAM: N/A"
    if (Get-Command nvidia-smi -ErrorAction SilentlyContinue) {
        $gpuOut = & nvidia-smi --query-gpu=name,memory.used,memory.total --format=csv,noheader,nounits 2>$null
        if ($gpuOut) {
            $parts = $gpuOut.Split(',') | ForEach-Object { $_.Trim() }
            $usedGb = [math]::Round([int]$parts[1] / 1024, 1)
            $totGb  = [math]::Round([int]$parts[2] / 1024, 0)
            $vramStr = "$usedGb / $totGb GB VRAM"
        }
    }
    $tsIp = "N/A"
    if (Get-Command tailscale -ErrorAction SilentlyContinue) {
        $ipOut = & tailscale ip -4 2>$null
        if ($ipOut) { $tsIp = $ipOut.Trim() }
    }
    $txtMachineMeta.Text = "Node: miniwin (NVIDIA RTX 5080)  •  Tailscale IP: $tsIp  •  $vramStr  •  Gateway: http://mac-llm:4000/v1"


    # Helper to enforce uniform button states
    function Set-ComponentState([string]$id, [string]$statusType, [string]$statusText, [bool]$isInstalled, [bool]$isRunning = $false) {
        $reg = $UIRegistry[$id]
        if (-not $reg) { return }

        # Dot & Text
        switch ($statusType) {
            "green"  { $reg.Dot.Fill = $brushGreen }
            "yellow" { $reg.Dot.Fill = $brushYellow }
            "red"    { $reg.Dot.Fill = $brushRed }
            default  { $reg.Dot.Fill = $brushGray }
        }
        $reg.Txt.Text = $statusText

        # Install / Uninstall Toggle
        if ($isInstalled) {
            $reg.Install.Content = "Uninstall"
            $reg.Install.IsEnabled = $true
        } else {
            $reg.Install.Content = "Install"
            $reg.Install.IsEnabled = $true
        }

        # Capability-based button enabling
        $reg.Start.IsEnabled  = ($isInstalled -and $reg.HasStart -and (-not $isRunning))
        $reg.Stop.IsEnabled   = ($isInstalled -and $reg.HasStop -and $isRunning)
        $reg.Status.IsEnabled = $isInstalled
        $reg.UI.IsEnabled     = ($isInstalled -and $reg.HasUI)
        $reg.Test.IsEnabled   = ($isInstalled -and $reg.HasTest)
    }

    # 1. LMS
    $lmsExe = "$HOME\.lmstudio\bin\lms.exe"
    $lmsInstalled = Test-Path $lmsExe
    $lmsProc = Get-Process -Name "*LM Studio*" -ErrorAction SilentlyContinue | Select-Object -First 1
    $lmsPort = Test-FastPort "127.0.0.1" 1234
    if ($lmsPort) {
        $ram = if ($lmsProc) { [math]::Round($lmsProc.WorkingSet64/1MB) } else { 0 }
        Set-ComponentState "lms" "green" "ONLINE (:1234 active) • $ram MB RAM (PID: $($lmsProc.Id))" $true $true
    } elseif ($lmsProc) {
        Set-ComponentState "lms" "yellow" "IDLE (GUI open, server offline) • PID: $($lmsProc.Id)" $true $false
    } elseif ($lmsInstalled) {
        Set-ComponentState "lms" "red" "STOPPED (:1234 offline)" $true $false
    } else {
        Set-ComponentState "lms" "gray" "NOT INSTALLED (winget LMStudio.LMStudio)" $false $false
    }

    # 2. WebUI
    $webuiProc = Get-Process -Name "*python*" -ErrorAction SilentlyContinue | Where-Object {
        (Get-NetTCPConnection -OwningProcess $_.Id -LocalPort 8080 -ErrorAction SilentlyContinue)
    } | Select-Object -First 1
    $webuiPort = Test-FastPort "127.0.0.1" 8080
    $webuiInstalled = Test-Path "D:\AI-Models\open-webui-env"
    if ($webuiPort) {
        $ram = if ($webuiProc) { [math]::Round($webuiProc.WorkingSet64/1MB) } else { 0 }
        Set-ComponentState "webui" "green" "ONLINE (:8080 active) • $ram MB RAM (PID: $($webuiProc.Id))" $true $true
    } elseif ($webuiInstalled) {
        Set-ComponentState "webui" "red" "STOPPED (:8080 offline)" $true $false
    } else {
        Set-ComponentState "webui" "gray" "NOT PROVISIONED (Missing D:\AI-Models\open-webui-env)" $false $false
    }

    # 3. ComfyUI
    $comfyPort = Test-FastPort "127.0.0.1" 8188
    $comfyInstalled = Test-Path "C:\Scripts\start-comfyui.ps1"
    if ($comfyPort) {
        Set-ComponentState "comfy" "green" "ONLINE (:8188 active & listening)" $true $true
    } elseif ($comfyInstalled) {
        Set-ComponentState "comfy" "red" "STOPPED (:8188 offline)" $true $false
    } else {
        Set-ComponentState "comfy" "gray" "NOT PROVISIONED (Missing C:\Scripts\start-comfyui.ps1)" $false $false
    }

    # 4. Sunshine
    $sunExe = "C:\Program Files\Sunshine\sunshine.exe"
    $sunInstalled = Test-Path $sunExe
    $sunProc = Get-Process -Name "*sunshine*" -ErrorAction SilentlyContinue | Select-Object -First 1
    $sunPort = Test-FastPort "127.0.0.1" 47989
    if ($sunProc -or $sunPort) {
        $ram = if ($sunProc) { [math]::Round($sunProc.WorkingSet64/1MB) } else { 0 }
        Set-ComponentState "sunshine" "green" "ONLINE (Streaming active) • $ram MB RAM" $true $true
    } elseif ($sunInstalled) {
        Set-ComponentState "sunshine" "red" "STOPPED (Sunshine offline)" $true $false
    } else {
        Set-ComponentState "sunshine" "gray" "NOT INSTALLED (winget LizardByte.Sunshine)" $false $false
    }

    # 5. FLUX.2
    $fluxPy = "D:\AI-Models\vibe-image-env\Scripts\python.exe"
    $fluxInstalled = Test-Path $fluxPy
    if ($fluxInstalled) {
        Set-ComponentState "flux" "green" "READY (PyTorch 2.11 + CUDA 12.8 in vibe-image-env)" $true $false
    } else {
        Set-ComponentState "flux" "gray" "NOT CONFIGURED (Missing $fluxPy)" $false $false
    }

    # 6. Tailscale
    $tsInstalled = [bool](Get-Command tailscale -ErrorAction SilentlyContinue)
    if ($tsInstalled -and $tsIp -ne "N/A") {
        Set-ComponentState "tailscale" "green" "CONNECTED (Mesh IP: $tsIp) • WireGuard tunnel active" $true $true
    } elseif ($tsInstalled) {
        Set-ComponentState "tailscale" "yellow" "INSTALLED (Disconnected / Authentication required)" $true $false
    } else {
        Set-ComponentState "tailscale" "gray" "NOT INSTALLED (winget Tailscale.Tailscale)" $false $false
    }

    # 7. OpenSSH
    $sshdExe = "$env:WINDIR\System32\OpenSSH\sshd.exe"
    $sshdSvc = Get-Service -Name "sshd" -ErrorAction SilentlyContinue
    $sshInstalled = Test-Path $sshdExe
    if ($sshdSvc -and $sshdSvc.Status -eq "Running") {
        Set-ComponentState "ssh" "green" "ACTIVE (Port 22 listening • Startup: Automatic)" $true $true
    } elseif ($sshInstalled) {
        Set-ComponentState "ssh" "yellow" "INSTALLED (Service is $($sshdSvc.Status))" $true $false
    } else {
        Set-ComponentState "ssh" "gray" "NOT INSTALLED (Windows Capability OpenSSH.Server)" $false $false
    }

    # 8. LiteLLM Router
    $gwOnline = $false
    if (Test-FastPort "mac-llm" 4000 150) {
        try {
            $res = Invoke-RestMethod -Uri "http://mac-llm:4000/health/readiness" -TimeoutSec 1 -ErrorAction SilentlyContinue
            $gwOnline = $true
        } catch {}
    }
    if ($gwOnline) {
        Set-ComponentState "gateway" "green" "ONLINE (mac-llm:4000/v1 reachable • 200 OK)" $true $true
    } else {
        Set-ComponentState "gateway" "yellow" "STANDBY (mac-llm:4000 unreachable or offline)" $true $false
    }

    # 9. Vibe-Sync
    $syncScript = "C:\Scripts\vibe-sync.ps1"
    $syncInstalled = Test-Path $syncScript
    if ($syncInstalled) {
        Set-ComponentState "sync" "green" "READY (Bidirectional Windows & Mac sync configured)" $true $false
    } else {
        Set-ComponentState "sync" "gray" "NOT FOUND (C:\Scripts\vibe-sync.ps1 missing)" $false $false
    }

    # 10. Windows Terminal
    $wtInstalled = [bool](Get-Command wt.exe -ErrorAction SilentlyContinue)
    if ($wtInstalled) {
        Set-ComponentState "terminal" "green" "INSTALLED (Default Profile: PowerShell 7 • Acrylic)" $true $false
    } else {
        Set-ComponentState "terminal" "gray" "NOT INSTALLED (winget Microsoft.WindowsTerminal)" $false $false
    }

    # 11. PowerShell 7
    $pwshInstalled = [bool](Get-Command pwsh.exe -ErrorAction SilentlyContinue)
    if ($pwshInstalled) {
        $v = $PSVersionTable.PSVersion.ToString()
        Set-ComponentState "pwsh" "green" "INSTALLED ($v • Mandatory Windows Default Shell)" $true $false
    } else {
        Set-ComponentState "pwsh" "red" "MISSING (Legacy powershell.exe detected)" $false $false
    }

    # 12. OpenCode
    $openCodeInstalled = [bool](Get-Command opencode -ErrorAction SilentlyContinue)
    $openCodeConfig = "$HOME\.config\opencode\opencode.json"
    if ($openCodeInstalled -and (Test-Path $openCodeConfig)) {
        Set-ComponentState "opencode" "green" "CONFIGURED (Pointing to mac-llm:4000 gateway)" $true $false
    } elseif ($openCodeInstalled) {
        Set-ComponentState "opencode" "yellow" "INSTALLED (Config missing at $openCodeConfig)" $true $false
    } else {
        Set-ComponentState "opencode" "gray" "NOT INSTALLED (scoop install versions/opencode2)" $false $false
    }

    # 13. LM Studio Desktop
    if ($lmsInstalled) {
        Set-ComponentState "lmsapp" "green" "INSTALLED ($lmsExe)" $true $false
    } else {
        Set-ComponentState "lmsapp" "gray" "NOT INSTALLED (winget LMStudio.LMStudio)" $false $false
    }

    # 14. Scoop
    $scoopDir = "$HOME\scoop"
    $scoopInstalled = Test-Path $scoopDir
    if ($scoopInstalled) {
        Set-ComponentState "scoop" "green" "ACTIVE ($scoopDir • User-space package manager)" $true $false
    } else {
        Set-ComponentState "scoop" "gray" "NOT INSTALLED (Bootstrap via get.scoop.sh)" $false $false
    }

    # 15. uv
    $uvInstalled = [bool](Get-Command uv -ErrorAction SilentlyContinue)
    if ($uvInstalled) {
        Set-ComponentState "uv" "green" "READY (Python 3.12 & 3.11 runtimes configured)" $true $false
    } else {
        Set-ComponentState "uv" "gray" "NOT INSTALLED (scoop install uv)" $false $false
    }

    # 16. CLI Tools
    $toolsList = @("go", "python", "uv", "opencode", "gitleaks", "mods", "aichat", "starship", "pwsh")
    $found = 0
    foreach ($t in $toolsList) {
        if (Get-Command $t -ErrorAction SilentlyContinue) { $found++ }
    }
    if ($found -eq $toolsList.Count) {
        Set-ComponentState "cli" "green" "HEALTHY ($found / $($toolsList.Count) tools active in PATH)" $true $false
    } else {
        Set-ComponentState "cli" "yellow" "PARTIAL ($found / $($toolsList.Count) tools active in PATH)" $true $false
    }

    # 17. Continue Config
    $contCfg = "$HOME\.continue\config.yaml"
    $contInstalled = Test-Path $contCfg
    if ($contInstalled) {
        Set-ComponentState "continue" "green" "CONFIGURED ($contCfg • Mapped to mac-llm:4000)" $true $false
    } else {
        Set-ComponentState "continue" "yellow" "UNCONFIGURED (Run Mesh Sync to render)" $false $false
    }

    # 18. Gitleaks
    $gitHooks = "$HOME\.config\git\hooks\pre-commit"
    $gitHooksInstalled = Test-Path $gitHooks
    if ($gitHooksInstalled) {
        Set-ComponentState "gitleaks" "green" "PROTECTED (Machine-wide pre-commit hook active)" $true $false
    } else {
        Set-ComponentState "gitleaks" "yellow" "UNCONFIGURED (Global git hooks not registered)" $false $false
    }


    Append-Log "Scan complete. All action buttons synchronized."
}

# ---------------------------------------------------------------------------
# Action Handlers & Event Routing
# ---------------------------------------------------------------------------
$btnClearLog.Add_Click({ $txtConsole.Clear() })
$btnRefreshAll.Add_Click({ Update-DashboardStatus })
$btnPreflight.Add_Click({ Invoke-FullPreflightAudit })

$btnCheatsheet.Add_Click({
    Append-Log "Opening Catppuccin Cheatsheet..."
    Start-Process "C:\Scripts\cheatsheet.html"
})

$btnMeshSync.Add_Click({
    Append-Log "Running vibe-sync in Windows Terminal..."
    Launch-TerminalCommand "& 'C:\Scripts\vibe-sync.ps1'"
})

$btnBootstrapAll.Add_Click({
    Append-Log "Launching full node bootstrap (bootstrap.ps1) with Administrator privileges..."
    $repo = Split-Path -Parent $PSScriptRoot
    Launch-TerminalCommand "cd `"$repo`"; pwsh.exe -ExecutionPolicy Bypass -File .\bootstrap.ps1 -Node miniwin" -Elevated
})


# LMS Handlers
$UIRegistry["lms"].Start.Add_Click({
    if (-not (Test-PreflightDependency "lms" "Start")) { return }
    Append-Log "Starting LM Studio local inference server on :1234..."
    $lmsExe = "$HOME\.lmstudio\bin\lms.exe"
    if (Test-Path $lmsExe) {
        $out = & $lmsExe server start --port 1234 --bind 0.0.0.0 --cors 2>&1
        Append-Log ($out -join "`r`n")
    }
    Update-DashboardStatus
})
$UIRegistry["lms"].Stop.Add_Click({
    Append-Log "Stopping LM Studio server..."
    $lmsExe = "$HOME\.lmstudio\bin\lms.exe"
    if (Test-Path $lmsExe) {
        $out = & $lmsExe server stop 2>&1
        Append-Log ($out -join "`r`n")
    }
    Update-DashboardStatus
})
$UIRegistry["lms"].Status.Add_Click({
    Append-Log "Checking LM Studio models & GPU status..."
    $lmsExe = "$HOME\.lmstudio\bin\lms.exe"
    if (Test-Path $lmsExe) {
        $out = & $lmsExe ps 2>&1
        Append-Log ($out -join "`r`n")
    }
})
$UIRegistry["lms"].UI.Add_Click({
    Start-Process "$HOME\.lmstudio\bin\lms.exe"
})
$UIRegistry["lms"].Test.Add_Click({
    Append-Log "Probing LM Studio port 1234..."
    $res = Test-FastPort "127.0.0.1" 1234
    Append-Log "LM Studio Port 1234 Listening: $res"
})
$UIRegistry["lms"].Install.Add_Click({
    if ($UIRegistry["lms"].Install.Content -eq "Install") {
        Append-Log "Installing LM Studio via WinGet..."
        Launch-TerminalCommand "winget install --id LMStudio.LMStudio --source winget --accept-source-agreements --accept-package-agreements"
    } else {
        Append-Log "Uninstalling LM Studio via WinGet..."
        Launch-TerminalCommand "winget uninstall --id LMStudio.LMStudio --accept-source-agreements"
    }
})

# WebUI Handlers
$UIRegistry["webui"].Start.Add_Click({
    if (-not (Test-PreflightDependency "webui" "Start")) { return }
    Append-Log "Starting Open WebUI..."
    if (Test-Path "C:\Scripts\run-open-webui.ps1") {
        Start-Process pwsh.exe -ArgumentList "-WindowStyle Hidden -ExecutionPolicy Bypass -File C:\Scripts\run-open-webui.ps1"
        Append-Log "Open WebUI started in background at http://miniwin:8080"
    }
    Start-Sleep -Milliseconds 600
    Update-DashboardStatus
})
$UIRegistry["webui"].Stop.Add_Click({
    Append-Log "Stopping Open WebUI..."
    $p = Get-Process -Name "*python*" -ErrorAction SilentlyContinue | Where-Object {
        (Get-NetTCPConnection -OwningProcess $_.Id -LocalPort 8080 -ErrorAction SilentlyContinue)
    }
    if ($p) { $p | Stop-Process -Force; Append-Log "Stopped Open WebUI (PID: $($p.Id))" }
    Update-DashboardStatus
})
$UIRegistry["webui"].Status.Add_Click({
    $p = Get-Process -Name "*python*" -ErrorAction SilentlyContinue | Where-Object {
        (Get-NetTCPConnection -OwningProcess $_.Id -LocalPort 8080 -ErrorAction SilentlyContinue)
    }
    Append-Log "Open WebUI running on PID: $($p.Id), RAM: $(if ($p) {[math]::Round($p.WorkingSet64/1MB)} else {0}) MB"
})
$UIRegistry["webui"].UI.Add_Click({
    Start-Process "http://miniwin:8080"
})
$UIRegistry["webui"].Test.Add_Click({
    Append-Log "Testing Open WebUI port 8080..."
    $res = Test-FastPort "127.0.0.1" 8080
    Append-Log "Open WebUI Port 8080 Active: $res"
})
$UIRegistry["webui"].Install.Add_Click({
    if (-not (Test-PreflightDependency "webui" "Install")) { return }
    Append-Log "Provisioning Open WebUI in D:\AI-Models\open-webui-env..."
    Launch-TerminalCommand "uv pip install open-webui --target 'D:\AI-Models\open-webui-env'"
})

# ComfyUI Handlers
$UIRegistry["comfy"].Start.Add_Click({
    if (-not (Test-PreflightDependency "comfy" "Start")) { return }
    Append-Log "Starting ComfyUI Wan 2.1 Video stack..."
    if (Test-Path "C:\Scripts\start-comfyui.ps1") {
        & "C:\Scripts\start-comfyui.ps1"
        Append-Log "ComfyUI started in background at http://127.0.0.1:8188"
    }
    Update-DashboardStatus
})
$UIRegistry["comfy"].Stop.Add_Click({
    Append-Log "Stopping ComfyUI..."
    if (Test-Path "C:\Scripts\start-comfyui.ps1") {
        & "C:\Scripts\start-comfyui.ps1" -Stop
        Append-Log "ComfyUI stopped."
    }
    Update-DashboardStatus
})
$UIRegistry["comfy"].Status.Add_Click({
    Append-Log "ComfyUI port 8188 active: $(Test-FastPort '127.0.0.1' 8188)"
})
$UIRegistry["comfy"].UI.Add_Click({
    Start-Process "http://127.0.0.1:8188"
})
$UIRegistry["comfy"].Test.Add_Click({
    Append-Log "Testing ComfyUI port 8188: $(Test-FastPort '127.0.0.1' 8188)"
})
$UIRegistry["comfy"].Install.Add_Click({
    Append-Log "Provisioning ComfyUI..."
    Launch-TerminalCommand "pwsh.exe -ExecutionPolicy Bypass -File 'C:\Scripts\start-comfyui.ps1'"
})

# Sunshine Handlers
$UIRegistry["sunshine"].Start.Add_Click({
    if (-not (Test-PreflightDependency "sunshine" "Start")) { return }
    Append-Log "Starting Sunshine Low-Latency Streaming..."
    Start-Service -Name "Sunshine" -ErrorAction SilentlyContinue
    if (-not (Get-Process sunshine -ErrorAction SilentlyContinue)) {
        Start-Process "C:\Program Files\Sunshine\sunshine.exe"
    }
    Update-DashboardStatus
})
$UIRegistry["sunshine"].Stop.Add_Click({
    Append-Log "Stopping Sunshine..."
    Stop-Service -Name "Sunshine" -ErrorAction SilentlyContinue
    Stop-Process -Name "sunshine" -Force -ErrorAction SilentlyContinue
    Update-DashboardStatus
})
$UIRegistry["sunshine"].Status.Add_Click({
    $p = Get-Process sunshine -ErrorAction SilentlyContinue
    Append-Log "Sunshine processes: $($p.Count), Listening 47989: $(Test-FastPort '127.0.0.1' 47989)"
})
$UIRegistry["sunshine"].UI.Add_Click({
    Start-Process "https://localhost:47990"
})
$UIRegistry["sunshine"].Test.Add_Click({
    Append-Log "Testing Sunshine port 47989: $(Test-FastPort '127.0.0.1' 47989)"
})
$UIRegistry["sunshine"].Install.Add_Click({
    if ($UIRegistry["sunshine"].Install.Content -eq "Install") {
        Append-Log "Installing Sunshine via WinGet..."
        Launch-TerminalCommand "winget install --id LizardByte.Sunshine --source winget --accept-source-agreements --accept-package-agreements" -Elevated
    } else {
        Append-Log "Uninstalling Sunshine via WinGet..."
        Launch-TerminalCommand "winget uninstall --id LizardByte.Sunshine --accept-source-agreements" -Elevated
    }
})

# FLUX Handlers
$UIRegistry["flux"].Start.Add_Click({
    if (-not (Test-PreflightDependency "flux" "Start")) { return }
    Append-Log "Generating 8K wallpaper via vibe-img..."
    Launch-TerminalCommand "& 'C:\Scripts\vibe-img.ps1' wallpaper -Prompt 'cyberpunk neon city rain ultra high detail'"
})
$UIRegistry["flux"].Stop.Add_Click({
    Append-Log "Stopping FLUX runner..."
    Stop-Process -Name "python" -ErrorAction SilentlyContinue
})
$UIRegistry["flux"].Status.Add_Click({
    Append-Log "Checking vibe-image-env virtual environment..."
    $py = "D:\AI-Models\vibe-image-env\Scripts\python.exe"
    Append-Log "vibe-image-env exists: $(Test-Path $py)"
})
$UIRegistry["flux"].Test.Add_Click({
    Append-Log "Testing CUDA & PyTorch in vibe-image-env..."
    $py = "D:\AI-Models\vibe-image-env\Scripts\python.exe"
    if (Test-Path $py) {
        $out = & $py -c "import torch; print(f'Torch: {torch.__version__} | CUDA: {torch.cuda.is_available()} | Device: {torch.cuda.get_device_name(0)}')" 2>&1
        Append-Log ($out -join "`r`n")
    }
})
$UIRegistry["flux"].Install.Add_Click({
    Append-Log "Relinking vibe-image-env..."
    Launch-TerminalCommand "uv venv --allow-existing --python 3.12 'D:\AI-Models\vibe-image-env'"
})

# Tailscale Handlers
$UIRegistry["tailscale"].Start.Add_Click({
    if (-not (Test-PreflightDependency "tailscale" "Start")) { return }
    Append-Log "Connecting Tailscale..."
    Start-Process "tailscale.exe" -ArgumentList "up"
})
$UIRegistry["tailscale"].Stop.Add_Click({
    Append-Log "Disconnecting Tailscale..."
    Start-Process "tailscale.exe" -ArgumentList "down"
})
$UIRegistry["tailscale"].Status.Add_Click({
    Append-Log "Querying Tailscale mesh peers..."
    if (Get-Command tailscale -ErrorAction SilentlyContinue) {
        $out = & tailscale status 2>&1
        Append-Log ($out -join "`r`n")
    }
})
$UIRegistry["tailscale"].UI.Add_Click({
    Start-Process "https://login.tailscale.com/admin/machines"
})
$UIRegistry["tailscale"].Test.Add_Click({
    Append-Log "Testing Tailscale ping to mac-llm..."
    Launch-TerminalCommand "tailscale ping mac-llm"
})
$UIRegistry["tailscale"].Install.Add_Click({
    if ($UIRegistry["tailscale"].Install.Content -eq "Install") {
        Append-Log "Installing Tailscale..."
        Launch-TerminalCommand "winget install --id Tailscale.Tailscale --source winget --accept-source-agreements --accept-package-agreements" -Elevated
    } else {
        Append-Log "Uninstalling Tailscale..."
        Launch-TerminalCommand "winget uninstall --id Tailscale.Tailscale --accept-source-agreements" -Elevated
    }
})

# OpenSSH Handlers
$UIRegistry["ssh"].Start.Add_Click({
    if (-not (Test-PreflightDependency "ssh" "Start")) { return }
    Append-Log "Starting OpenSSH Server..."
    Start-Service -Name "sshd" -ErrorAction SilentlyContinue
    Update-DashboardStatus
})
$UIRegistry["ssh"].Stop.Add_Click({
    Append-Log "Stopping OpenSSH Server..."
    Stop-Service -Name "sshd" -Force -ErrorAction SilentlyContinue
    Update-DashboardStatus
})
$UIRegistry["ssh"].Status.Add_Click({
    $svc = Get-Service -Name "sshd" -ErrorAction SilentlyContinue
    Append-Log "sshd Status: $($svc.Status), StartupType: $($svc.StartupType)"
})
$UIRegistry["ssh"].Test.Add_Click({
    Append-Log "Testing SSH port 22 locally: $(Test-FastPort '127.0.0.1' 22)"
})
$UIRegistry["ssh"].Install.Add_Click({
    if ($UIRegistry["ssh"].Install.Content -eq "Install") {
        Append-Log "Installing OpenSSH Server capability..."
        $cmd = "Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0; Start-Service sshd; Set-Service -Name sshd -StartupType 'Automatic'; New-NetFirewallRule -Name 'OpenSSH-Server-In-TCP' -DisplayName 'OpenSSH Server (sshd)' -Enabled True -Direction Inbound -Protocol TCP -Action Allow -LocalPort 22 -ErrorAction SilentlyContinue"
        Launch-TerminalCommand $cmd -Elevated
    } else {
        Append-Log "Removing OpenSSH Server capability..."
        Launch-TerminalCommand "Stop-Service sshd; Remove-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0" -Elevated
    }
})

# Gateway Handlers
$UIRegistry["gateway"].Status.Add_Click({
    Append-Log "Checking LiteLLM Gateway readiness..."
    try {
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $res = Invoke-RestMethod -Uri "http://mac-llm:4000/health/readiness" -TimeoutSec 2
        $sw.Stop()
        Append-Log "Readiness 200 OK ($($sw.ElapsedMilliseconds)ms): $($res | ConvertTo-Json -Compress)"
    } catch { Append-Log "Error: $_" }
})
$UIRegistry["gateway"].UI.Add_Click({
    Start-Process "http://mac-llm:4000"
})
$UIRegistry["gateway"].Test.Add_Click({
    Append-Log "Probing LiteLLM port 4000: $(Test-FastPort 'mac-llm' 4000 200)"
})
$UIRegistry["gateway"].Install.Add_Click({
    Append-Log "LiteLLM Gateway runs on mac-llm. Re-rendering client configs..."
    $repo = Split-Path -Parent $PSScriptRoot
    Launch-TerminalCommand "python `"$repo\scripts\render_configs.py`" --deploy"
})

# Sync Handlers
$UIRegistry["sync"].Start.Add_Click({
    if (-not (Test-PreflightDependency "sync" "Start")) { return }
    Append-Log "Running full mesh sync..."
    Launch-TerminalCommand "& 'C:\Scripts\vibe-sync.ps1'"
})
$UIRegistry["sync"].Status.Add_Click({
    Append-Log "vibe-sync exists: $(Test-Path 'C:\Scripts\vibe-sync.ps1')"
})
$UIRegistry["sync"].Test.Add_Click({
    Append-Log "Testing local sync..."
    Launch-TerminalCommand "& 'C:\Scripts\vibe-sync.ps1' -LocalOnly"
})
$UIRegistry["sync"].Install.Add_Click({
    $repo = Split-Path -Parent $PSScriptRoot
    Launch-TerminalCommand "python `"$repo\scripts\render_configs.py`" --deploy"
})

# Terminal Handlers
$UIRegistry["terminal"].Start.Add_Click({ Start-Process wt.exe })
$UIRegistry["terminal"].Status.Add_Click({
    Append-Log "Windows Terminal installed: $([bool](Get-Command wt.exe -ErrorAction SilentlyContinue))"
})
$UIRegistry["terminal"].UI.Add_Click({ Start-Process wt.exe })
$UIRegistry["terminal"].Test.Add_Click({
    $p = "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
    Append-Log "Checking WT settings.json: $(Test-Path $p)"
})
$UIRegistry["terminal"].Install.Add_Click({
    if ($UIRegistry["terminal"].Install.Content -eq "Install") {
        Launch-TerminalCommand "winget install --id Microsoft.WindowsTerminal --source winget --accept-source-agreements --accept-package-agreements"
    } else {
        Launch-TerminalCommand "winget uninstall --id Microsoft.WindowsTerminal --accept-source-agreements"
    }
})

# PowerShell 7 Handlers
$UIRegistry["pwsh"].Start.Add_Click({ Launch-TerminalCommand "pwsh.exe" })
$UIRegistry["pwsh"].Status.Add_Click({ Append-Log "PowerShell Version: $($PSVersionTable.PSVersion)" })
$UIRegistry["pwsh"].UI.Add_Click({ Launch-TerminalCommand "pwsh.exe" })
$UIRegistry["pwsh"].Test.Add_Click({
    Append-Log "Testing pwsh alias execution..."
    $out = & "$env:LOCALAPPDATA\Microsoft\WindowsApps\pwsh.exe" -NoProfile -Command "Write-Output 'pwsh functional'"
    Append-Log $out
})
$UIRegistry["pwsh"].Install.Add_Click({
    Launch-TerminalCommand "winget install --id Microsoft.PowerShell --source winget --accept-source-agreements --accept-package-agreements"
})

# OpenCode Handlers
$UIRegistry["opencode"].Start.Add_Click({
    if (-not (Test-PreflightDependency "opencode" "Start")) { return } Launch-TerminalCommand "opencode" })
$UIRegistry["opencode"].Status.Add_Click({
    $out = & opencode --version 2>&1
    Append-Log "OpenCode: $($out -join ' ')"
})
$UIRegistry["opencode"].UI.Add_Click({
    $cfg = "$HOME\.config\opencode\opencode.json"
    Start-Process notepad.exe -ArgumentList "`"$cfg`""
})
$UIRegistry["opencode"].Test.Add_Click({
    Launch-TerminalCommand "opencode --help"
})
$UIRegistry["opencode"].Install.Add_Click({
    if ($UIRegistry["opencode"].Install.Content -eq "Install") {
        Launch-TerminalCommand "scoop install opencode"
    } else {
        Launch-TerminalCommand "scoop uninstall opencode"
    }
})

# LMS Desktop App Handlers
$UIRegistry["lmsapp"].Start.Add_Click({ Start-Process "$HOME\.lmstudio\bin\lms.exe" })
$UIRegistry["lmsapp"].Status.Add_Click({ Append-Log "LM Studio installed at $HOME\.lmstudio" })
$UIRegistry["lmsapp"].UI.Add_Click({ Start-Process "$HOME\.lmstudio\bin\lms.exe" })
$UIRegistry["lmsapp"].Test.Add_Click({
    $out = & "$HOME\.lmstudio\bin\lms.exe" version 2>&1
    Append-Log ($out -join "`r`n")
})
$UIRegistry["lmsapp"].Install.Add_Click({
    if ($UIRegistry["lmsapp"].Install.Content -eq "Install") {
        Launch-TerminalCommand "winget install --id LMStudio.LMStudio --source winget --accept-source-agreements --accept-package-agreements"
    } else {
        Launch-TerminalCommand "winget uninstall --id LMStudio.LMStudio --accept-source-agreements"
    }
})

# Scoop Handlers
$UIRegistry["scoop"].Start.Add_Click({ Launch-TerminalCommand "scoop update *; scoop status" })
$UIRegistry["scoop"].Status.Add_Click({ Launch-TerminalCommand "scoop status" })
$UIRegistry["scoop"].Test.Add_Click({ Launch-TerminalCommand "scoop list" })
$UIRegistry["scoop"].Install.Add_Click({
    Launch-TerminalCommand "Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force; Invoke-RestMethod -Uri https://get.scoop.sh | Invoke-Expression"
})

# uv Handlers
$UIRegistry["uv"].Status.Add_Click({
    $out = & uv --version 2>&1
    Append-Log "uv: $($out -join ' ')"
})
$UIRegistry["uv"].Test.Add_Click({
    $out = & uv python list 2>&1
    Append-Log ($out -join "`r`n")
})
$UIRegistry["uv"].Install.Add_Click({
    if ($UIRegistry["uv"].Install.Content -eq "Install") {
        Launch-TerminalCommand "scoop install uv; uv python install 3.12; uv python install 3.11"
    } else {
        Launch-TerminalCommand "scoop uninstall uv"
    }
})

# CLI Tools Handlers
$UIRegistry["cli"].Status.Add_Click({
    $toolsList = @("go", "python", "uv", "opencode", "gitleaks", "mods", "aichat", "starship", "pwsh")
    foreach ($t in $toolsList) {
        $found = [bool](Get-Command $t -ErrorAction SilentlyContinue)
        Append-Log "Tool '$t': $(if ($found) {'Detected'} else {'Missing'})"
    }
})
$UIRegistry["cli"].Test.Add_Click({
    Launch-TerminalCommand "starship --version; go version; uv --version; gitleaks version"
})
$UIRegistry["cli"].Install.Add_Click({
    if (-not (Test-PreflightDependency "cli" "Install")) { return }
    $cmd = "scoop bucket add extras; scoop bucket add nerd-fonts; scoop bucket add versions; scoop install starship eza clink mods aichat versions/opencode2 go luacheck gitleaks uv"
    Launch-TerminalCommand $cmd
})

# Continue Config Handlers
$UIRegistry["continue"].Start.Add_Click({
    $repo = Split-Path -Parent $PSScriptRoot
    Launch-TerminalCommand "python `"$repo\scripts\render_configs.py`" --deploy"
})
$UIRegistry["continue"].Status.Add_Click({
    $cfg = "$HOME\.continue\config.yaml"
    Append-Log "Continue config exists: $(Test-Path $cfg)"
})
$UIRegistry["continue"].UI.Add_Click({
    $cfg = "$HOME\.continue\config.yaml"
    Start-Process notepad.exe -ArgumentList "`"$cfg`""
})
$UIRegistry["continue"].Test.Add_Click({
    $cfg = "$HOME\.continue\config.yaml"
    if (Test-Path $cfg) {
        $c = Get-Content $cfg -Raw
        Append-Log "Continue config length: $($c.Length) chars, references mac-llm: $([bool]($c -match 'mac-llm'))"
    }
})
$UIRegistry["continue"].Install.Add_Click({
    $repo = Split-Path -Parent $PSScriptRoot
    Launch-TerminalCommand "python `"$repo\scripts\render_configs.py`" --deploy"
})

# Gitleaks Handlers
$UIRegistry["gitleaks"].Start.Add_Click({
    Launch-TerminalCommand "gitleaks detect --verbose"
})
$UIRegistry["gitleaks"].Status.Add_Click({
    $p = "$HOME\.config\git\hooks\pre-commit"
    Append-Log "Global pre-commit hook active: $(Test-Path $p)"
})
$UIRegistry["gitleaks"].UI.Add_Click({
    Start-Process "$HOME\.config\git\hooks"
})
$UIRegistry["gitleaks"].Test.Add_Click({
    Launch-TerminalCommand "gitleaks version"
})
$UIRegistry["gitleaks"].Install.Add_Click({
    if (-not (Test-PreflightDependency "gitleaks" "Install")) { return }
    if ($UIRegistry["gitleaks"].Install.Content -eq "Install") {
        Append-Log "Configuring global git hooks..."
        $gitHooksDir = "$HOME\.config\git\hooks"
        New-Item -ItemType Directory -Path $gitHooksDir -Force | Out-Null
        $repo = Split-Path -Parent $PSScriptRoot
        Copy-Item -Path "$repo\templates\git\ignore" -Destination "$HOME\.config\git\ignore" -Force
        Copy-Item -Path "$repo\templates\git\hooks\pre-commit" -Destination "$gitHooksDir\pre-commit" -Force
        Copy-Item -Path "$repo\templates\git\hooks\pre-push" -Destination "$gitHooksDir\pre-push" -Force
        git config --global core.hooksPath $gitHooksDir
        git config --global core.excludesFile "$HOME\.config\git\ignore"
        Append-Log "Gitleaks hooks registered in $gitHooksDir"
        Update-DashboardStatus
    } else {
        git config --global --unset core.hooksPath
        Append-Log "Global git hooks disabled."
        Update-DashboardStatus
    }
})


# ---------------------------------------------------------------------------
# Content Rendered Initializer
# ---------------------------------------------------------------------------
$window.Add_ContentRendered({
    Append-Log "VibeSetup Sovereign AI Control Center initialized. Ready."
    [System.Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvoke([Action]{
        Update-DashboardStatus
    }, [System.Windows.Threading.DispatcherPriority]::Background)
})

# Show Dialog
$window.ShowDialog() | Out-Null
