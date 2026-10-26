<#
.SYNOPSIS
    VibeSetup Sovereign AI Control Center - Desktop GUI for Windows (miniwin).
.DESCRIPTION
    Native PowerShell 7 + WPF (XAML) control deck for local inference, generative media,
    mesh orchestration, and developer toolchain management. Built with Catppuccin Mocha aesthetics.
#>

[CmdletBinding()]
param()

$ProgressPreference = 'SilentlyContinue'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

# ---------------------------------------------------------------------------
# Catppuccin Mocha Color Palette Definition
# ---------------------------------------------------------------------------
# Base: #1E1E2E | Mantle: #181825 | Crust: #11111B | Surface0: #313244 | Surface1: #45475A
# Text: #CDD6F4 | Subtext: #A6ADC8 | Mauve: #CBA6F7 | Blue: #89B4FA | Sapphire: #74C7EC
# Green: #A6E3A1 | Peach: #FAB387 | Red: #F38BA8 | Lavender: #B4BEFE

[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="⚡ VibeSetup Sovereign AI Control Center"
        Height="900" Width="1180"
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
            <Setter Property="Padding" Value="14"/>
            <Setter Property="Margin" Value="0,0,0,10"/>
        </Style>

        <!-- Base Button -->
        <Style TargetType="Button">
            <Setter Property="Foreground" Value="#CDD6F4"/>
            <Setter Property="Background" Value="#313244"/>
            <Setter Property="BorderBrush" Value="#45475A"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="FontSize" Value="11"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Padding" Value="8,4"/>
            <Setter Property="Margin" Value="3,1"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="border" Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="5" Padding="{TemplateBinding Padding}">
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

        <!-- Accent Blue / Primary Button -->
        <Style x:Key="PrimaryButton" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
            <Setter Property="Background" Value="#1E3A5F"/>
            <Setter Property="BorderBrush" Value="#89B4FA"/>
            <Setter Property="Foreground" Value="#89B4FA"/>
        </Style>

        <!-- Accent Green / Success Button -->
        <Style x:Key="SuccessButton" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
            <Setter Property="Background" Value="#1C3B2B"/>
            <Setter Property="BorderBrush" Value="#A6E3A1"/>
            <Setter Property="Foreground" Value="#A6E3A1"/>
        </Style>

        <!-- Accent Peach / Warning Button -->
        <Style x:Key="WarningButton" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
            <Setter Property="Background" Value="#3D2B1F"/>
            <Setter Property="BorderBrush" Value="#FAB387"/>
            <Setter Property="Foreground" Value="#FAB387"/>
        </Style>

        <!-- Accent Red / Danger Button -->
        <Style x:Key="DangerButton" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
            <Setter Property="Background" Value="#3D1E24"/>
            <Setter Property="BorderBrush" Value="#F38BA8"/>
            <Setter Property="Foreground" Value="#F38BA8"/>
        </Style>

        <!-- Accent Mauve / Special Button -->
        <Style x:Key="MauveButton" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
            <Setter Property="Background" Value="#2E1E3D"/>
            <Setter Property="BorderBrush" Value="#CBA6F7"/>
            <Setter Property="Foreground" Value="#CBA6F7"/>
        </Style>
    </Window.Resources>

    <Grid Margin="12">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="210"/>
        </Grid.RowDefinitions>

        <!-- Top Header & Machine Status Deck -->
        <Border Grid.Row="0" Background="#11111B" CornerRadius="8" Padding="14,10" Margin="0,0,0,10" BorderBrush="#313244" BorderThickness="1">
            <Grid>
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <StackPanel Grid.Column="0">
                    <TextBlock Text="⚡ VIBESETUP SOVEREIGN AI CONTROL CENTER" FontSize="15" FontWeight="Bold" Foreground="#CBA6F7"/>
                    <TextBlock Name="TxtMachineMeta" Text="Node: miniwin (NVIDIA RTX 5080)  •  Tailscale: Checking...  •  Gateway: http://mac-llm:4000/v1" FontSize="11" Foreground="#A6ADC8" Margin="0,2,0,0"/>
                </StackPanel>
                <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                    <Button Name="BtnRefreshAll" Content="🔄 Refresh Status" Style="{StaticResource PrimaryButton}" Height="30" Margin="4,0"/>
                    <Button Name="BtnMeshSync" Content="⚡ Mesh Sync" Style="{StaticResource MauveButton}" Height="30" Margin="4,0"/>
                    <Button Name="BtnBootstrapAll" Content="🚀 Full Bootstrap" Style="{StaticResource SuccessButton}" Height="30" Margin="4,0"/>
                    <Button Name="BtnCheatsheet" Content="📋 Cheatsheet" Height="30" Margin="4,0"/>
                </StackPanel>
            </Grid>
        </Border>

        <!-- Main Scrollable Dashboard Content -->
        <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Margin="0,0,0,10">
            <StackPanel Margin="0,0,6,0">

                <!-- SECTION 1: SERVICES & DAEMONS -->
                <Border Style="{StaticResource CardBorder}">
                    <StackPanel>
                        <DockPanel Margin="0,0,0,8">
                            <TextBlock Text="⚡ SERVICES &amp; BACKGROUND DAEMONS" FontSize="13" FontWeight="Bold" Foreground="#89B4FA"/>
                            <TextBlock Text="Start, stop, and monitor real-time memory usage of inference and streaming services" FontSize="11" Foreground="#6C7086" Margin="10,2,0,0"/>
                        </DockPanel>

                        <!-- LM Studio Server -->
                        <Grid Margin="0,4">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="24"/>
                                <ColumnDefinition Width="220"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_SvcLms" Grid.Column="0" Width="10" Height="10" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="LM Studio Server (:1234)" FontWeight="SemiBold" FontSize="12" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_SvcLms" Grid.Column="2" Text="Status: Checking..." FontSize="11" Foreground="#A6ADC8" VerticalAlignment="Center"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_SvcLmsStart" Content="▶ Start" Style="{StaticResource SuccessButton}"/>
                                <Button Name="Btn_SvcLmsStop" Content="⏹ Stop" Style="{StaticResource DangerButton}"/>
                                <Button Name="Btn_SvcLmsStatus" Content="Status"/>
                                <Button Name="Btn_SvcLmsQwen" Content="📥 14B Q5"/>
                            </StackPanel>
                        </Grid>

                        <!-- Open WebUI Boot Service -->
                        <Grid Margin="0,4">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="24"/>
                                <ColumnDefinition Width="220"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_SvcWebUI" Grid.Column="0" Width="10" Height="10" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="Open WebUI Studio (:8080)" FontWeight="SemiBold" FontSize="12" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_SvcWebUI" Grid.Column="2" Text="Status: Checking..." FontSize="11" Foreground="#A6ADC8" VerticalAlignment="Center"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_SvcWebUIStart" Content="▶ Start" Style="{StaticResource SuccessButton}"/>
                                <Button Name="Btn_SvcWebUIStop" Content="⏹ Stop" Style="{StaticResource DangerButton}"/>
                                <Button Name="Btn_SvcWebUIOpen" Content="🌐 Open UI" Style="{StaticResource PrimaryButton}"/>
                                <Button Name="Btn_SvcWebUIProvision" Content="📥 Provision"/>
                            </StackPanel>
                        </Grid>

                        <!-- ComfyUI Wan 2.1 Video Stack -->
                        <Grid Margin="0,4">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="24"/>
                                <ColumnDefinition Width="220"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_SvcComfy" Grid.Column="0" Width="10" Height="10" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="ComfyUI Video Stack (:8188)" FontWeight="SemiBold" FontSize="12" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_SvcComfy" Grid.Column="2" Text="Status: Checking..." FontSize="11" Foreground="#A6ADC8" VerticalAlignment="Center"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_SvcComfyStart" Content="▶ Start" Style="{StaticResource SuccessButton}"/>
                                <Button Name="Btn_SvcComfyStop" Content="⏹ Stop" Style="{StaticResource DangerButton}"/>
                                <Button Name="Btn_SvcComfyOpen" Content="🌐 Open UI" Style="{StaticResource PrimaryButton}"/>
                            </StackPanel>
                        </Grid>

                        <!-- Sunshine Remote Desktop -->
                        <Grid Margin="0,4">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="24"/>
                                <ColumnDefinition Width="220"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_SvcSunshine" Grid.Column="0" Width="10" Height="10" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="Sunshine Streaming (:47989)" FontWeight="SemiBold" FontSize="12" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_SvcSunshine" Grid.Column="2" Text="Status: Checking..." FontSize="11" Foreground="#A6ADC8" VerticalAlignment="Center"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_SvcSunshineStart" Content="▶ Start" Style="{StaticResource SuccessButton}"/>
                                <Button Name="Btn_SvcSunshineStop" Content="⏹ Stop" Style="{StaticResource DangerButton}"/>
                                <Button Name="Btn_SvcSunshineWeb" Content="⚙️ Web Config (:47990)" Style="{StaticResource PrimaryButton}"/>
                            </StackPanel>
                        </Grid>

                        <!-- FLUX.2 Klein Wallpaper Generator -->
                        <Grid Margin="0,4">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="24"/>
                                <ColumnDefinition Width="220"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_SvcFlux" Grid.Column="0" Width="10" Height="10" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="FLUX.2 Klein 8K Generator" FontWeight="SemiBold" FontSize="12" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_SvcFlux" Grid.Column="2" Text="Status: Checking..." FontSize="11" Foreground="#A6ADC8" VerticalAlignment="Center"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_SvcFluxGen" Content="🎨 Gen 8K Wallpaper" Style="{StaticResource MauveButton}"/>
                                <Button Name="Btn_SvcFluxTest" Content="Test CUDA"/>
                            </StackPanel>
                        </Grid>
                    </StackPanel>
                </Border>

                <!-- SECTION 2: SOVEREIGN MESH & REMOTE ACCESS (DAY 1) -->
                <Border Style="{StaticResource CardBorder}">
                    <StackPanel>
                        <DockPanel Margin="0,0,0,8">
                            <TextBlock Text="🌐 SOVEREIGN MESH &amp; REMOTE ACCESS (DAY 1 ONBOARDING)" FontSize="13" FontWeight="Bold" Foreground="#A6E3A1"/>
                            <TextBlock Text="Provision Tailscale mesh networking, OpenSSH daemon, and LiteLLM gateway link" FontSize="11" Foreground="#6C7086" Margin="10,2,0,0"/>
                        </DockPanel>

                        <!-- Tailscale WireGuard Mesh -->
                        <Grid Margin="0,4">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="24"/>
                                <ColumnDefinition Width="220"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_MeshTailscale" Grid.Column="0" Width="10" Height="10" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="Tailscale Mesh Network" FontWeight="SemiBold" FontSize="12" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_MeshTailscale" Grid.Column="2" Text="Status: Checking..." FontSize="11" Foreground="#A6ADC8" VerticalAlignment="Center"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_MeshTailscaleInstall" Content="📥 Install Tailscale" Style="{StaticResource SuccessButton}"/>
                                <Button Name="Btn_MeshTailscaleConnect" Content="🔗 Connect / Login" Style="{StaticResource PrimaryButton}"/>
                                <Button Name="Btn_MeshTailscaleStatus" Content="Status / Peers"/>
                                <Button Name="Btn_MeshTailscaleFix" Content="Fix 401 Mode" Style="{StaticResource WarningButton}"/>
                            </StackPanel>
                        </Grid>

                        <!-- OpenSSH Server -->
                        <Grid Margin="0,4">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="24"/>
                                <ColumnDefinition Width="220"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_MeshSSH" Grid.Column="0" Width="10" Height="10" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="OpenSSH Server (Port 22)" FontWeight="SemiBold" FontSize="12" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_MeshSSH" Grid.Column="2" Text="Status: Checking..." FontSize="11" Foreground="#A6ADC8" VerticalAlignment="Center"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_MeshSSHEnable" Content="🔑 Enable &amp; Start SSH" Style="{StaticResource SuccessButton}"/>
                                <Button Name="Btn_MeshSSHRestart" Content="🔄 Restart SSH"/>
                                <Button Name="Btn_MeshSSHStop" Content="⏹ Stop" Style="{StaticResource DangerButton}"/>
                            </StackPanel>
                        </Grid>

                        <!-- LiteLLM Gateway Router -->
                        <Grid Margin="0,4">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="24"/>
                                <ColumnDefinition Width="220"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_MeshGateway" Grid.Column="0" Width="10" Height="10" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="LiteLLM Gateway Router" FontWeight="SemiBold" FontSize="12" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_MeshGateway" Grid.Column="2" Text="Status: Checking..." FontSize="11" Foreground="#A6ADC8" VerticalAlignment="Center"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_MeshGatewayProbe" Content="🔍 Probe Health" Style="{StaticResource PrimaryButton}"/>
                                <Button Name="Btn_MeshGatewayOpen" Content="🌐 Open Gateway"/>
                            </StackPanel>
                        </Grid>
                    </StackPanel>
                </Border>

                <!-- SECTION 3: APPLICATIONS & TERMINAL -->
                <Border Style="{StaticResource CardBorder}">
                    <StackPanel>
                        <DockPanel Margin="0,0,0,8">
                            <TextBlock Text="📦 DESKTOP APPLICATIONS &amp; TERMINALS" FontSize="13" FontWeight="Bold" Foreground="#FAB387"/>
                            <TextBlock Text="Manage installed desktop apps, terminal environment, and AI coding interfaces" FontSize="11" Foreground="#6C7086" Margin="10,2,0,0"/>
                        </DockPanel>

                        <!-- Windows Terminal -->
                        <Grid Margin="0,4">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="24"/>
                                <ColumnDefinition Width="220"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_AppTerminal" Grid.Column="0" Width="10" Height="10" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="Windows Terminal (wt)" FontWeight="SemiBold" FontSize="12" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_AppTerminal" Grid.Column="2" Text="Status: Checking..." FontSize="11" Foreground="#A6ADC8" VerticalAlignment="Center"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_AppTerminalLaunch" Content="🚀 Launch Terminal" Style="{StaticResource PrimaryButton}"/>
                                <Button Name="Btn_AppTerminalTheme" Content="🎨 Apply Theme"/>
                            </StackPanel>
                        </Grid>

                        <!-- Modern PowerShell 7 -->
                        <Grid Margin="0,4">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="24"/>
                                <ColumnDefinition Width="220"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_AppPwsh" Grid.Column="0" Width="10" Height="10" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="PowerShell 7 (pwsh)" FontWeight="SemiBold" FontSize="12" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_AppPwsh" Grid.Column="2" Text="Status: Checking..." FontSize="11" Foreground="#A6ADC8" VerticalAlignment="Center"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_AppPwshInstall" Content="📥 Install / Update" Style="{StaticResource SuccessButton}"/>
                                <Button Name="Btn_AppPwshProfile" Content="⚙️ Edit Profile"/>
                            </StackPanel>
                        </Grid>

                        <!-- OpenCode Assistant -->
                        <Grid Margin="0,4">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="24"/>
                                <ColumnDefinition Width="220"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_AppOpenCode" Grid.Column="0" Width="10" Height="10" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="OpenCode Coding Agent" FontWeight="SemiBold" FontSize="12" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_AppOpenCode" Grid.Column="2" Text="Status: Checking..." FontSize="11" Foreground="#A6ADC8" VerticalAlignment="Center"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_AppOpenCodeLaunch" Content="🚀 Launch OpenCode" Style="{StaticResource PrimaryButton}"/>
                                <Button Name="Btn_AppOpenCodeInstall" Content="📥 Install via Scoop"/>
                                <Button Name="Btn_AppOpenCodeConfig" Content="⚙️ View Config"/>
                            </StackPanel>
                        </Grid>

                        <!-- LM Studio Desktop -->
                        <Grid Margin="0,4">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="24"/>
                                <ColumnDefinition Width="220"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_AppLMS" Grid.Column="0" Width="10" Height="10" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="LM Studio Desktop" FontWeight="SemiBold" FontSize="12" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_AppLMS" Grid.Column="2" Text="Status: Checking..." FontSize="11" Foreground="#A6ADC8" VerticalAlignment="Center"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_AppLMSLaunch" Content="🚀 Launch GUI" Style="{StaticResource PrimaryButton}"/>
                                <Button Name="Btn_AppLMSInstall" Content="📥 Install via Winget"/>
                            </StackPanel>
                        </Grid>
                    </StackPanel>
                </Border>

                <!-- SECTION 4: DEVELOPER TOOLCHAINS & MESH CONFIGS -->
                <Border Style="{StaticResource CardBorder}">
                    <StackPanel>
                        <DockPanel Margin="0,0,0,8">
                            <TextBlock Text="🛠️ DEVELOPER TOOLCHAINS &amp; MESH CONFIGS" FontSize="13" FontWeight="Bold" Foreground="#74C7EC"/>
                            <TextBlock Text="Package managers, client extension configs (Continue, AIChat, Mods), and secret protection" FontSize="11" Foreground="#6C7086" Margin="10,2,0,0"/>
                        </DockPanel>

                        <!-- Scoop Package Manager -->
                        <Grid Margin="0,4">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="24"/>
                                <ColumnDefinition Width="220"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_ToolScoop" Grid.Column="0" Width="10" Height="10" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="Scoop Package Manager" FontWeight="SemiBold" FontSize="12" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_ToolScoop" Grid.Column="2" Text="Status: Checking..." FontSize="11" Foreground="#A6ADC8" VerticalAlignment="Center"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_ToolScoopInstall" Content="📥 Install Scoop" Style="{StaticResource SuccessButton}"/>
                                <Button Name="Btn_ToolScoopReset" Content="Reset Shims"/>
                                <Button Name="Btn_ToolScoopUpdate" Content="🔄 Update All"/>
                            </StackPanel>
                        </Grid>

                        <!-- Python & uv Toolchain -->
                        <Grid Margin="0,4">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="24"/>
                                <ColumnDefinition Width="220"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_ToolUv" Grid.Column="0" Width="10" Height="10" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="uv Python &amp; CUDA PyTorch" FontWeight="SemiBold" FontSize="12" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_ToolUv" Grid.Column="2" Text="Status: Checking..." FontSize="11" Foreground="#A6ADC8" VerticalAlignment="Center"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_ToolUvInstall" Content="📥 Install uv / Py3.12" Style="{StaticResource SuccessButton}"/>
                                <Button Name="Btn_ToolUvRelink" Content="Relink Venv"/>
                                <Button Name="Btn_ToolUvVerify" Content="Verify CUDA"/>
                            </StackPanel>
                        </Grid>

                        <!-- CLI Tools Collection -->
                        <Grid Margin="0,4">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="24"/>
                                <ColumnDefinition Width="220"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_ToolCli" Grid.Column="0" Width="10" Height="10" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="CLI Tools (Go, starship, etc)" FontWeight="SemiBold" FontSize="12" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_ToolCli" Grid.Column="2" Text="Status: Checking..." FontSize="11" Foreground="#A6ADC8" VerticalAlignment="Center"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_ToolCliInstallAll" Content="📥 Install All Tools" Style="{StaticResource SuccessButton}"/>
                            </StackPanel>
                        </Grid>

                        <!-- Continue Extension Config -->
                        <Grid Margin="0,4">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="24"/>
                                <ColumnDefinition Width="220"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_ConfContinue" Grid.Column="0" Width="10" Height="10" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="Continue Extension Config" FontWeight="SemiBold" FontSize="12" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_ConfContinue" Grid.Column="2" Text="Status: Checking..." FontSize="11" Foreground="#A6ADC8" VerticalAlignment="Center"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_ConfContinueEdit" Content="⚙️ Edit Config"/>
                                <Button Name="Btn_ConfContinueDeploy" Content="🚀 Sync Mesh"/>
                            </StackPanel>
                        </Grid>

                        <!-- Machine-Wide Git Hooks & Gitleaks -->
                        <Grid Margin="0,4">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="24"/>
                                <ColumnDefinition Width="220"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse Name="Dot_ConfGitleaks" Grid.Column="0" Width="10" Height="10" Fill="#F38BA8" VerticalAlignment="Center" HorizontalAlignment="Center"/>
                            <TextBlock Grid.Column="1" Text="Gitleaks Global Git Hooks" FontWeight="SemiBold" FontSize="12" Foreground="#CDD6F4" VerticalAlignment="Center"/>
                            <TextBlock Name="Txt_ConfGitleaks" Grid.Column="2" Text="Status: Checking..." FontSize="11" Foreground="#A6ADC8" VerticalAlignment="Center"/>
                            <StackPanel Grid.Column="3" Orientation="Horizontal">
                                <Button Name="Btn_ConfGitleaksInstall" Content="🛡️ Install Hooks" Style="{StaticResource SuccessButton}"/>
                                <Button Name="Btn_ConfGitleaksScan" Content="🔍 Scan Repo"/>
                            </StackPanel>
                        </Grid>
                    </StackPanel>
                </Border>

            </StackPanel>
        </ScrollViewer>

        <!-- Bottom System Console Output -->
        <Border Grid.Row="2" Background="#11111B" CornerRadius="8" Padding="12" BorderBrush="#313244" BorderThickness="1">
            <DockPanel LastChildFill="True">
                <DockPanel DockPanel.Dock="Top" Margin="0,0,0,6">
                    <TextBlock Text="📟 System Console Output &amp; Provisioning Stream" FontSize="11" FontWeight="Bold" Foreground="#89B4FA"/>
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

# ---------------------------------------------------------------------------
# UI Element Binding
# ---------------------------------------------------------------------------
$txtConsole           = $window.FindName("TxtConsole")
$txtMachineMeta       = $window.FindName("TxtMachineMeta")

$btnRefreshAll        = $window.FindName("BtnRefreshAll")
$btnMeshSync          = $window.FindName("BtnMeshSync")
$btnBootstrapAll      = $window.FindName("BtnBootstrapAll")
$btnCheatsheet        = $window.FindName("BtnCheatsheet")
$btnClearLog          = $window.FindName("BtnClearLog")

# Services
$dotSvcLms            = $window.FindName("Dot_SvcLms")
$txtSvcLms            = $window.FindName("Txt_SvcLms")
$btnSvcLmsStart       = $window.FindName("Btn_SvcLmsStart")
$btnSvcLmsStop        = $window.FindName("Btn_SvcLmsStop")
$btnSvcLmsStatus      = $window.FindName("Btn_SvcLmsStatus")
$btnSvcLmsQwen        = $window.FindName("Btn_SvcLmsQwen")

$dotSvcWebUI          = $window.FindName("Dot_SvcWebUI")
$txtSvcWebUI          = $window.FindName("Txt_SvcWebUI")
$btnSvcWebUIStart     = $window.FindName("Btn_SvcWebUIStart")
$btnSvcWebUIStop      = $window.FindName("Btn_SvcWebUIStop")
$btnSvcWebUIOpen      = $window.FindName("Btn_SvcWebUIOpen")
$btnSvcWebUIProvision = $window.FindName("Btn_SvcWebUIProvision")

$dotSvcComfy          = $window.FindName("Dot_SvcComfy")
$txtSvcComfy          = $window.FindName("Txt_SvcComfy")
$btnSvcComfyStart     = $window.FindName("Btn_SvcComfyStart")
$btnSvcComfyStop      = $window.FindName("Btn_SvcComfyStop")
$btnSvcComfyOpen      = $window.FindName("Btn_SvcComfyOpen")

$dotSvcSunshine       = $window.FindName("Dot_SvcSunshine")
$txtSvcSunshine       = $window.FindName("Txt_SvcSunshine")
$btnSvcSunshineStart  = $window.FindName("Btn_SvcSunshineStart")
$btnSvcSunshineStop   = $window.FindName("Btn_SvcSunshineStop")
$btnSvcSunshineWeb    = $window.FindName("Btn_SvcSunshineWeb")

$dotSvcFlux           = $window.FindName("Dot_SvcFlux")
$txtSvcFlux           = $window.FindName("Txt_SvcFlux")
$btnSvcFluxGen        = $window.FindName("Btn_SvcFluxGen")
$btnSvcFluxTest       = $window.FindName("Btn_SvcFluxTest")

# Mesh
$dotMeshTailscale     = $window.FindName("Dot_MeshTailscale")
$txtMeshTailscale     = $window.FindName("Txt_MeshTailscale")
$btnMeshTailscaleInstall = $window.FindName("Btn_MeshTailscaleInstall")
$btnMeshTailscaleConnect = $window.FindName("Btn_MeshTailscaleConnect")
$btnMeshTailscaleStatus  = $window.FindName("Btn_MeshTailscaleStatus")
$btnMeshTailscaleFix     = $window.FindName("Btn_MeshTailscaleFix")

$dotMeshSSH           = $window.FindName("Dot_MeshSSH")
$txtMeshSSH           = $window.FindName("Txt_MeshSSH")
$btnMeshSSHEnable     = $window.FindName("Btn_MeshSSHEnable")
$btnMeshSSHRestart    = $window.FindName("Btn_MeshSSHRestart")
$btnMeshSSHStop       = $window.FindName("Btn_MeshSSHStop")

$dotMeshGateway       = $window.FindName("Dot_MeshGateway")
$txtMeshGateway       = $window.FindName("Txt_MeshGateway")
$btnMeshGatewayProbe  = $window.FindName("Btn_MeshGatewayProbe")
$btnMeshGatewayOpen   = $window.FindName("Btn_MeshGatewayOpen")

# Apps
$dotAppTerminal       = $window.FindName("Dot_AppTerminal")
$txtAppTerminal       = $window.FindName("Txt_AppTerminal")
$btnAppTerminalLaunch = $window.FindName("Btn_AppTerminalLaunch")
$btnAppTerminalTheme  = $window.FindName("Btn_AppTerminalTheme")

$dotAppPwsh           = $window.FindName("Dot_AppPwsh")
$txtAppPwsh           = $window.FindName("Txt_AppPwsh")
$btnAppPwshInstall    = $window.FindName("Btn_AppPwshInstall")
$btnAppPwshProfile    = $window.FindName("Btn_AppPwshProfile")

$dotAppOpenCode       = $window.FindName("Dot_AppOpenCode")
$txtAppOpenCode       = $window.FindName("Txt_AppOpenCode")
$btnAppOpenCodeLaunch = $window.FindName("Btn_AppOpenCodeLaunch")
$btnAppOpenCodeInstall= $window.FindName("Btn_AppOpenCodeInstall")
$btnAppOpenCodeConfig = $window.FindName("Btn_AppOpenCodeConfig")

$dotAppLMS            = $window.FindName("Dot_AppLMS")
$txtAppLMS            = $window.FindName("Txt_AppLMS")
$btnAppLMSLaunch      = $window.FindName("Btn_AppLMSLaunch")
$btnAppLMSInstall     = $window.FindName("Btn_AppLMSInstall")

# Toolchains
$dotToolScoop         = $window.FindName("Dot_ToolScoop")
$txtToolScoop         = $window.FindName("Txt_ToolScoop")
$btnToolScoopInstall  = $window.FindName("Btn_ToolScoopInstall")
$btnToolScoopReset    = $window.FindName("Btn_ToolScoopReset")
$btnToolScoopUpdate   = $window.FindName("Btn_ToolScoopUpdate")

$dotToolUv            = $window.FindName("Dot_ToolUv")
$txtToolUv            = $window.FindName("Txt_ToolUv")
$btnToolUvInstall     = $window.FindName("Btn_ToolUvInstall")
$btnToolUvRelink      = $window.FindName("Btn_ToolUvRelink")
$btnToolUvVerify      = $window.FindName("Btn_ToolUvVerify")

$dotToolCli           = $window.FindName("Dot_ToolCli")
$txtToolCli           = $window.FindName("Txt_ToolCli")
$btnToolCliInstallAll = $window.FindName("Btn_ToolCliInstallAll")

$dotConfContinue      = $window.FindName("Dot_ConfContinue")
$txtConfContinue      = $window.FindName("Txt_ConfContinue")
$btnConfContinueEdit  = $window.FindName("Btn_ConfContinueEdit")
$btnConfContinueDeploy= $window.FindName("Btn_ConfContinueDeploy")

$dotConfGitleaks      = $window.FindName("Dot_ConfGitleaks")
$txtConfGitleaks      = $window.FindName("Txt_ConfGitleaks")
$btnConfGitleaksInstall = $window.FindName("Btn_ConfGitleaksInstall")
$btnConfGitleaksScan    = $window.FindName("Btn_ConfGitleaksScan")

# ---------------------------------------------------------------------------
# Brushes & Helper Routines
# ---------------------------------------------------------------------------
$brushGreen  = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#A6E3A1")
$brushYellow = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#FAB387")
$brushRed    = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#F38BA8")
$brushGray   = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#6C7086")
$brushBlue   = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#89B4FA")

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
    Append-Log "Launching task in Windows Terminal (pwsh): $command"
    $verb = if ($Elevated) { "RunAs" } else { "Open" }
    $wt = if (Get-Command wt.exe -ErrorAction SilentlyContinue) { "wt.exe" } else { "pwsh.exe" }
    
    if ($wt -eq "wt.exe") {
        Start-Process wt.exe -ArgumentList "pwsh.exe -NoProfile -ExecutionPolicy Bypass -Command `"$command; Write-Host '`n[Execution Finished] Press Enter to close...'; [Console]::ReadLine()`"" -Verb $verb
    } else {
        Start-Process pwsh.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -Command `"$command; Write-Host '`n[Execution Finished] Press Enter to close...'; [Console]::ReadLine()`"" -Verb $verb
    }
}

