[CmdletBinding(SupportsShouldProcess = $true,
    ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory = $true)]
    [string]$ProjectPath
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectPath).Path
$manifest = Join-Path $root '.softwarefactory\install-manifest.json'

if (!(Test-Path -LiteralPath $manifest -PathType Leaf)) {
    throw 'No existe manifiesto de instalacion'
}

$data = Get-Content -LiteralPath $manifest -Raw |
    ConvertFrom-Json

$allowed = @(
    '.opencode/agents/engineering-lead.md',
    '.opencode/agents/planner.md',
    '.opencode/agents/implementer.md',
    '.opencode/agents/reviewer.md',
    'opencode.json',
    '.softwarefactory/project.json',
    '.softwarefactory/CONTEXT.md',
    '.softwarefactory/install-manifest.json'
)

$files = @($data.files)

if ($data.version -ne '0.1.0-preview') {
    throw 'Version no admitida'
}

if ($files.Count -ne $allowed.Count -or
    @($files | Select-Object -Unique).Count -ne $allowed.Count) {
    throw 'Manifiesto inesperado'
}

foreach ($file in $files) {
    if ($file -cnotin $allowed) {
        throw "Ruta no autorizada: $file"
    }
}

# Rechazar enlaces y puntos de reanalisis

foreach ($file in $files) {
    $current = $root

    $parts = $file -split '/'

    foreach ($part in $parts) {
        $current = Join-Path $current $part

        if (Test-Path -LiteralPath $current) {
            $item = Get-Item -LiteralPath $current -Force

            if ($item.Attributes -band
                [IO.FileAttributes]::ReparsePoint) {
                throw "Enlace no autorizado: $current"
            }
        }
    }
}

if (!$PSCmdlet.ShouldProcess(
    $root,
    'Backup and remove registered Factory files'
)) {
    return
}

$backup = Join-Path $env:LOCALAPPDATA (
    'SoftwareFactory\removed-' +
    [guid]::NewGuid().ToString()
)

# Respaldar todos los archivos antes de eliminar

foreach ($file in $files) {
    $source = Join-Path $root $file

    if (!(Test-Path -LiteralPath $source -PathType Leaf)) {
        throw "Archivo faltante: $file"
    }

    $destination = Join-Path $backup $file

    New-Item -ItemType Directory `
        -Path (Split-Path $destination -Parent) `
        -Force | Out-Null

    Copy-Item -LiteralPath $source `
        -Destination $destination

    if ((Get-FileHash $source).Hash -ne
        (Get-FileHash $destination).Hash) {
        throw "Error verificando respaldo: $file"
    }
}

$removed = @()

try {
    foreach ($file in $files) {
        Remove-Item -LiteralPath (
            Join-Path $root $file
        ) -Force

        $removed += $file

        Write-Host "[RETIRADO] $file"
    }
} catch {
    foreach ($file in $removed) {
        Copy-Item -LiteralPath (
            Join-Path $backup $file
        ) -Destination (
            Join-Path $root $file
        )
    }

    throw
}

Write-Host "`nSOFTWARE FACTORY RETIRADA" `
    -ForegroundColor Green

Write-Host "Respaldo: $backup"
Write-Host 'Las carpetas existentes se conservan'