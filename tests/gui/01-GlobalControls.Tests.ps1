# 01-GlobalControls.Tests.ps1 - Test suite for Global System Control & Toolbar Buttons
# This file tests the 6 global toolbar buttons as specified in Milestone 1

Describe "Vibe-GUI: Global System Controls" {
    BeforeEach {
        Reset-GuiMockLedger
        Initialize-HeadlessGui
    }

    # Test 1.1 BtnRefreshAll
    It "BtnRefreshAll triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        # No special setup needed for this test
        
        # 2. Act: click the button
        Invoke-GuiGlobalClick -Button "BtnRefreshAll"
        
        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Starting system scan across all 18 components..."
        # Verify that machine metadata was updated
        Get-GuiMachineMeta | Should -Not -BeNullOrEmpty
    }

    # Test 1.2 BtnPreflight  
    It "BtnPreflight triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        # No special setup needed for this test
        
        # 2. Act: click the button
        Invoke-GuiGlobalClick -Button "BtnPreflight"
        
        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "--- SYSTEM PREFLIGHT & TOPOLOGY AUDIT ---"
    }

    # Test 1.3 BtnMeshSync
    It "BtnMeshSync triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        # No special setup needed for this test
        
        # 2. Act: click the button
        Invoke-GuiGlobalClick -Button "BtnMeshSync"
        
        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Running vibe-sync in Windows Terminal..."
        Assert-GuiCommandExecuted -Pattern "vibe-sync.ps1"
    }

    # Test 1.4 BtnBootstrapAll
    It "BtnBootstrapAll triggers expected log and command without real execution" {
        # 1. Arrange: setup mock scenario
        # No special setup needed for this test
        
        # 2. Act: click the button
        Invoke-GuiGlobalClick -Button "BtnBootstrapAll"
        
        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Launching full node bootstrap (bootstrap.ps1)..."
        # Should record elevated command in the ledger
        $Global:GuiMockLedger.TerminalCommands | Should -Not -BeNullOrEmpty
    }

    # Test 1.5 BtnCheatsheet
    It "BtnCheatsheet triggers expected log and process start without real execution" {
        # 1. Arrange: setup mock scenario
        # No special setup needed for this test
        
        # 2. Act: click the button
        Invoke-GuiGlobalClick -Button "BtnCheatsheet"
        
        # 3. Assert: verify ledger and console output
        Assert-GuiLogContains "Opening Catppuccin Cheatsheet..."
        Assert-GuiProcessStarted -FilePath "C:\Scripts\cheatsheet.html"
    }

    # Test 1.6 BtnClearLog
    It "BtnClearLog clears console output" {
        # 1. Arrange: setup mock scenario with some content
        Append-Log "Some test log entry"
        
        # 2. Act: click the button
        Invoke-GuiGlobalClick -Button "BtnClearLog"
        
        # 3. Assert: verify console is cleared
        Get-GuiConsoleText | Should -BeNullOrEmpty
    }
}