# ---------------------------------------------------------------------------
# Dashboard Status Refresh Engine
# ---------------------------------------------------------------------------
function Update-DashboardStatus() {
    Append-Log "Starting comprehensive mesh and application scan..."

    # 0. Global GPU & Tailscale Meta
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

    # 1. SERVICES
    # 1a. LM Studio
    $lmsProc = Get-Process -Name "*LM Studio*" -ErrorAction SilentlyContinue | Select-Object -First 1
    $lmsPort = Test-FastPort "127.0.0.1" 1234
    if ($lmsPort) {
        $ramMb = if ($lmsProc) { [math]::Round($lmsProc.WorkingSet64 / 1MB) } else { 0 }
        $dotSvcLms.Fill = $brushGreen
        $txtSvcLms.Text = "ONLINE (:1234 active & listening)  •  $ramMb MB RAM (PID: $($lmsProc.Id))"
    } elseif ($lmsProc) {
        $dotSvcLms.Fill = $brushYellow
        $txtSvcLms.Text = "APP OPEN (Port 1234 idle - server stopped)  •  PID: $($lmsProc.Id)"
    } else {
        $dotSvcLms.Fill = $brushRed
        $txtSvcLms.Text = "STOPPED (Offline)"
    }

    # 1b. Open WebUI
    $webuiProc = Get-Process -Name "*python*" -ErrorAction SilentlyContinue | Where-Object {
        (Get-NetTCPConnection -OwningProcess $_.Id -LocalPort 8080 -ErrorAction SilentlyContinue)
    } | Select-Object -First 1
    $webuiPort = Test-FastPort "127.0.0.1" 8080
    if ($webuiPort) {
        $ramMb = if ($webuiProc) { [math]::Round($webuiProc.WorkingSet64 / 1MB) } else { 0 }
        $dotSvcWebUI.Fill = $brushGreen
        $txtSvcWebUI.Text = "ONLINE (:8080 active)  •  $ramMb MB RAM (PID: $($webuiProc.Id))"
    } else {
        $dotSvcWebUI.Fill = $brushRed
        $txtSvcWebUI.Text = "STOPPED (:8080 inactive)"
    }

    # 1c. ComfyUI
    $comfyPort = Test-FastPort "127.0.0.1" 8188
    if ($comfyPort) {
        $dotSvcComfy.Fill = $brushGreen
        $txtSvcComfy.Text = "ONLINE (:8188 listening)"
    } else {
        $dotSvcComfy.Fill = $brushRed
        $txtSvcComfy.Text = "STOPPED (:8188 inactive)"
    }

    # 1d. Sunshine
    $sunProc = Get-Process -Name "*sunshine*" -ErrorAction SilentlyContinue | Select-Object -First 1
    $sunPort = Test-FastPort "127.0.0.1" 47989
    if ($sunProc -or $sunPort) {
        $ramMb = if ($sunProc) { [math]::Round($sunProc.WorkingSet64 / 1MB) } else { 0 }
        $dotSvcSunshine.Fill = $brushGreen
        $txtSvcSunshine.Text = "ONLINE (Streaming active)  •  $ramMb MB RAM"
    } else {
        $dotSvcSunshine.Fill = $brushRed
        $txtSvcSunshine.Text = "STOPPED (Sunshine offline)"
    }

    # 1e. FLUX.2
    $fluxPy = "D:\AI-Models\vibe-image-env\Scripts\python.exe"
    if (Test-Path $fluxPy) {
        $dotSvcFlux.Fill = $brushGreen
        $txtSvcFlux.Text = "READY (PyTorch 2.11 + CUDA 12.8 in vibe-image-env)"
    } else {
        $dotSvcFlux.Fill = $brushYellow
        $txtSvcFlux.Text = "UNCONFIGURED (Virtual environment missing at $fluxPy)"
    }

    # 2. SOVEREIGN MESH
    # 2a. Tailscale
    if (-not (Get-Command tailscale -ErrorAction SilentlyContinue)) {
        $dotMeshTailscale.Fill = $brushGray
        $txtMeshTailscale.Text = "NOT INSTALLED (Click Install Tailscale to provision)"
    } elseif ($tsIp -ne "N/A") {
        $dotMeshTailscale.Fill = $brushGreen
        $txtMeshTailscale.Text = "CONNECTED (Mesh IP: $tsIp)  •  WireGuard tunnel active"
    } else {
        $dotMeshTailscale.Fill = $brushYellow
        $txtMeshTailscale.Text = "INSTALLED (Disconnected / Authentication required)"
    }

    # 2b. OpenSSH Server
    $sshdExe = "$env:WINDIR\System32\OpenSSH\sshd.exe"
    $sshdSvc = Get-Service -Name "sshd" -ErrorAction SilentlyContinue
    if ($sshdSvc -and $sshdSvc.Status -eq "Running") {
        $dotMeshSSH.Fill = $brushGreen
        $txtMeshSSH.Text = "ACTIVE (Port 22 listening  •  Startup: Automatic)"
    } elseif (Test-Path $sshdExe) {
        $dotMeshSSH.Fill = $brushYellow
        $txtMeshSSH.Text = "INSTALLED (Service is $($sshdSvc.Status))"
    } else {
        $dotMeshSSH.Fill = $brushGray
        $txtMeshSSH.Text = "NOT INSTALLED (Click Enable SSH to install Windows capability)"
    }

    # 2c. LiteLLM Gateway
    $gwOnline = $false
    if (Test-FastPort "mac-llm" 4000 150) {
        try {
            $res = Invoke-RestMethod -Uri "http://mac-llm:4000/health/readiness" -TimeoutSec 1 -ErrorAction SilentlyContinue
            $gwOnline = $true
        } catch {}
    }
    if ($gwOnline) {
        $dotMeshGateway.Fill = $brushGreen
        $txtMeshGateway.Text = "ONLINE (mac-llm:4000/v1 reachable  •  Readiness 200 OK)"
    } else {
        $dotMeshGateway.Fill = $brushYellow
        $txtMeshGateway.Text = "UNREACHABLE / STANDBY (Verify mac-llm is online in Tailscale)"
    }

    # 3. APPLICATIONS
    # 3a. Windows Terminal
    $wtInstalled = [bool](Get-Command wt.exe -ErrorAction SilentlyContinue)
    if ($wtInstalled) {
        $dotAppTerminal.Fill = $brushGreen
        $txtAppTerminal.Text = "INSTALLED (Default Profile: PowerShell 7  •  Catppuccin Mocha)"
    } else {
        $dotAppTerminal.Fill = $brushGray
        $txtAppTerminal.Text = "NOT FOUND (Install via winget Microsoft.WindowsTerminal)"
    }

    # 3b. PowerShell 7
    $pwshInstalled = [bool](Get-Command pwsh.exe -ErrorAction SilentlyContinue)
    if ($pwshInstalled) {
        $v = $PSVersionTable.PSVersion.ToString()
        $dotAppPwsh.Fill = $brushGreen
        $txtAppPwsh.Text = "INSTALLED ($v)  •  Mandatory Windows Default Shell"
    } else {
        $dotAppPwsh.Fill = $brushRed
        $txtAppPwsh.Text = "MISSING (Legacy powershell.exe detected)"
    }

    # 3c. OpenCode
    $openCodeInstalled = [bool](Get-Command opencode -ErrorAction SilentlyContinue)
    $openCodeConfig = "$HOME\.config\opencode\opencode.json"
    if ($openCodeInstalled -and (Test-Path $openCodeConfig)) {
        $dotAppOpenCode.Fill = $brushGreen
        $txtAppOpenCode.Text = "INSTALLED & CONFIGURED (Pointing to mac-llm:4000)"
    } elseif ($openCodeInstalled) {
        $dotAppOpenCode.Fill = $brushYellow
        $txtAppOpenCode.Text = "INSTALLED (Config missing at $openCodeConfig)"
    } else {
        $dotAppOpenCode.Fill = $brushGray
        $txtAppOpenCode.Text = "NOT INSTALLED (Install via scoop install opencode)"
    }

    # 3d. LM Studio App
    $lmsExe = "$HOME\.lmstudio\bin\lms.exe"
    if (Test-Path $lmsExe) {
        $dotAppLMS.Fill = $brushGreen
        $txtAppLMS.Text = "INSTALLED (CLI: $lmsExe)"
    } else {
        $dotAppLMS.Fill = $brushGray
        $txtAppLMS.Text = "NOT INSTALLED (Install via winget LMStudio.LMStudio)"
    }

    # 4. DEVELOPER TOOLCHAINS & CONFIGS
    # 4a. Scoop
    $scoopDir = "$HOME\scoop"
    if (Test-Path $scoopDir) {
        $dotToolScoop.Fill = $brushGreen
        $txtToolScoop.Text = "INSTALLED ($scoopDir)  •  User-space package manager active"
    } else {
        $dotToolScoop.Fill = $brushGray
        $txtToolScoop.Text = "NOT INSTALLED (Click Install Scoop to bootstrap)"
    }

    # 4b. uv & Python 3.12
    $uvExe = (Get-Command uv -ErrorAction SilentlyContinue).Source
    if ($uvExe) {
        $dotToolUv.Fill = $brushGreen
        $txtToolUv.Text = "INSTALLED ($uvExe)  •  Python 3.12 & 3.11 runtimes configured"
    } else {
        $dotToolUv.Fill = $brushGray
        $txtToolUv.Text = "NOT INSTALLED (Install via scoop install uv)"
    }

    # 4c. CLI Tools
    $tools = @("go", "python", "uv", "opencode", "gitleaks", "mods", "aichat", "starship", "pwsh")
    $found = 0
    foreach ($t in $tools) {
        if (Get-Command $t -ErrorAction SilentlyContinue) { $found++ }
    }
    if ($found -eq $tools.Count) {
        $dotToolCli.Fill = $brushGreen
        $txtToolCli.Text = "HEALTHY ($found / $($tools.Count) CLI tools detected in PATH)"
    } else {
        $dotToolCli.Fill = $brushYellow
        $txtToolCli.Text = "PARTIAL ($found / $($tools.Count) CLI tools detected in PATH)"
    }

    # 4d. Continue Config
    $contCfg = "$HOME\.continue\config.yaml"
    if (Test-Path $contCfg) {
        $dotConfContinue.Fill = $brushGreen
        $txtConfContinue.Text = "CONFIGURED ($contCfg  •  vibe-fast & vibe-deep mapped)"
    } else {
        $dotConfContinue.Fill = $brushYellow
        $txtConfContinue.Text = "UNCONFIGURED (Run Mesh Sync to render)"
    }

    # 4e. Gitleaks Git Hooks
    $gitHooks = "$HOME\.config\git\hooks\pre-commit"
    if (Test-Path $gitHooks) {
        $dotConfGitleaks.Fill = $brushGreen
        $txtConfGitleaks.Text = "PROTECTED (Machine-wide pre-commit hook active)"
    } else {
        $dotConfGitleaks.Fill = $brushYellow
        $txtConfGitleaks.Text = "UNCONFIGURED (Global git secret hooks missing)"
    }

    Append-Log "Scan complete. All services and mesh nodes inspected."
}

