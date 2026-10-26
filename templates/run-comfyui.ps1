# Run ComfyUI engine with logging
$comfyDir = "D:\ComfyUI"
$py = "D:\AI-Models\vibe-image-env\Scripts\python.exe"
$logFile = "C:\Scripts\comfyui.log"

Set-Location $comfyDir
& $py main.py --listen 0.0.0.0 --port 8188 --enable-cors-header --fast-disk *>> $logFile
