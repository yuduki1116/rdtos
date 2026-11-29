param(
    [Parameter(Position = 0)]
    [string]$DiskImage = (Join-Path $PSScriptRoot "ubuntu-rdt.qcow2")
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path -LiteralPath $DiskImage -PathType Leaf)) {
    Write-Error "Ubuntu disk image not found: $DiskImage`nPass its path as the first argument, or place it beside this script as ubuntu-rdt.qcow2."
    exit 1
}
$DiskImage = (Resolve-Path -LiteralPath $DiskImage).Path

$qemuPath = $env:RDT_QEMU_EXE
if (-not $qemuPath) {
    $qemuCommand = Get-Command qemu-system-x86_64.exe -ErrorAction SilentlyContinue
    if ($qemuCommand) {
        $qemuPath = $qemuCommand.Source
    }
}
if (-not $qemuPath) {
    $candidates = @(
        "$env:ProgramFiles\qemu\qemu-system-x86_64.exe",
        "$env:ProgramFiles\QEMU\qemu-system-x86_64.exe"
    )
    $qemuPath = $candidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
}
if (-not $qemuPath -or -not (Test-Path -LiteralPath $qemuPath -PathType Leaf)) {
    Write-Error "QEMU was not found. Add qemu-system-x86_64.exe to PATH or set RDT_QEMU_EXE to its full path."
    exit 1
}

function ConvertTo-WindowsArgument([string]$Value) {
    if ($Value -notmatch '[\s"]') {
        return $Value
    }
    $builder = [System.Text.StringBuilder]::new()
    [void]$builder.Append('"')
    $slashes = 0
    foreach ($character in $Value.ToCharArray()) {
        if ($character -eq '\') {
            $slashes++
            continue
        }
        if ($character -eq '"') {
            [void]$builder.Append(('\' * (2 * $slashes + 1)))
            [void]$builder.Append('"')
            $slashes = 0
            continue
        }
        if ($slashes -gt 0) {
            [void]$builder.Append(('\' * $slashes))
            $slashes = 0
        }
        [void]$builder.Append($character)
    }
    if ($slashes -gt 0) {
        [void]$builder.Append(('\' * (2 * $slashes)))
    }
    [void]$builder.Append('"')
    return $builder.ToString()
}

$diskFormat = if ($env:RDT_UBUNTU_DISK_FORMAT) { $env:RDT_UBUNTU_DISK_FORMAT } else { 'qcow2' }
$memoryMb = if ($env:RDT_QEMU_MEMORY_MB) { $env:RDT_QEMU_MEMORY_MB } else { '4096' }
$cpuCount = if ($env:RDT_QEMU_CPUS) { $env:RDT_QEMU_CPUS } else { '4' }
$accelerator = if ($env:RDT_QEMU_ACCEL) { $env:RDT_QEMU_ACCEL } else { 'whpx' }
$driveArgument = "file=$DiskImage,if=virtio,format=$diskFormat"
$qemuArguments = @(
    '-accel', $accelerator,
    '-m', $memoryMb,
    '-smp', $cpuCount,
    '-drive', $driveArgument,
    '-netdev', 'user,id=net0,ipv6=off',
    '-device', 'virtio-net-pci,netdev=net0',
    '-display', 'sdl',
    '-monitor', 'none',
    '-serial', 'none',
    '-no-reboot'
)
$argumentLine = ($qemuArguments | ForEach-Object { ConvertTo-WindowsArgument $_ }) -join ' '
Start-Process -FilePath $qemuPath -ArgumentList $argumentLine -WorkingDirectory (Split-Path -Parent $DiskImage) -WindowStyle Minimized
Write-Host "Ubuntu QEMU started with its window minimized. Restore it to start the sender, then minimize it again."
Write-Host "The VM keeps running while Windows is awake. Windows Sleep pauses QEMU and stops streaming."
Write-Host "QEMU user networking requires outbound UDP; direct hole punching may fail on restrictive or nested NAT."