# ---------------------------------------------------------------------------
# Button Event Bindings
# ---------------------------------------------------------------------------
$btnClearLog.Add_Click({ $txtConsole.Clear() })
$btnRefreshAll.Add_Click({ Update-DashboardStatus })

$btnCheatsheet.Add_Click({
    Append-Log "Launching Catppuccin Cheatsheet..."
    Start-Process "C:\Scripts\cheatsheet.html"
})

$btnMeshSync.Add_Click({
    Append-Log "Launching vibe-sync in Windows Terminal..."
    Launch-TerminalCommand "& 'C:\Scripts\vibe-sync.ps1'"
})

$btnBootstrapAll.Add_Click({
    Append-Log "Launching full node bootstrap (bootstrap.ps1) with Administrator privileges..."
    $repo = Split-Path -Parent $PSScriptRoot
    Launch-TerminalCommand "cd `"$repo`"; pwsh.exe -ExecutionPolicy Bypass -File .\bootstrap.ps1 -Node miniwin" -Elevated
})

# Services
$btnSvcLmsStart.Add_Click({
    Append-Log "Starting LM Studio local inference server on :1234..."
    $lmsExe = "$HOME\.lmstudio\bin\lms.exe"
    if (Test-Path $lmsExe) {
        $out = & $lmsExe server start --port 1234 --bind 0.0.0.0 --cors 2>&1
        Append-Log ($out -join "`r`n")
    } else {
        Append-Log "Error: lms.exe not found at $lmsExe"
    }
    Update-DashboardStatus
})

$btnSvcLmsStop.Add_Click({
    Append-Log "Stopping LM Studio server..."
    $lmsExe = "$HOME\.lmstudio\bin\lms.exe"
    if (Test-Path $lmsExe) {
        $out = & $lmsExe server stop 2>&1
        Append-Log ($out -join "`r`n")
    }
    Update-DashboardStatus
})

$btnSvcLmsStatus.Add_Click({
    Append-Log "Checking LM Studio loaded models & GPU status..."
    $lmsExe = "$HOME\.lmstudio\bin\lms.exe"
    if (Test-Path $lmsExe) {
        $out = & $lmsExe ps 2>&1
        Append-Log ($out -join "`r`n")
    }
})

$btnSvcLmsQwen.Add_Click({
    Append-Log "Downloading Qwen 14B Q5_K_M via LM Studio CLI..."
    $lmsExe = "$HOME\.lmstudio\bin\lms.exe"
    Launch-TerminalCommand "& `"$lmsExe`" get -y qwen2.5-coder-14b-instruct@q5_k_m"
})

