# Downloads this repo pins outside mise: an exact version, the URL of that
# version's asset and its SHA-256. Save-PinnedDownload (lib/common.ps1)
# refuses a file whose hash differs, so a replaced or tampered asset never
# gets extracted. Read with Get-Pin -Name <key>.
#
# To bump one: pick the new release, download the asset, check its hash
# against the one the publisher shows (GitHub lists a sha256 digest per
# release asset), then update Version, Url and Sha256 together.
@{
  # Git for Windows, portable self-extracting archive (git/install.ps1).
  # Extracted with its own -y -o<dir> switches. A PortableGit already in
  # <InstallDir>/git at another version is replaced by this one; a git
  # installed some other way is left alone (the status shows DRIFT).
  # Version = the asset's numbering: git 2.56.1.windows.2 -> 2.56.1.2.
  # Windows only: Linux git comes from apt.
  PortableGit = @{
    Platform = 'windows'
    Version  = '2.56.1.2'
    Url      = 'https://github.com/git-for-windows/git/releases/download/v2.56.1.windows.2/PortableGit-2.56.1.2-64-bit.7z.exe'
    Sha256   = '61c3b2828a05e801c8b0f70abfd6df3d8af8c25dfd117d96aadb28f6f326f391'
  }

  # mise itself (mise/install.ps1). Version is used on both OSes: a new
  # Windows machine gets this zip; an existing mise on either OS is moved to
  # this version with `mise self-update <Version>` (verifies the release
  # signature); a new Linux machine runs mise.run with MISE_VERSION=v<Version>
  # (checks SHASUMS256.txt). Url/Sha256 are the Windows x64 zip.
  Mise = @{
    Version = '2026.12.9'
    Url     = 'https://github.com/jdx/mise/releases/download/v2026.12.9/mise-v2026.12.9-windows-x64.zip'
    Sha256  = '5d4c9f31c490fbee0cd7490927d3da95005c2783969faf6b55321c0c636340a6'
  }

  # JetBrainsMono Nerd Font (fonts/install.ps1, only while the Regular face
  # is not installed).
  NerdFont = @{
    Version = '3.5.1'
    Url     = 'https://github.com/ryanoasis/nerd-fonts/releases/download/v3.5.1/JetBrainsMono.zip'
    Sha256  = 'fab782a66f7d3019da64f6572db9fc5d3a4bcb19f9fa13e2d8a62e3693d6396e'
  }

  # WinLibs GCC + MinGW-w64 (https://winlibs.com, listed on mingw-w64.org's
  # downloads page). The C/C++ compiler for Rust's x86_64-pc-windows-gnu
  # toolchain (crates with C code: ring, rquickjs, ...). MSVCRT build, NOT
  # UCRT: the windows-gnu target links against msvcrt, and mixing runtimes
  # breaks the link. posix threads, SEH, without the LLVM/Clang extras.
  WinLibs = @{
    Version = '16.2.0-mingw-w64msvcrt-14.0.0-r3'
    Url     = 'https://github.com/brechtsanders/winlibs_mingw/releases/download/16.2.0posix-23.1.3-14.0.0-msvcrt-r3/winlibs-x86_64-posix-seh-gcc-16.2.0-mingw-w64msvcrt-14.0.0-r3.zip'
    Sha256  = '62af32ea58acdea1318ea5dd8eb7017eaee694dd40b269d52a59c769dcfefb82'
  }
}
