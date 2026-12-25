$env:GOOS = 'windows'
$env:GOARCH = 'amd64'
Push-Location $PSScriptRoot
try {
    go build -ldflags="-H windowsgui -s -w" -o ThinkBookModeTray.exe main.go
    if ($LASTEXITCODE) { throw 'Build failed' }
} finally { Pop-Location }
