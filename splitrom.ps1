param(
    [Parameter(Mandatory=$false)]
    [ValidateSet("split","verify","both")]
    [string]$action,

    [switch]$help,

    [string]$romfile = "tos.img",

    [ValidateSet("2","6")]
    [string]$eproms,

    [string]$outdir
)

function Get-Usage {
    Write-Host ""
    Write-Host "Usage: .\splitrom.ps1 -action <command> [-romfile <file>] [-eproms 2|6] [-outdir <dir>] [-help]"
    Write-Host ""
    Write-Host "Available commands:"
    Write-Host "  split   -> Split the ROM into HI/LO files according to EPROM count"
    Write-Host "  verify  -> Recombine the files and compare with the original ROM"
    Write-Host "  both    -> Perform split and then verify"
    Write-Host ""
    Write-Host "Options:"
    Write-Host "  -romfile <file> -> Input ROM file (default: tos.img)"
    Write-Host "  -eproms <2|6>   -> Force EPROM count (default: auto-detect)"
    Write-Host "  -outdir <dir>   -> Output directory (default: current directory)"
    Write-Host "  -help           -> Show this help"
    Write-Host ""
    Write-Host "Examples:"
    Write-Host "  .\splitrom.ps1 -action split -outdir C:\EPROMs"
    Write-Host "  .\splitrom.ps1 -action both -romfile TOS206.IMG -eproms 2 -outdir .\output"
    Write-Host ""
}

function Get-ROMSizeInfo {
    param([int]$size)
    switch ($size) {
        196608 { return "192 KB (TOS 1.00/1.02/1.04)" }
        262144 { return "256 KB (some TOS 2.x versions)" }
        524288 { return "512 KB (TOS 2.06, TT TOS, etc.)" }
        1048576 { return "1024 KB (TOS 3.x/4.x Falcon)" }
        default { return "⚠️ Non-standard size ($size bytes)" }
    }
}

function Get-EPROMCount {
    param([int]$size)
    switch ($size) {
        196608  { return "6" }      # 192 KB
        262144  { return "2" }      # 256 KB
        524288  { return "2" }      # 512 KB
        1048576 { return "2" }      # 1024 KB
        default { return "6" }      # fallback: assume 6
    }
}

function Split-ROM {
    $currentDir = (Get-Location).Path
    $romPath = Join-Path $currentDir $romfile
    $outPath = if ($outdir) { (Resolve-Path -LiteralPath $outdir -ErrorAction SilentlyContinue) } else { $currentDir }

    if (-not $outPath) {
        New-Item -ItemType Directory -Path $outdir -Force | Out-Null
        $outPath = (Resolve-Path $outdir).Path
    }

    if (-not (Test-Path $romPath)) {
        throw "ROM file $romfile not found in current directory ($currentDir)."
    }

    [byte[]]$rom = [IO.File]::ReadAllBytes($romPath)
    $origLen = $rom.Length
    Write-Host "Original size of ${romfile}: $origLen bytes"
    Write-Host ("Detected type: " + (Get-ROMSizeInfo $origLen))

    if (-not $eproms) {
        $script:eproms = Get-EPROMCount $origLen
        Write-Host "Auto-selected EPROM count: $script:eproms"
    } else {
        $script:eproms = $eproms
        Write-Host "Using user-selected EPROM count: $script:eproms"
    }

    # Split into HI/LO lanes
    $hiList = New-Object System.Collections.Generic.List[byte]
    $loList = New-Object System.Collections.Generic.List[byte]

    for ($i=0; $i -lt $rom.Length; $i++) {
        if (($i % 2) -eq 0) { $hiList.Add($rom[$i]) } else { $loList.Add($rom[$i]) }
    }

    [byte[]]$HI = $hiList.ToArray()
    [byte[]]$LO = $loList.ToArray()

    Write-Host "HI lane: $($HI.Length) bytes   LO lane: $($LO.Length) bytes"

    if ($script:eproms -eq "6") {
        function Write-LaneChunks {
            param([byte[]]$lane,[string]$prefix,[string]$dir)
            $numChunks = [math]::Ceiling($lane.Length / 32768)
            for ($k=0; $k -lt $numChunks; $k++) {
                $start = 32768 * $k
                $chunk = New-Object byte[] 32768
                $copyLen = [Math]::Min(32768, $lane.Length - $start)
                if ($copyLen -gt 0) { [Array]::Copy($lane, $start, $chunk, 0, $copyLen) }
                if ($copyLen -lt 32768) {
                    for ($p = $copyLen; $p -lt 32768; $p++) { $chunk[$p] = [byte]0xFF }
                }
                $outFile = Join-Path $dir ("{0}{1}.bin" -f $prefix, $k)
                [IO.File]::WriteAllBytes($outFile, $chunk)
                Write-Host "$($outFile) -> $($chunk.Length) bytes"
            }
        }
        Write-LaneChunks -lane $HI -prefix "HI" -dir $outPath
        Write-LaneChunks -lane $LO -prefix "LO" -dir $outPath
        Write-Host "✅ Split into 6 EPROMs complete. Files saved in $outPath"
    } else {
        function Write-LaneWhole {
            param([byte[]]$lane,[string]$prefix,[string]$dir)
            $paddedSize = [math]::Ceiling($lane.Length / 32768) * 32768
            $chunk = New-Object byte[] $paddedSize
            [Array]::Copy($lane, 0, $chunk, 0, $lane.Length)
            for ($p = $lane.Length; $p -lt $paddedSize; $p++) { $chunk[$p] = [byte]0xFF }
            $outFile = Join-Path $dir ("{0}.bin" -f $prefix)
            [IO.File]::WriteAllBytes($outFile, $chunk)
            Write-Host "$($outFile) -> $($chunk.Length) bytes"
        }
        Write-LaneWhole -lane $HI -prefix "HI" -dir $outPath
        Write-LaneWhole -lane $LO -prefix "LO" -dir $outPath
        Write-Host "✅ Split into 2 EPROMs complete. Files saved in $outPath"
    }
}

