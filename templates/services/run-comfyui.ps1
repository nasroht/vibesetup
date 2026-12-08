# Run ComfyUI engine with logging
$comfyDir = "D:\ComfyUI"
$py = "D:\AI-Models\vibe-image-env\Scripts\python.exe"
$logFile = "C:\Scripts\comfyui.log"

# Direct supervisor entrypoint also fails closed before loading ComfyUI.
& $py (Join-Path $PSScriptRoot 'image_admission.py') --entrypoint 'ComfyUI run-comfyui.ps1' --preempt-llms
if ($LASTEXITCODE -ne 0) {
    throw 'ComfyUI run blocked: coordinated image/guard admission is not accepted.'
}

Set-Location $comfyDir
& $py main.py --listen 0.0.0.0 --port 8188 --enable-cors-header --fast-disk *>> $logFile
