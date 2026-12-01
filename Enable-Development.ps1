[CmdletBinding(SupportsShouldProcess = $true,
    ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory = $true)]
    [string]$ProjectPath,

    [Parameter(Mandatory = $true)]
    [string[]]$AllowedFiles
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectPath).Path
$factory = $PSScriptRoot
$utf8 = New-Object System.Text.UTF8Encoding($false)

& (Join-Path $factory 'Test-Factory.ps1') `
    -ProjectPath $root

$manifestPath = Join-Path $root `
    '.softwarefactory/install-manifest.json'

$manifest = Get-Content -LiteralPath $manifestPath `
    -Raw | ConvertFrom-Json

if ($manifest.mode -ne 'AUDIT_READ_ONLY') {
    throw 'El proyecto no esta en modo auditoria'
}

if ($manifest.version -ne '0.1.0-preview') {
    throw 'Version no compatible'
}

if ($AllowedFiles.Count -eq 0) {
    throw 'Debe indicar archivos autorizados'
}

$approved = @()

foreach ($file in $AllowedFiles) {

    $relative = $file.Replace('\', '/')

    if ($relative -notmatch '^[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)*$' -or
        $relative -match '(^|/)\.\.?(/|$)' -or
        $relative -match '(^|/)\.' -or
        $relative -match '(?i)secret|credential|password|token|keystore|local\.properties' -or
        $relative -match '(?i)\.(pem|key|pfx|p12|jks|env|bat|cmd|ps1|exe|dll)$' -or
        $relative -match '(?i)(^|/)(AGENTS\.md|MEMORY\.md|opencode\.jsonc?)$') {

        throw "Ruta no autorizable: $file"
    }

    $target = Join-Path $root $relative

    if (!(Test-Path -LiteralPath $target -PathType Leaf)) {
        throw "Archivo inexistente: $relative"
    }

    $item = Get-Item -LiteralPath $target -Force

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

    $approved += $relative
}

$approved = @($approved | Sort-Object -Unique)

$agentPath = Join-Path $root `
    '.opencode/agents/implementer.md'

$contextPath = Join-Path $root `
    '.softwarefactory/CONTEXT.md'

$originals = @(
    $agentPath,
    $manifestPath,
    $contextPath
)

foreach ($file in $originals) {
    $item = Get-Item -LiteralPath $file -Force

    while ($null -ne $item) {
        if ($item.Attributes -band
            [IO.FileAttributes]::ReparsePoint) {
            throw 'Enlace no permitido'
        }

        if ($item -is [IO.FileInfo]) {
            $item = $item.Directory
        } else {
            $item = $item.Parent
        }
    }
}

$text = [IO.File]::ReadAllText($agentPath)

$pattern = '(?m)^  edit: deny\r?$'

if ([regex]::Matches($text, $pattern).Count -ne 1) {
    throw 'Perfil Implementer inesperado'
}

$rule = @(
    '  edit:',
    '    "*": deny'
)

foreach ($file in $approved) {
    $rule += ('    "' + $file + '": ask')
}

$updated = [regex]::Replace(
    $text,
    $pattern,
    ($rule -join "`n")
)

$oldInstruction = 'La escritura permanece desactivada hasta que el'
$updated = $updated.Replace(
    $oldInstruction,
    'La escritura requiere aprobacion individual. El'
)

$updated += "`n`n## Authorized supervised scope`n"

foreach ($file in $approved) {
    $updated += "- $file`n"
}

Write-Host "`nARCHIVOS AUTORIZABLES:"
$approved

if (!$PSCmdlet.ShouldProcess(
    $root,
    'Enable supervised editing for listed files'
)) {
    return
}

$backup = Join-Path $env:LOCALAPPDATA (
    'SoftwareFactory\development-' +
    [guid]::NewGuid().ToString()
)

New-Item -ItemType Directory -Path $backup |
    Out-Null

foreach ($file in $originals) {
    Copy-Item -LiteralPath $file -Destination $backup
}

try {
    [IO.File]::WriteAllText(
        $agentPath,
        $updated,
        $utf8
    )

    $manifest.mode = 'SUPERVISED_DEVELOPMENT'

    $manifest | Add-Member `
        -NotePropertyName allowed_files `
        -NotePropertyValue $approved -Force

    [IO.File]::WriteAllText(
        $manifestPath,
        ($manifest | ConvertTo-Json -Depth 10),
        $utf8
    )

    $context = @"
# Software Factory - Project Context

Mode: SUPERVISED_DEVELOPMENT
Autonomous development: NOT_ENABLED

Implementer may edit only individually approved files.
All edits require owner confirmation.
Shell execution remains denied.
Preserve existing functionality.
Do not access secrets or sensitive data.
Do not transmit project data to external providers.
Use PowerShell for builds, tests and Git.
Independent review is required.
Maximum two corrections per task.

Allowed files:
$($approved -join "`n")
"@

    [IO.File]::WriteAllText(
        $contextPath,
        $context,
        $utf8
    )

    Push-Location $root

    try {
        opencode agent list | Out-Null

        if ($LASTEXITCODE -ne 0) {
            throw 'Configuracion no aceptada'
        }
    } finally {
        Pop-Location
    }

} catch {

    foreach ($file in $originals) {
        Copy-Item -LiteralPath (
            Join-Path $backup (Split-Path $file -Leaf)
        ) -Destination $file -Force
    }

    throw
}

Write-Host "`nDESARROLLO SUPERVISADO CONFIGURADO" `
    -ForegroundColor Green

Write-Host "Respaldo: $backup"
Write-Host 'Terminal: DENIED'
Write-Host 'Autonomia: NOT_ENABLED'
Write-Host 'Validacion efectiva de permisos: PENDIENTE'