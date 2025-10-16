# 🤖 Atari ST SPLITROM utility

This PowerShell script provides a utility to split an Atari ST TOS image into individual files suitable for programming EPROM chips.

## Usage

To use this tool, the following parameters can be specified:

```powershell
Usage: .\splitrom.ps1 -action <command> [-romfile <file>] [-eproms 2|6] [-outdir <dir>] [-help]

Available commands:
    split   -> Split the ROM into HI/LO files according to EPROM count
    verify  -> Recombine the files and compare with the original ROM
    both    -> Perform split and then verify

Options:
    -romfile <file> -> Input ROM file (default: tos.img)
    -eproms <2|6>   -> Force EPROM count (default: auto-detect)
    -outdir <dir>   -> Output directory (default: current directory)
    -help           -> Show this help

Examples:
    .\splitrom.ps1 -action split -outdir C:\EPROMs
    .\splitrom.ps1 -action both -romfile TOS206.IMG -eproms 2 -outdir .\output
```

📦 [Download this repository](https://github.com/thebitculture/splitrom/archive/refs/heads/main.zip)<br/>
👉 [Visit my YouTube channel](https://youtube.com/@thebitculture)