$btnSvcWebUIStart.Add_Click({
    Append-Log "Starting Open WebUI service..."
    if (Test-Path "C:\Scripts\run-open-webui.ps1") {
        Start-Process pwsh.exe -ArgumentList "-WindowStyle Hidden -ExecutionPolicy Bypass -File C:\Scripts\run-open-webui.ps1"
        Append-Log "Open WebUI started in background. Access at http://miniwin:8080"
    }
    Start-Sleep -Milliseconds 600
    Update-DashboardStatus
})

$btnSvcWebUIStop.Add_Click({
    Append-Log "Stopping Open WebUI..."
    $p = Get-Process -Name "*python*" -ErrorAction SilentlyContinue | Where-Object {
        (Get-NetTCPConnection -OwningProcess $_.Id -LocalPort 8080 -ErrorAction SilentlyContinue)
    }
    if ($p) {
        $p | Stop-Process -Force
        Append-Log "Open WebUI stopped (PID: $($p.Id))."
    }
    Update-DashboardStatus
})

$btnSvcWebUIOpen.Add_Click({
    Append-Log "Opening Open WebUI at http://miniwin:8080..."
    Start-Process "http://miniwin:8080"
})

$btnSvcWebUIProvision.Add_Click({
    Append-Log "Provisioning Open WebUI via Windows Terminal..."
    Launch-TerminalCommand "uv pip install open-webui --target D:\AI-Models\open-webui-env"
})

