# Run-GuiTests.ps1 - Master test runner for VibeSetup GUI tests
param(
    [Parameter(Mandatory=$false)]
    [ValidateSet("1","2","3","4","5","All")]
    [string]$Milestone,
    
    [Parameter(Mandatory=$false)]
    [switch]$HarnessCheck,
    
    [Parameter(Mandatory=$false)]
    [switch]$All
)

# Import the mock harness
Import-Module -Name "$PSScriptRoot\GuiMockHarness.psm1" -Force

# Check if we're doing a harness check
if ($HarnessCheck) {
    Write-Host "Checking GUI mock harness..."
    try {
        Reset-GuiMockLedger
        Initialize-HeadlessGui
        Write-Host "✓ GUI mock harness is ready for testing"
        exit 0
    } catch {
        Write-Error "✗ GUI mock harness failed: $_"
        exit 1
    }
}

# If running all tests, execute all milestones
if ($All) {
    Write-Host "Running complete test suite..."
    
    # Run all milestone tests
    for ($i = 1; $i -le 5; $i++) {
        Write-Host "`n--- Running Milestone $i Tests ---"
        . "$PSScriptRoot\Run-GuiTests.ps1" -Milestone $i
        if ($LASTEXITCODE -ne 0) {
            Write-Error "Milestone $i failed"
            exit 1
        }
    }
    
    Write-Host "`n✓ All milestone tests completed successfully"
    exit 0
}

# If specific milestone is specified, run that milestone only
if ($Milestone -ne $null) {
    Write-Host "Running Milestone $Milestone tests..."
    
    # Import the specific test file for this milestone
    $testScript = "$PSScriptRoot\0$Milestone-*.Tests.ps1"
    $testFile = Get-ChildItem -Path $testScript
    
    if ($null -eq $testFile) {
        Write-Error "Test file not found for Milestone $Milestone"
        exit 1
    }
    
    # Run the tests in a separate PowerShell instance to isolate environment
    $testCommand = "pwsh.exe -NoProfile -ExecutionPolicy Bypass -File `"$PSScriptRoot\0$Milestone-*.Tests.ps1`""
    
    try {
        # Execute the test file
        . $testFile.FullName
        
        Write-Host "✓ Milestone $Milestone tests completed successfully"
        exit 0
    } catch {
        Write-Error "✗ Milestone $Milestone tests failed: $_"
        exit 1
    }
}

# If no parameters provided, show help
Write-Host "VibeSetup GUI Test Runner"
Write-Host "Usage:"
Write-Host "  pwsh.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\gui\Run-GuiTests.ps1 -HarnessCheck"
Write-Host "  pwsh.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\gui\Run-GuiTests.ps1 -Milestone 1"
Write-Host "  pwsh.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\gui\Run-GuiTests.ps1 -All"