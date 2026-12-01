param(
    [Parameter(Mandatory = $true)]
    [string]$ProjectPath
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectPath).Path
$manifest = Join-Path $root '.softwarefactory\install-manifest.json'

if (!(Test-Path -LiteralPath $manifest -PathType Leaf)) {
    throw 'Software Factory no esta instalada'
}

$data = Get-Content -LiteralPath $manifest -Raw |
    ConvertFrom-Json

$expected = @(
    '.opencode/agents/engineering-lead.md',
    '.opencode/agents/planner.md',
    '.opencode/agents/implementer.md',
    '.opencode/agents/reviewer.md',
    'opencode.json',
    '.softwarefactory/project.json',
    '.softwarefactory/CONTEXT.md',
    '.softwarefactory/install-manifest.json'
)

foreach ($file in $expected) {
    if ($file -notin @($data.files)) {
        throw "Archivo no registrado: $file"
    }

    if (!(Test-Path -LiteralPath (
        Join-Path $root $file
    ) -PathType Leaf)) {
        throw "Archivo faltante: $file"
    }

    Write-Host "[OK] $file" -ForegroundColor Green
}

$config = Get-Content -LiteralPath (
    Join-Path $root 'opencode.json'
) -Raw | ConvertFrom-Json

if ($config.default_agent -ne 'engineering-lead') {
    throw 'Agente predeterminado inesperado'
}

if ($config.share -ne 'disabled') {
    throw 'Comparticion no desactivada'
}

if ($config.permission.edit -ne 'deny' -or
    $config.permission.bash -ne 'deny') {
    throw 'Permisos globales inesperados'
}

Push-Location $root
try {
    opencode agent list | Out-Null

    if ($LASTEXITCODE -ne 0) {
        throw 'Configuracion OpenCode invalida'
    }
} finally {
    Pop-Location
}

Write-Host "`nINSTALACION ESTRUCTURAL VERIFICADA" `
    -ForegroundColor Green

Write-Host "Version: $($data.version)"
Write-Host "Modo registrado: $($data.mode)"
Write-Host 'Validacion efectiva de seguridad: PENDIENTE'