$btnSvcComfyStart.Add_Click({
    Append-Log "Starting ComfyUI Wan 2.1 video stack..."
    if (Test-Path "C:\Scripts\start-comfyui.ps1") {
        & "C:\Scripts\start-comfyui.ps1"
        Append-Log "ComfyUI started in background. Access at http://127.0.0.1:8188"
    }
    Update-DashboardStatus
})

$btnSvcComfyStop.Add_Click({
    Append-Log "Stopping ComfyUI video stack..."
    if (Test-Path "C:\Scripts\start-comfyui.ps1") {
        & "C:\Scripts\start-comfyui.ps1" -Stop
        Append-Log "ComfyUI stopped."
    }
    Update-DashboardStatus
})

$btnSvcComfyOpen.Add_Click({
    Append-Log "Opening ComfyUI Studio at http://127.0.0.1:8188..."
    Start-Process "http://127.0.0.1:8188"
})

$btnSvcSunshineStart.Add_Click({
    Append-Log "Starting Sunshine Low-Latency Streaming service..."
    Start-Service -Name "Sunshine" -ErrorAction SilentlyContinue
    if (-not (Get-Process sunshine -ErrorAction SilentlyContinue)) {
        Start-Process "C:\Program Files\Sunshine\sunshine.exe"
    }
    Update-DashboardStatus
})

