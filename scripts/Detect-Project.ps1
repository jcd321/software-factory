param(
    [Parameter(Mandatory = $true)]
    [string]$ProjectPath
)

$ErrorActionPreference = 'Stop'

$root = (Resolve-Path -LiteralPath $ProjectPath).Path

if (!(Test-Path -LiteralPath $root -PathType Container)) {
    throw 'Ruta de proyecto invalida'
}

$rules = [ordered]@{
    'Android / Gradle' = @(
        'settings.gradle',
        'settings.gradle.kts',
        'android/settings.gradle',
        'android/settings.gradle.kts'
    )
    'JavaScript / TypeScript' = @(
        'package.json',
        'frontend/package.json',
        'backend/package.json'
    )
    'Python' = @(
        'requirements.txt',
        'pyproject.toml',
        'Pipfile',
        'backend/requirements.txt',
        'backend/pyproject.toml'
    )
    'Flutter' = @('pubspec.yaml')
    'Rust' = @('Cargo.toml')
    'Go' = @('go.mod')
    'PHP' = @('composer.json')
    'Java / Maven' = @('pom.xml')
    'Docker' = @(
        'Dockerfile',
        'docker-compose.yml',
        'docker-compose.yaml',
        'compose.yml',
        'compose.yaml'
    )
    'Terraform' = @(
        'main.tf',
        'infra/main.tf',
        'infrastructure/main.tf'
    )
    'Kubernetes' = @('k8s', 'kubernetes')
    'GitHub Actions' = @('.github/workflows')
    'Supabase' = @('supabase/config.toml')
    'Firebase' = @('firebase.json')
}

$technologies = @()

foreach ($technology in $rules.Keys) {

    $matches = @(
        foreach ($marker in $rules[$technology]) {
            if (Test-Path -LiteralPath (
                Join-Path $root $marker
            )) {
                $marker
            }
        }
    )

    if ($matches.Count -gt 0) {
        $technologies += [pscustomobject]@{
            Technology = $technology
            Evidence = $matches
        }
    }
}

$dotnet = @(
    Get-ChildItem -LiteralPath $root -File |
    Where-Object {
        $_.Extension -in '.sln', '.slnx', '.csproj', '.fsproj'
    }
)

if ($dotnet.Count -gt 0) {
    $technologies += [pscustomobject]@{
        Technology = '.NET'
        Evidence = @($dotnet.Name)
    }
}

[pscustomobject]@{
    ProjectName = Split-Path $root -Leaf
    ProjectPath = $root
    GitRepository = Test-Path -LiteralPath (
        Join-Path $root '.git'
    )
    ExistingAgents = Test-Path -LiteralPath (
        Join-Path $root '.opencode/agents'
    )
    ExistingConfig = Test-Path -LiteralPath (
        Join-Path $root 'opencode.json'
    )
    Technologies = $technologies
    DefaultMode = 'AUDIT_READ_ONLY'
}