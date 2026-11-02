<#
.SYNOPSIS
    Automated provisioner for ComfyUI and Wan 2.1 Video generation stack.
.DESCRIPTION
    Clones ComfyUI, installs required video custom nodes, links shared model paths,
    prepares the PyTorch CUDA environment, and verifies/downloads Wan 2.1 14B models.
.PARAMETER SkipModels
    When specified, sets up ComfyUI and custom nodes without downloading large model weights.
#>

[CmdletBinding()]
param (
    [switch]$SkipModels
)

$ErrorActionPreference = "Stop"

Write-Host "====================================================================" -ForegroundColor Cyan
Write-Host "Sovereign AI Video Engine Provisioning (ComfyUI + Wan 2.1)" -ForegroundColor Cyan
Write-Host "====================================================================" -ForegroundColor Cyan

$ComfyDir = "D:\ComfyUI"
$ModelsDir = "D:\AI-Models"
$VenvPy = "$ModelsDir\vibe-image-env\Scripts\python.exe"

# 1. Ensure Base Directories
Write-Host "--> Verifying target directories..." -ForegroundColor Yellow
if (-not (Test-Path "D:\")) {
    Write-Warning "Drive D:\ not detected. ComfyUI requires large fast storage."
}
New-Item -ItemType Directory -Path $ModelsDir -Force | Out-Null
New-Item -ItemType Directory -Path "$ModelsDir\checkpoints" -Force | Out-Null
New-Item -ItemType Directory -Path "$ModelsDir\upscalers" -Force | Out-Null

# 2. Clone ComfyUI Core
if (-not (Test-Path $ComfyDir)) {
    Write-Host "--> Cloning ComfyUI repository to $ComfyDir..." -ForegroundColor Yellow
    git clone https://github.com/comfyanonymous/ComfyUI.git $ComfyDir
} else {
    Write-Host "ComfyUI repository already present at $ComfyDir." -ForegroundColor Green
}

# 3. Clone / Update Required Video Custom Nodes
$nodesDir = "$ComfyDir\custom_nodes"
New-Item -ItemType Directory -Path $nodesDir -Force | Out-Null

$customNodes = @(
    @{ Name = "ComfyUI-Manager"; Url = "https://github.com/ltdrdata/ComfyUI-Manager.git" },
    @{ Name = "ComfyUI-WanVideoWrapper"; Url = "https://github.com/kijai/ComfyUI-WanVideoWrapper.git" },
    @{ Name = "ComfyUI-VideoHelperSuite"; Url = "https://github.com/Kosinkadink/ComfyUI-VideoHelperSuite.git" },
    @{ Name = "ComfyUI-Custom-Scripts"; Url = "https://github.com/chrisgoringe/ComfyUI-Custom-Scripts.git" },
    @{ Name = "ComfyUI-StoryboardEditor"; Url = "https://github.com/AeroScripts/ComfyUI-StoryboardEditor.git" }
)

foreach ($node in $customNodes) {
    $nodePath = Join-Path $nodesDir $node.Name
    if (-not (Test-Path $nodePath)) {
        Write-Host "--> Installing custom node: $($node.Name)..." -ForegroundColor Yellow
        git clone $node.Url $nodePath
    } else {
        Write-Host "Custom node $($node.Name) is installed." -ForegroundColor Green
    }
}

# 4. Link Shared Model Paths
$extraPathsFile = "$ComfyDir\extra_model_paths.yaml"
if (-not (Test-Path $extraPathsFile)) {
    Write-Host "--> Writing extra_model_paths.yaml..." -ForegroundColor Yellow
    @"
ai_models:
  base_path: D:/AI-Models/
  checkpoints: checkpoints/
  upscale_models: upscalers/
"@ | Set-Content -Path $extraPathsFile -Encoding utf8
}

# 5. Prepare Python Virtual Environment with CUDA Support
if (-not (Test-Path $VenvPy)) {
    Write-Host "--> Creating PyTorch CUDA venv at $ModelsDir\vibe-image-env..." -ForegroundColor Yellow
    if (Get-Command uv -ErrorAction SilentlyContinue) {
        & uv venv "$ModelsDir\vibe-image-env" --python 3.11
        & uv pip install --python $VenvPy torch torchvision torchaudio --index-url https://download.pytorch.org/whl/cu124
        & uv pip install --python $VenvPy -r "$ComfyDir\requirements.txt"
        & uv pip install --python $VenvPy huggingface_hub diffusers accelerate einops transformers sentencepiece
    } else {
        & python -m venv "$ModelsDir\vibe-image-env"
        & $VenvPy -m pip install --upgrade pip
        & $VenvPy -m pip install torch torchvision torchaudio --index-url https://download.pytorch.org/whl/cu124
        & $VenvPy -m pip install -r "$ComfyDir\requirements.txt"
        & $VenvPy -m pip install huggingface_hub diffusers accelerate einops transformers sentencepiece
    }
} else {
    Write-Host "Python environment verified: $VenvPy" -ForegroundColor Green
}

# 6. Wan 2.1 14B Video Weights
$wanDiffusionPath = "$ComfyDir\models\diffusion_models\Wan2_1-I2V-14B-480P_fp8_e4m3fn.safetensors"
$wanTextEncoderPath = "$ComfyDir\models\text_encoders\umt5-xxl-enc-fp8_e4m3fn.safetensors"
$wanVaePath = "$ComfyDir\models\vae\Wan2_1_VAE_bf16.safetensors"

if (-not $SkipModels) {
    New-Item -ItemType Directory -Path "$ComfyDir\models\diffusion_models" -Force | Out-Null
    New-Item -ItemType Directory -Path "$ComfyDir\models\text_encoders" -Force | Out-Null
    New-Item -ItemType Directory -Path "$ComfyDir\models\vae" -Force | Out-Null

    $downloadScript = @"
import os
from huggingface_hub import hf_hub_download

repo = 'Kijai/WanVideo_comfy'

files = [
    ('Wan2_1-I2V-14B-480P_fp8_e4m3fn.safetensors', r'$ComfyDir\models\diffusion_models'),
    ('umt5-xxl-enc-fp8_e4m3fn.safetensors', r'$ComfyDir\models\text_encoders'),
    ('Wan2_1_VAE_bf16.safetensors', r'$ComfyDir\models\vae')
]

for filename, target_dir in files:
    full_path = os.path.join(target_dir, filename)
    if os.path.exists(full_path) and os.path.getsize(full_path) > 1000000:
        print(f'[OK] {filename} already exists ({round(os.path.getsize(full_path) / (1024**3), 2)} GB).')
    else:
        print(f'--> Downloading {filename} from {repo}...')
        downloaded = hf_hub_download(repo_id=repo, filename=filename, local_dir=target_dir)
        print(f'Downloaded to {downloaded}')
"@

    & $VenvPy -c $downloadScript
} else {
    Write-Host "SkipModels specified. Skipping model weight downloads." -ForegroundColor DarkGray
}

# 7. Deploy Scripts to C:\Scripts
$scriptsDir = "C:\Scripts"
New-Item -ItemType Directory -Path $scriptsDir -Force | Out-Null
$RepoRoot = Split-Path -Parent $PSScriptRoot
if (Test-Path "$RepoRoot\templates\services\run-comfyui.ps1") {
    Copy-Item "$RepoRoot\templates\services\run-comfyui.ps1" "$scriptsDir\run-comfyui.ps1" -Force
}
if (Test-Path "$RepoRoot\templates\services\image_admission.py") {
    Copy-Item "$RepoRoot\templates\services\image_admission.py" "$scriptsDir\image_admission.py" -Force
}
if (Test-Path "$RepoRoot\templates\services\start-comfyui.ps1") {
    Copy-Item "$RepoRoot\templates\services\start-comfyui.ps1" "$scriptsDir\start-comfyui.ps1" -Force
}

Write-Host "`nSUCCESS: ComfyUI + Wan 2.1 video generation stack is installed and verified." -ForegroundColor Green
Write-Host "Run 'comfyui' or 'vibe-video' to start the service on http://127.0.0.1:8188" -ForegroundColor Cyan