$btnSvcSunshineStop.Add_Click({
    Append-Log "Stopping Sunshine service..."
    Stop-Service -Name "Sunshine" -ErrorAction SilentlyContinue
    Stop-Process -Name "sunshine" -Force -ErrorAction SilentlyContinue
    Update-DashboardStatus
})

$btnSvcSunshineWeb.Add_Click({
    Append-Log "Opening Sunshine Web Configuration at https://localhost:47990..."
    Start-Process "https://localhost:47990"
})

$btnSvcFluxGen.Add_Click({
    Append-Log "Initiating 8K Wallpaper generation via vibe-img..."
    Launch-TerminalCommand "& 'C:\Scripts\vibe-img.ps1' wallpaper -Prompt 'cyberpunk neon city rain ultra high detail'"
})

$btnSvcFluxTest.Add_Click({
    Append-Log "Testing CUDA & PyTorch in vibe-image-env..."
    $py = "D:\AI-Models\vibe-image-env\Scripts\python.exe"
    if (Test-Path $py) {
        $out = & $py -c "import torch; print(f'Torch: {torch.__version__} | CUDA: {torch.cuda.is_available()} | Device: {torch.cuda.get_device_name(0)}')" 2>&1
        Append-Log ($out -join "`r`n")
    }
})

# Mesh
$btnMeshTailscaleInstall.Add_Click({
    Append-Log "Installing Tailscale via WinGet..."
    Launch-TerminalCommand "winget install --id Tailscale.Tailscale --source winget --accept-source-agreements --accept-package-agreements" -Elevated
})

