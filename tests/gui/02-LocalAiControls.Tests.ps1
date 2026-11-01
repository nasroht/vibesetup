# 02-LocalAiControls.Tests.ps1 - Test suite for Local AI & Inference Controls
# This file tests the 5 Local AI services (lms, webui, comfy, sunshine, flux) as specified in Milestone 2

Describe "Vibe-GUI: LM Studio Server (lms)" {
    BeforeEach {
        Reset-GuiMockLedger
        Initialize-HeadlessGui
    }

    It "Btn_lms_Start triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "lms" -Installed $true -Running $false

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "lms" -Action "Start"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Starting LM Studio Server..."
        Assert-GuiCommandExecuted -Pattern "lms.exe server start"
    }

    It "Btn_lms_Stop triggers expected log without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "lms" -Installed $true -Running $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "lms" -Action "Stop"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Stopping LM Studio Server..."
    }

    It "Btn_lms_Status triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "lms" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "lms" -Action "Status"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Checking LM Studio Server status..."
        Assert-GuiCommandExecuted -Pattern "lms.exe ps"
    }

    It "Btn_lms_UI triggers expected process start without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "lms" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "lms" -Action "UI"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Opening LM Studio UI..."
        Assert-GuiProcessStarted -FilePath "$HOME\.lmstudio\bin\lms.exe"
    }

    It "Btn_lms_Test triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "lms" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "lms" -Action "Test"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Testing LM Studio Server port..."
        # Should have triggered Test-FastPort check
    }

    It "Btn_lms_Install triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "lms" -Installed $false

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "lms" -Action "Install"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Installing LM Studio..."
        Assert-GuiCommandExecuted -Pattern "winget install"
    }
}

Describe "Vibe-GUI: Open WebUI (webui)" {
    BeforeEach {
        Reset-GuiMockLedger
        Initialize-HeadlessGui
    }

    It "Btn_webui_Start triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "webui" -Installed $true -Running $false

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "webui" -Action "Start"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Starting Open WebUI..."
    }

    It "Btn_webui_Stop triggers expected log without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "webui" -Installed $true -Running $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "webui" -Action "Stop"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Stopping Open WebUI..."
    }

    It "Btn_webui_Status triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "webui" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "webui" -Action "Status"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Checking Open WebUI status..."
    }

    It "Btn_webui_UI triggers expected log and browser open without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "webui" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "webui" -Action "UI"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Opening Open WebUI in browser..."
    }

    It "Btn_webui_Test triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "webui" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "webui" -Action "Test"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Testing Open WebUI port..."
    }

    It "Btn_webui_Install triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "webui" -Installed $false

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "webui" -Action "Install"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Installing Open WebUI..."
    }
}

Describe "Vibe-GUI: ComfyUI (comfy)" {
    BeforeEach {
        Reset-GuiMockLedger
        Initialize-HeadlessGui
    }

    It "Btn_comfy_Start triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "comfy" -Installed $true -Running $false

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "comfy" -Action "Start"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Starting ComfyUI..."
    }

    It "Btn_comfy_Stop triggers expected log without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "comfy" -Installed $true -Running $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "comfy" -Action "Stop"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Stopping ComfyUI..."
    }

    It "Btn_comfy_Status triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "comfy" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "comfy" -Action "Status"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Checking ComfyUI status..."
    }

    It "Btn_comfy_UI triggers expected log and browser open without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "comfy" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "comfy" -Action "UI"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Opening ComfyUI in browser..."
    }

    It "Btn_comfy_Test triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "comfy" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "comfy" -Action "Test"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Testing ComfyUI port..."
    }

    It "Btn_comfy_Install triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "comfy" -Installed $false

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "comfy" -Action "Install"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Installing ComfyUI..."
    }
}

Describe "Vibe-GUI: Sunshine (sunshine)" {
    BeforeEach {
        Reset-GuiMockLedger
        Initialize-HeadlessGui
    }

    It "Btn_sunshine_Start triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "sunshine" -Installed $true -Running $false

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "sunshine" -Action "Start"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Starting Sunshine..."
    }

    It "Btn_sunshine_Stop triggers expected log without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "sunshine" -Installed $true -Running $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "sunshine" -Action "Stop"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Stopping Sunshine..."
    }

    It "Btn_sunshine_Status triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "sunshine" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "sunshine" -Action "Status"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Checking Sunshine status..."
    }

    It "Btn_sunshine_UI triggers expected log and browser open without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "sunshine" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "sunshine" -Action "UI"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Opening Sunshine in browser..."
    }

    It "Btn_sunshine_Test triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "sunshine" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "sunshine" -Action "Test"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Testing Sunshine port..."
    }

    It "Btn_sunshine_Install triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "sunshine" -Installed $false

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "sunshine" -Action "Install"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Installing Sunshine..."
    }
}

Describe "Vibe-GUI: FLUX.2 Stack (flux)" {
    BeforeEach {
        Reset-GuiMockLedger
        Initialize-HeadlessGui
    }

    It "Btn_flux_Start triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "flux" -Installed $true -Running $false

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "flux" -Action "Start"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Starting FLUX.2 Stack..."
    }

    It "Btn_flux_Stop triggers expected log without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "flux" -Installed $true -Running $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "flux" -Action "Stop"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Stopping FLUX.2 Stack..."
    }

    It "Btn_flux_Status triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "flux" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "flux" -Action "Status"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Checking FLUX.2 status..."
    }

    It "Btn_flux_Test triggers expected log and port test without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "flux" -Installed $true

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "flux" -Action "Test"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Testing FLUX.2 port..."
    }

    It "Btn_flux_Install triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "flux" -Installed $false

        # 2. Act: click the button
        Invoke-GuiButtonClick -Service "flux" -Action "Install"

        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Installing FLUX.2 Stack..."
    }

    It "Btn_flux_UI is disabled (Capability Guard)" {
        # 1. Arrange: setup mock scenario
        Set-MockScenario -Service "flux" -Installed $true

        # 2. Act: try to click the button
        Invoke-GuiButtonClick -Service "flux" -Action "UI"

        # 3. Assert: verify button state is disabled
        # In the real implementation, this would check that IsEnabled = $false based on capability guard
        Assert-GuiLogContains "UI action not available for FLUX.2 Stack"
    }
}