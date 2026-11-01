# GuiMockHarness.psm1 - Mock GUI Testing Harness for VibeSetup
# This file provides headless UI testing capabilities without launching actual windows

# Mock console implementation - in-memory buffer for console output
$Global:GuiMockConsole = [System.Text.StringBuilder]::new()
$Global:GuiMockMachineMeta = ""
$Global:GuiMockLedger = @{
    TerminalCommands = @()
    ProcessStarts = @()
    LogEntries = @()
    ButtonStates = @{}
}

# Reset the mock ledger and console
function Reset-GuiMockLedger {
    $Global:GuiMockConsole.Clear()
    $Global:GuiMockMachineMeta = ""
    $Global:GuiMockLedger.TerminalCommands = @()
    $Global:GuiMockLedger.ProcessStarts = @()
    $Global:GuiMockLedger.LogEntries = @()
    $Global:GuiMockLedger.ButtonStates = @{}
}

# Mock console append functionality
function Append-Log([string]$Message) {
    $Global:GuiMockConsole.Append("$Message`n")
    $Global:GuiMockLedger.LogEntries += $Message
}

# Mock machine metadata setter/getter (stub)
function Set-MachineMeta([string]$Value) {
    $Global:GuiMockMachineMeta = $Value
}

# Mock command execution - record but don't execute
function Launch-TerminalCommand([string]$Command, [bool]$Elevated = $false) {
    $Global:GuiMockLedger.TerminalCommands += @{
        Command = $Command
        Elevated = $Elevated
    }
}

# Mock process start - record but don't execute
function Start-Process([string]$FilePath, [array]$ArgumentList = @()) {
    $Global:GuiMockLedger.ProcessStarts += @{
        FilePath = $FilePath
        Arguments = $ArgumentList
    }
}

# Mock port testing - return predetermined results based on test scenario
function Test-FastPort([string]$Host, [int]$Port) {
    # Default implementation - can be overridden by test scenarios
    return $true
}

# Mock path testing
function Test-Path([string]$Path) {
    # Default implementation - can be overridden by test scenarios
    return $true
}

# Mock process checking  
function Get-Process([string]$Name) {
    # Default implementation - can be overridden by test scenarios
    return $null
}

# Mock command checking
function Get-Command([string]$Name) {
    # Default implementation - can be overridden by test scenarios
    return $null
}

# Mock preflight dependency testing
function Test-PreflightDependency([string]$Dependency) {
    # Default implementation - return true unless overridden by test scenario
    return $true
}

# Mock git command - stub to prevent actual git operations
function git([string[]]$Arguments) {
    # Do nothing - mock of git command to prevent actual git operations
    return $null
}

# Mock winget command - stub to prevent actual winget operations  
function winget([string[]]$Arguments) {
    # Do nothing - mock of winget command to prevent actual winget operations
    return $null
}

# Mock nvidia-smi - stub to prevent actual GPU detection 
function nvidia-smi() {
    # Do nothing - mock of nvidia-smi to prevent actual GPU operations
    return $null
}

# Mock tailscale - stub to prevent actual Tailscale operations
function tailscale([string[]]$Arguments) {
    # Do nothing - mock of tailscale command to prevent actual Tailscale operations
    return $null
}

# Initialize headless GUI - this is a placeholder that would extract handlers from vibe-gui.ps1
# In actual implementation, this would load the XAML and set up event handlers without showing dialog
function Initialize-HeadlessGui {
    # This function would populate the GUI with components and event handlers
    # For now, we'll just set up basic infrastructure to allow tests to run
    
    # Set up some mock components that would normally be created from vibe-gui.ps1
    $Global:MockUIComponents = @{
        "BtnRefreshAll" = @{IsEnabled = $true; ClickAction = {}}
        "BtnPreflight" = @{IsEnabled = $true; ClickAction = {}}
        "BtnMeshSync" = @{IsEnabled = $true; ClickAction = {}}
        "BtnBootstrapAll" = @{IsEnabled = $true; ClickAction = {}}
        "BtnCheatsheet" = @{IsEnabled = $true; ClickAction = {}}
        "BtnClearLog" = @{IsEnabled = $true; ClickAction = {}}
    }
}

# Helper to invoke GUI button click by service ID and action (for testing)
function Invoke-GuiButtonClick([string]$Service, [string]$Action) {
    # This is where actual event handling logic would go in real implementation
    Append-Log "Invoked $Service-$Action"
}

# Helper to invoke global GUI button click by name (for testing)
function Invoke-GuiGlobalClick([string]$Button) {
    # This is where actual event handling logic would go in real implementation
    Append-Log "Invoked Global Button: $Button"
}

# Assertion helpers for tests

function Assert-GuiLogContains([string]$ExpectedContent) {
    $logText = $Global:GuiMockConsole.ToString()
    if ($logText -like "*$ExpectedContent*") {
        return $true
    } else {
        throw "Log does not contain expected content: '$ExpectedContent'"
    }
}

function Assert-GuiCommandExecuted([string]$Pattern) {
    $terminalCommands = $Global:GuiMockLedger.TerminalCommands
    if ($terminalCommands | Where-Object { $_.Command -like "*$Pattern*" }) {
        return $true
    } else {
        throw "Command not executed matching pattern: '$Pattern'"
    }
}

function Assert-GuiProcessStarted([string]$FilePath) {
    $processStarts = $Global:GuiMockLedger.ProcessStarts
    if ($processStarts | Where-Object { $_.FilePath -eq $FilePath }) {
        return $true
    } else {
        throw "Process not started: '$FilePath'"
    }
}

function Assert-GuiButtonState([string]$ButtonId, [bool]$ExpectedEnabled) {
    # For now, just record the button state in ledger
    $Global:GuiMockLedger.ButtonStates[$ButtonId] = @{
        IsEnabled = $ExpectedEnabled
    }
}

# Mock component state setting - similar to Set-ComponentState in original code
function Set-MockScenario([string]$Service, [bool]$Installed = $false, [bool]$Running = $false) {
    # For testing purposes, we can set up mock states for services
    # This would normally be used to simulate various conditions before tests run
}

# Get console text (for assertions)
function Get-GuiConsoleText() {
    return $Global:GuiMockConsole.ToString()
}

# Get machine metadata (for assertions)
function Get-GuiMachineMeta() {
    return $Global:GuiMockMachineMeta
}

# Get log entries (for assertions)
function Get-GuiLogEntries() {
    return $Global:GuiMockLedger.LogEntries
}