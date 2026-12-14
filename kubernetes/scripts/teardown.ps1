$ErrorActionPreference = "Stop"

$kindPath = "C:\Users\$env:USERNAME\AppData\Local\Microsoft\WinGet\Packages\Kubernetes.kind_Microsoft.Winget.Source_8wekyb3d8bbwe\kind.exe"
$kindCommand = Get-Command kind -ErrorAction SilentlyContinue
if ($kindCommand) {
    $kindExecutable = $kindCommand.Source
} elseif (Test-Path $kindPath) {
    $kindExecutable = $kindPath
} else {
    throw "kind nao encontrado."
}

& $kindExecutable delete cluster --name atdm-dev
