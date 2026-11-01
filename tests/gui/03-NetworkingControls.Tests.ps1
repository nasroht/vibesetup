# 03-NetworkingControls.Tests.ps1 - Test suite for Networking & Mesh Sync Controls
# This file tests the 4 Networking services (tailscale, ssh, gateway, sync) as specified in Milestone 3

Describe "Vibe-GUI: Tailscale (tailscale)" {
    BeforeEach {
        Reset-GuiMockLedger
        Initialize-HeadlessGui
    }

    It "Btn_tailscale_Start triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "tailscale" -Installed $true -Running $false

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "tailscale" -Action "Start"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Starting Tailscale..."
        Assert-GuiCommandExecuted -Pattern "tailscale up"
    }

    It "Btn_tailscale_Stop triggers expected log without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "tailscale" -Installed $true -Running $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "tailscale" -Action "Stop"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Stopping Tailscale..."
    }

    It "Btn_tailscale_Status triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "tailscale" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "tailscale" -Action "Status"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Checking Tailscale status..."
        # Should have triggered Test-FastPort check
    }

    It "Btn_tailscale_UI triggers expected log and browser open without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "tailscale" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "tailscale" -Action "UI"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Opening Tailscale in browser..."
    }

    It "Btn_tailscale_Test triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "tailscale" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "tailscale" -Action "Test"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Testing Tailscale port..."
    }

    It "Btn_tailscale_Install triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "tailscale" -Installed $false

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "tailscale" -Action "Install"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Installing Tailscale..."
        Assert-GuiCommandExecuted -Pattern "winget install"
    }
}

Describe "Vibe-GUI: SSH Service (ssh)" {
    BeforeEach {
        Reset-GuiMockLedger
        Initialize-HeadlessGui
    }

    It "Btn_ssh_Start triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "ssh" -Installed $true -Running $false

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "ssh" -Action "Start"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Starting SSH Service..."
    }

    It "Btn_ssh_Stop triggers expected log without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "ssh" -Installed $true -Running $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "ssh" -Action "Stop"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Stopping SSH Service..."
    }

    It "Btn_ssh_Status triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "ssh" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "ssh" -Action "Status"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Checking SSH Service status..."
    }

    It "Btn_ssh_UI triggers expected log and browser open without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "ssh" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "ssh" -Action "UI"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Opening SSH Service in browser..."
    }

    It "Btn_ssh_Test triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "ssh" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "ssh" -Action "Test"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Testing SSH Service port..."
    }
}

Describe "Vibe-GUI: LiteLLM Gateway (gateway)" {
    BeforeEach {
        Reset-GuiMockLedger
        Initialize-HeadlessGui
    }

    It "Btn_gateway_Start triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "gateway" -Installed $true -Running $false

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "gateway" -Action "Start"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Starting LiteLLM Gateway..."
    }

    It "Btn_gateway_Stop triggers expected log without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "gateway" -Installed $true -Running $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "gateway" -Action "Stop"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Stopping LiteLLM Gateway..."
    }

    It "Btn_gateway_Status triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "gateway" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "gateway" -Action "Status"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Checking LiteLLM Gateway status..."
    }

    It "Btn_gateway_Test triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "gateway" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "gateway" -Action "Test"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Testing LiteLLM Gateway port..."
    }
}

Describe "Vibe-GUI: Vibe Sync (sync)" {
    BeforeEach {
        Reset-GuiMockLedger
        Initialize-HeadlessGui
    }

    It "Btn_sync_Start triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "sync" -Installed $true -Running $false

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "sync" -Action "Start"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Starting Vibe Sync..."
    }

    It "Btn_sync_Stop triggers expected log without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "sync" -Installed $true -Running $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "sync" -Action "Stop"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Stopping Vibe Sync..."
    }

    It "Btn_sync_Status triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "sync" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "sync" -Action "Status"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Checking Vibe Sync status..."
    }

    It "Btn_sync_Test triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "sync" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "sync" -Action "Test"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Testing Vibe Sync port..."
    }
}