function Test-ROM {
    $currentDir = (Get-Location).Path
    $outPath = if ($outdir) { (Resolve-Path -LiteralPath $outdir -ErrorAction SilentlyContinue) } else { $currentDir }

    if (-not $outPath) {
        throw "Output directory not found: $outdir"
    }

    # Infer EPROM count if not set
    if (-not $script:eproms) {
        if (Test-Path (Join-Path $outPath "HI0.bin")) { $script:eproms = "6"; Write-Host "Inferred EPROM count: 6" }
        elseif (Test-Path (Join-Path $outPath "HI.bin")) { $script:eproms = "2"; Write-Host "Inferred EPROM count: 2" }
    }

    if ($script:EPROMs -eq "6") {
        $hiFiles = Get-ChildItem -Path $outPath -Filter "HI*.bin" | Sort-Object Name
        $loFiles = Get-ChildItem -Path $outPath -Filter "LO*.bin" | Sort-Object Name
    } else {
        $hiFiles = Get-ChildItem -Path $outPath -Filter "HI.bin"
        $loFiles = Get-ChildItem -Path $outPath -Filter "LO.bin"
    }

    if ($hiFiles.Count -eq 0 -or $loFiles.Count -eq 0) {
        throw "Missing HI/LO files in $outPath"
    }

    [byte[]]$HI = @()
    [byte[]]$LO = @()
    foreach ($f in $hiFiles) { $HI += [IO.File]::ReadAllBytes($f.FullName) }
    foreach ($f in $loFiles) { $LO += [IO.File]::ReadAllBytes($f.FullName) }

    Write-Host "HI total: $($HI.Length) bytes, LO total: $($LO.Length) bytes"

    [byte[]]$recombined = New-Object byte[] ($HI.Length + $LO.Length)
    $hiIndex = 0
    $loIndex = 0
    for ($i=0; $i -lt $recombined.Length; $i++) {
        if (($i % 2) -eq 0) { $recombined[$i] = $HI[$hiIndex]; $hiIndex++ }
        else { $recombined[$i] = $LO[$loIndex]; $loIndex++ }
    }

    $outFile = Join-Path $outPath "tos_check.img"
    [IO.File]::WriteAllBytes($outFile, $recombined)
    Write-Host "Created $outFile ($($recombined.Length) bytes)"

    $romPath = Join-Path $currentDir $romfile
    if (Test-Path $romPath) {
        [byte[]]$orig = [IO.File]::ReadAllBytes($romPath)
        $minLen = [Math]::Min($orig.Length, $recombined.Length)
        $diffs = 0
        for ($i=0; $i -lt $minLen; $i++) { if ($orig[$i] -ne $recombined[$i]) { $diffs++ } }
        if ($orig.Length -ne $recombined.Length) {
            Write-Host "⚠️ Different sizes (original=$($orig.Length), recombined=$($recombined.Length))"
        }
        if ($diffs -eq 0 -and $orig.Length -eq $recombined.Length) {
            Write-Host "✅ Verification OK: tos_check.img is identical to $romfile"
        } else {
            Write-Host "⚠️ Found $diffs differences in the first $minLen bytes"
        }
    } else {
        Write-Host "Original ROM $romfile not found, only created $outFile"
    }
}

if ($help) {
    Get-Usage
} elseif ($action) {
    switch ($action) {
        "split"  { Split-ROM }
        "verify" { Test-ROM }
        "both"   { Split-ROM; Test-ROM }
    }
} else {
    Get-Usage
}
