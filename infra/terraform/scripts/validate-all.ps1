# Usage: powershell -File infra/terraform/scripts/validate-all.ps1
$terraformRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
foreach ($env in @("dev", "stg", "prd")) {
  Write-Host "=== validate $env ===" -ForegroundColor Cyan
  Push-Location (Join-Path $terraformRoot "envs\$env")
  terraform fmt -recursive $terraformRoot
  terraform init -backend=false
  if ($LASTEXITCODE -ne 0) { Pop-Location; exit $LASTEXITCODE }
  terraform validate
  if ($LASTEXITCODE -ne 0) { Pop-Location; exit $LASTEXITCODE }
  Pop-Location
}
Write-Host "All environments validated." -ForegroundColor Green