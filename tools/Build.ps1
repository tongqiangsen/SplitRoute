[CmdletBinding()]
param([switch]$Refresh,[string]$OutputDirectory)
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
if(!$OutputDirectory){$OutputDirectory=Join-Path $repo 'dist'}
$version=(Get-Content -LiteralPath "$repo\VERSION" -Raw).Trim()
if($version -notmatch '^\d+\.\d+\.\d+(-beta\.\d+)?$'){throw 'Invalid version'}
$runtime=@('Start.cmd','Setup.ps1','app/Common.ps1','app/Monitor.ps1','app/Network.ps1','app/Policy.ps1','app/Restore.ps1')
$release=$runtime+@('VERSION','SHA256.txt','LICENSE','README.md','README_EN.md','CONTRIBUTING.md','SECURITY.md','CHANGELOG.md','docs/operations.md')
function Get-RuntimeManifest {
    foreach($name in $runtime){
        $hash=(Get-FileHash -LiteralPath (Join-Path $repo $name) -Algorithm SHA256).Hash
        "$hash  $name"
    }
}
$lines=@(Get-RuntimeManifest)
if($Refresh){
    [IO.File]::WriteAllText("$repo\SHA256.txt",($lines -join [char]10)+[char]10,[Text.Encoding]::ASCII)
}
if((Compare-Object $lines @(Get-Content -LiteralPath "$repo\SHA256.txt"))){throw 'Runtime checksum mismatch. Review the diff before using -Refresh.'}
& "$repo\tests\Test.ps1"
if(!(Test-Path -LiteralPath $OutputDirectory)){New-Item -ItemType Directory -Path $OutputDirectory | Out-Null}
$archive=Join-Path $OutputDirectory "SplitRoute-v$version-windows-x64.zip"
if((Test-Path -LiteralPath $archive) -or (Test-Path -LiteralPath "$archive.sha256")){throw 'Use an empty output directory. Existing assets are never replaced.'}
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$partial="$archive.$([guid]::NewGuid().ToString('N')).partial"
$zip=[IO.Compression.ZipFile]::Open($partial,[IO.Compression.ZipArchiveMode]::Create)
try{
    foreach($name in $release){
        $path=Join-Path $repo $name
        $entry=$zip.CreateEntry("SplitRoute/$name")
        $entry.LastWriteTime=[DateTimeOffset]::Parse('2000-01-01T00:00:00+00:00')
        $stream=$entry.Open()
        try{
            $bytes=[IO.File]::ReadAllBytes($path)
            $stream.Write($bytes,0,$bytes.Length)
        }finally{$stream.Dispose()}
    }
}finally{$zip.Dispose()}
$zip=[IO.Compression.ZipFile]::OpenRead($partial)
try{
    if($zip.Entries.Count -ne $release.Count){throw 'Unexpected archive size'}
    foreach($name in $release){
        $entry=$zip.GetEntry("SplitRoute/$name")
        $stream=$entry.Open()
        try{
            if((Get-FileHash -InputStream $stream -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath (Join-Path $repo $name)).Hash){throw "Archive differs: $name"}
        }finally{$stream.Dispose()}
    }
}finally{$zip.Dispose()}
[IO.File]::Move($partial,$archive)
$checksum=(Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash
[IO.File]::WriteAllText("$archive.sha256","$checksum  $([IO.Path]::GetFileName($archive))"+[char]10,[Text.Encoding]::ASCII)
Write-Output "$checksum  $archive"