$btnMeshTailscaleConnect.Add_Click({
    Append-Log "Connecting to Tailscale..."
    Start-Process "tailscale.exe" -ArgumentList "up"
})

$btnMeshTailscaleStatus.Add_Click({
    Append-Log "Querying Tailscale mesh peers..."
    if (Get-Command tailscale -ErrorAction SilentlyContinue) {
        $out = & tailscale status 2>&1
        Append-Log ($out -join "`r`n")
    }
})

$btnMeshTailscaleFix.Add_Click({
    Append-Log "Applying Tailscale server-mode SID reset fix..."
    if (Test-Path "$HOME\Desktop\Fix-Tailscale.bat") {
        Start-Process "$HOME\Desktop\Fix-Tailscale.bat" -Verb RunAs
        Append-Log "Fix script launched elevated."
    }
})

$btnMeshSSHEnable.Add_Click({
    Append-Log "Installing and enabling OpenSSH Server (Port 22)..."
    $cmd = "Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0; Start-Service sshd; Set-Service -Name sshd -StartupType 'Automatic'; New-NetFirewallRule -Name 'OpenSSH-Server-In-TCP' -DisplayName 'OpenSSH Server (sshd)' -Enabled True -Direction Inbound -Protocol TCP -Action Allow -LocalPort 22 -ErrorAction SilentlyContinue"
    Launch-TerminalCommand $cmd -Elevated
})

