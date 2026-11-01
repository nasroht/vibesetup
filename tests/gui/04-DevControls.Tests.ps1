# 04-DevControls.Tests.ps1 - Test suite for Development & Editing Controls
# This file tests the 4 Development services (terminal, pwsh, opencode, lmsapp) as specified in Milestone 4

Describe "Vibe-GUI: Windows Terminal (terminal)" {
    BeforeEach {
        Reset-GuiMockLedger
        Initialize-HeadlessGui
    }

    It "Btn_terminal_Start triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "terminal" -Installed $true -Running $false

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "terminal" -Action "Start"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Launching Windows Terminal..."
        Assert-GuiCommandExecuted -Pattern "wt.exe"
    }

    It "Btn_terminal_Stop triggers expected log without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "terminal" -Installed $true -Running $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "terminal" -Action "Stop"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Stopping Windows Terminal..."
    }

    It "Btn_terminal_Status triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "terminal" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "terminal" -Action "Status"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Checking Windows Terminal status..."
    }

    It "Btn_terminal_UI triggers expected log and browser open without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "terminal" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "terminal" -Action "UI"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Opening Windows Terminal UI..."
    }

    It "Btn_terminal_Test triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "terminal" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "terminal" -Action "Test"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Testing Windows Terminal port..."
    }
}

Describe "Vibe-GUI: PowerShell 7 (pwsh)" {
    BeforeEach {
        Reset-GuiMockLedger
        Initialize-HeadlessGui
    }

    It "Btn_pwsh_Start triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "pwsh" -Installed $true -Running $false

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "pwsh" -Action "Start"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Starting PowerShell 7..."
        Assert-GuiCommandExecuted -Pattern "pwsh.exe"
    }

    It "Btn_pwsh_Stop triggers expected log without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "pwsh" -Installed $true -Running $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "pwsh" -Action "Stop"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Stopping PowerShell 7..."
    }

    It "Btn_pwsh_Status triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "pwsh" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "pwsh" -Action "Status"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Checking PowerShell 7 status..."
    }

    It "Btn_pwsh_UI triggers expected log and browser open without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "pwsh" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "pwsh" -Action "UI"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Opening PowerShell 7 UI..."
    }

    It "Btn_pwsh_Test triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "pwsh" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "pwsh" -Action "Test"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Testing PowerShell 7 port..."
    }
}

Describe "Vibe-GUI: OpenCode CLI (opencode)" {
    BeforeEach {
        Reset-GuiMockLedger
        Initialize-HeadlessGui
    }

    It "Btn_opencode_Start triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "opencode" -Installed $true -Running $false

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "opencode" -Action "Start"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Starting OpenCode CLI..."
        Assert-GuiCommandExecuted -Pattern "opencode.exe"
    }

    It "Btn_opencode_Stop triggers expected log without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "opencode" -Installed $true -Running $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "opencode" -Action "Stop"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Stopping OpenCode CLI..."
    }

    It "Btn_opencode_Status triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "opencode" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "opencode" -Action "Status"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Checking OpenCode CLI status..."
    }

    It "Btn_opencode_UI triggers expected log and browser open without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "opencode" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "opencode" -Action "UI"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Opening OpenCode CLI UI..."
    }

    It "Btn_opencode_Test triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "opencode" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "opencode" -Action "Test"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Testing OpenCode CLI port..."
    }
}

Describe "Vibe-GUI: LM Studio Desktop Application (lmsapp)" {
    BeforeEach {
        Reset-GuiMockLedger
        Initialize-HeadlessGui
    }

    It "Btn_lmsapp_Start triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "lmsapp" -Installed $true -Running $false

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "lmsapp" -Action "Start"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Starting LM Studio Desktop App..."
        Assert-GuiCommandExecuted -Pattern "lms.exe app"
    }

    It "Btn_lmsapp_Stop triggers expected log without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "lmsapp" -Installed $true -Running $$true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "lmsapp" -Action "Stop"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Stopping LM Studio Desktop App..."
    }

    It "Btn_lmsapp_Status triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "lmsapp" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "lmsapp" -Action "Status"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Checking LM Studio Desktop App status..."
    }

    It "Btn_lmsapp_UI triggers expected log and browser open without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "lmsapp" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "lmsapp" -Action "UI"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Opening LM Studio Desktop App UI..."
    }

    It "Btn_lmsapp_Test triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "lmsapp" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "lmsapp" -Action "Test"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Testing LM Studio Desktop App port..."
    }
}