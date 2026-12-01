[CmdletBinding(SupportsShouldProcess = $true,
    ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory = $true)]
    [string]$ProjectPath
)

$ErrorActionPreference = 'Stop'

$root = (Resolve-Path -LiteralPath $ProjectPath).Path
$factory = $PSScriptRoot

& (Join-Path $factory 'Test-Factory.ps1') -ProjectPath $root

$manifest = Get-Content -LiteralPath (
    Join-Path $root '.softwarefactory/install-manifest.json'
) -Raw | ConvertFrom-Json

if ($manifest.mode -ne 'AUDIT_READ_ONLY' -or
    $manifest.version -ne '0.1.0-preview') {
    throw 'Modo o version no compatible'
}

$names = @(
    'engineering-lead.md',
    'planner.md',
    'implementer.md',
    'reviewer.md'
)

$changes = @()

foreach ($name in $names) {

    $source = Join-Path $factory "templates/agents/$name"
    $target = Join-Path $root ".opencode/agents/$name"

    foreach ($file in @($source, $target)) {

        if (!(Test-Path -LiteralPath $file -PathType Leaf)) {
            throw "Archivo faltante: $file"
        }

        $item = Get-Item -LiteralPath $file -Force

        while ($null -ne $item) {
            if ($item.Attributes -band
                [IO.FileAttributes]::ReparsePoint) {
                throw "Enlace no permitido: $($item.FullName)"
            }

            if ($item -is [IO.FileInfo]) {
                $item = $item.Directory
            } else {
                $item = $item.Parent
            }
        }
    }

    if ((Get-FileHash -LiteralPath $source).Hash -ne
        (Get-FileHash -LiteralPath $target).Hash) {

        $changes += [pscustomobject]@{
            Name = $name
            Source = $source
            Target = $target
        }
    }
}

if ($changes.Count -eq 0) {
    Write-Host 'Los agentes ya coinciden con las plantillas'
    return
}

$changes | Select-Object Name

if (!$PSCmdlet.ShouldProcess(
    $root,
    'Replace listed agent profiles after backup'
)) {
    return
}

$backup = Join-Path $env:LOCALAPPDATA (
    'SoftwareFactory\update-' +
    [guid]::NewGuid().ToString()
)

New-Item -ItemType Directory -Path $backup |
    Out-Null

foreach ($change in $changes) {

    $destination = Join-Path $backup $change.Name

    Copy-Item -LiteralPath $change.Target `
        -Destination $destination

    if ((Get-FileHash -LiteralPath $destination).Hash -ne
        (Get-FileHash -LiteralPath $change.Target).Hash) {
        throw 'Error verificando respaldo'
    }
}

try {

    foreach ($change in $changes) {
        Copy-Item -LiteralPath $change.Source `
            -Destination $change.Target -Force

        Write-Host "[ACTUALIZADO] $($change.Name)"
    }

    & (Join-Path $factory 'Test-Factory.ps1') `
        -ProjectPath $root

} catch {

    foreach ($change in $changes) {
        Copy-Item -LiteralPath (
            Join-Path $backup $change.Name
        ) -Destination $change.Target -Force
    }

    throw
}

Write-Host "`nAGENTES ACTUALIZADOS" -ForegroundColor Green
Write-Host "Respaldo: $backup"
Write-Host 'Validacion operativa: PENDIENTE'