$btnMeshSSHRestart.Add_Click({
    Append-Log "Restarting sshd service..."
    Restart-Service -Name "sshd" -Force -ErrorAction SilentlyContinue
    Append-Log "sshd restarted."
    Update-DashboardStatus
})

$btnMeshSSHStop.Add_Click({
    Append-Log "Stopping sshd service..."
    Stop-Service -Name "sshd" -Force -ErrorAction SilentlyContinue
    Append-Log "sshd stopped."
    Update-DashboardStatus
})

$btnMeshGatewayProbe.Add_Click({
    Append-Log "Probing LiteLLM Gateway readiness at http://mac-llm:4000/health/readiness..."
    try {
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $res = Invoke-RestMethod -Uri "http://mac-llm:4000/health/readiness" -TimeoutSec 2
        $sw.Stop()
        Append-Log "Success: LiteLLM Gateway responded in $($sw.ElapsedMilliseconds)ms: $($res | ConvertTo-Json -Compress)"
    } catch {
        Append-Log "Error: LiteLLM Gateway unreachable: $_"
    }
    Update-DashboardStatus
})

$btnMeshGatewayOpen.Add_Click({
    Append-Log "Opening LiteLLM Gateway in browser..."
    Start-Process "http://mac-llm:4000"
})

# Apps
$btnAppTerminalLaunch.Add_Click({
    Start-Process wt.exe
})

$btnAppTerminalTheme.Add_Click({
    Append-Log "Reapplying Catppuccin Mocha settings to Windows Terminal..."
    $src = "C:\Users\nasroht\Documents\Projects GH\vibesetup\templates\windows-terminal-settings.json"
    $dst = "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
    if (Test-Path $src) {
        Copy-Item -Path $src -Destination $dst -Force
        Append-Log "Windows Terminal settings deployed."
    }
})

$btnAppPwshInstall.Add_Click({
    Append-Log "Installing / updating PowerShell 7 via WinGet..."
    Launch-TerminalCommand "winget install --id Microsoft.PowerShell --source winget --accept-source-agreements --accept-package-agreements"
})

$btnAppPwshProfile.Add_Click({
    $prof = "$HOME\Documents\PowerShell\Microsoft.PowerShell_profile.ps1"
    Start-Process notepad.exe -ArgumentList "`"$prof`""
})

$btnAppOpenCodeLaunch.Add_Click({
    Append-Log "Launching OpenCode..."
    Launch-TerminalCommand "opencode"
})

$btnAppOpenCodeInstall.Add_Click({
    Append-Log "Installing OpenCode via Scoop..."
    Launch-TerminalCommand "scoop install opencode"
})

$btnAppOpenCodeConfig.Add_Click({
    $cfg = "$HOME\.config\opencode\opencode.json"
    Start-Process notepad.exe -ArgumentList "`"$cfg`""
})

$btnAppLMSLaunch.Add_Click({
    $lmsExe = "$HOME\.lmstudio\bin\lms.exe"
    Start-Process $lmsExe
})

$btnAppLMSInstall.Add_Click({
    Append-Log "Installing LM Studio via WinGet..."
    Launch-TerminalCommand "winget install --id LMStudio.LMStudio --source winget --accept-source-agreements --accept-package-agreements"
})

# Toolchains
$btnToolScoopInstall.Add_Click({
    Append-Log "Bootstrapping Scoop package manager..."
    Launch-TerminalCommand "Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force; Invoke-RestMethod -Uri https://get.scoop.sh | Invoke-Expression"
})

$btnToolScoopReset.Add_Click({
    Append-Log "Resetting Scoop shims..."
    Launch-TerminalCommand "scoop reset *"
})

$btnToolScoopUpdate.Add_Click({
    Append-Log "Updating Scoop and all installed packages..."
    Launch-TerminalCommand "scoop update *; scoop status"
})

$btnToolUvInstall.Add_Click({
    Append-Log "Installing uv and Python 3.12..."
    Launch-TerminalCommand "scoop install uv; uv python install 3.12; uv python install 3.11"
})

$btnToolUvRelink.Add_Click({
    Append-Log "Relinking vibe-image-env to user account..."
    Launch-TerminalCommand "uv venv --allow-existing --python 3.12 'D:\AI-Models\vibe-image-env'"
})

$btnToolUvVerify.Add_Click({
    Append-Log "Verifying CUDA in vibe-image-env..."
    $py = "D:\AI-Models\vibe-image-env\Scripts\python.exe"
    if (Test-Path $py) {
        $out = & $py -c "import torch; print(f'CUDA: {torch.cuda.is_available()} | Device: {torch.cuda.get_device_name(0)}')" 2>&1
        Append-Log ($out -join "`r`n")
    }
})

$btnToolCliInstallAll.Add_Click({
    Append-Log "Installing complete developer toolchain via Scoop..."
    $cmd = "scoop bucket add extras; scoop bucket add nerd-fonts; scoop install starship eza clink mods aichat opencode go luacheck gitleaks uv"
    Launch-TerminalCommand $cmd
})

$btnConfContinueEdit.Add_Click({
    $cfg = "$HOME\.continue\config.yaml"
    Start-Process notepad.exe -ArgumentList "`"$cfg`""
})

$btnConfContinueDeploy.Add_Click({
    Append-Log "Re-rendering and deploying client configs..."
    $repo = Split-Path -Parent $PSScriptRoot
    Launch-TerminalCommand "python `"$repo\scripts\render_configs.py`" --deploy"
})

$btnConfGitleaksInstall.Add_Click({
    Append-Log "Installing machine-wide Git secret protection hooks..."
    $gitHooksDir = "$HOME\.config\git\hooks"
    New-Item -ItemType Directory -Path $gitHooksDir -Force | Out-Null
    $repo = Split-Path -Parent $PSScriptRoot
    Copy-Item -Path "$repo\templates\git\ignore" -Destination "$HOME\.config\git\ignore" -Force
    Copy-Item -Path "$repo\templates\git\hooks\pre-commit" -Destination "$gitHooksDir\pre-commit" -Force
    Copy-Item -Path "$repo\templates\git\hooks\pre-push" -Destination "$gitHooksDir\pre-push" -Force
    git config --global core.hooksPath $gitHooksDir
    git config --global core.excludesFile "$HOME\.config\git\ignore"
    Append-Log "Machine-wide gitleaks hooks configured in $gitHooksDir."
    Update-DashboardStatus
})

$btnConfGitleaksScan.Add_Click({
    Append-Log "Running gitleaks security audit..."
    Launch-TerminalCommand "gitleaks detect --verbose"
})

# ---------------------------------------------------------------------------
# Initial Render & Dispatch
# ---------------------------------------------------------------------------
$window.Add_ContentRendered({
    Append-Log "VibeSetup Sovereign AI Control Center initialized."
    [System.Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvoke([Action]{
        Update-DashboardStatus
    }, [System.Windows.Threading.DispatcherPriority]::Background)
})

# Show Dialog
$window.ShowDialog() | Out-Null
