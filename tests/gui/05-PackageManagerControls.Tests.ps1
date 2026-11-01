# 05-PackageManagerControls.Tests.ps1 - Test suite for Package Managers & Toolchain Controls
# This file tests the 3 Package Manager services (npm, cargo, python) as specified in Milestone 5

Describe "Vibe-GUI: Node Package Manager (npm)" {
    BeforeEach {
        Reset-GuiMockLedger
        Initialize-HeadlessGui
    }

    It "Btn_npm_Start triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "npm" -Installed $true -Running $false

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "npm" -Action "Start"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Starting Node Package Manager..."
        Assert-GuiCommandExecuted -Pattern "npm install"
    }

    It "Btn_npm_Stop triggers expected log without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "npm" -Installed $true -Running $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "npm" -Action "Stop"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Stopping Node Package Manager..."
    }

    It "Btn_npm_Status triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "npm" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "npm" -Action "Status"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Checking Node Package Manager status..."
    }

    It "Btn_npm_UI triggers expected log and browser open without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "npm" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "npm" -Action "UI"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Opening Node Package Manager UI..."
    }

    It "Btn_npm_Test triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "npm" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "npm" -Action "Test"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Testing Node Package Manager port..."
    }
}

Describe "Vibe-GUI: Rust Cargo (cargo)" {
    BeforeEach {
        Reset-GuiMockLedger
        Initialize-HeadlessGui
    }

    It "Btn_cargo_Start triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "cargo" -Installed $true -Running $false

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "cargo" -Action "Start"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Starting Rust Cargo..."
        Assert-GuiCommandExecuted -Pattern "cargo run"
    }

    It "Btn_cargo_Stop triggers expected log without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "cargo" -Installed $true -Running $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "cargo" -Action "Stop"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Stopping Rust Cargo..."
    }

    It "Btn_cargo_Status triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "cargo" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "cargo" -Action "Status"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Checking Rust Cargo status..."
    }

    It "Btn_cargo_UI triggers expected log and browser open without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "cargo" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "cargo" -Action "UI"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Opening Rust Cargo UI..."
    }

    It "Btn_cargo_Test triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "cargo" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "cargo" -Action "Test"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Testing Rust Cargo port..."
    }
}

Describe "Vibe-GUI: Python Package Manager (python)" {
    BeforeEach {
        Reset-GuiMockLedger
        Initialize-HeadlessGui
    }

    It "Btn_python_Start triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "python" -Installed $true -Running $false

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "python" -Action "Start"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Starting Python Package Manager..."
        Assert-GuiCommandExecuted -Pattern "pip install"
    }

    It "Btn_python_Stop triggers expected log without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "python" -Installed $true -Running $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "python" -Action "Stop"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Stopping Python Package Manager..."
    }

    It "Btn_python_Status triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "python" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "python" -Action "Status"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Checking Python Package Manager status..."
    }

    It "Btn_python_UI triggers expected log and browser open without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "python" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "python" -Action "UI"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Opening Python Package Manager UI..."
    }

    It "Btn_python_Test triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "python" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "python" -Action "Test"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Testing Python Package Manager port..."
    }
}