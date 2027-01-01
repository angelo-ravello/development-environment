# Verified downloads for the tools this repo installs outside mise.
#
# WHICH version to install is NOT chosen here: it is the Key in
# defaults.properties (GIT__VERSION=...), overridable per machine in
# application.properties like every other tool version. This file only
# lists, per version, the URL of its asset and the asset's SHA-256, so a
# replaced or tampered file is refused (Save-PinnedDownload,
# lib/common.ps1). A version that is not listed here fails the install:
# nothing is ever downloaded without a known hash. An empty value in the
# properties means the newest version listed here. Read with Get-Pin.
#
# To move to a new version: add it under Versions (keep the old one while
# machines may still pin it), take its asset's sha256 digest from the
# GitHub release page (GitHub lists one per asset) and check a download
# against it, then change the Key in defaults.properties.
#
# Fields: Key (the properties key), Platform (all | windows | linux, default
# all: where the version is compared and installed), SelfUpdates ($true =
# the tool moves to any version itself, verified by its own updater, so an
# unlisted version is only refused for a fresh download), Versions
# (version -> @{ Url; Sha256 }).
@{
  # PowerShell 7 itself, portable, installed by prereq.ps1 (PwshWindows, the
  # win-x64 zip) and prereq.sh (PwshLinux, the linux-x64 tarball) into
  # <InstallDir>/pwsh7; both entries share PWSH__VERSION. LTS releases only
  # (7.6 = .NET 10 LTS, supported until 2028-11-14). prereq.sh cannot read
  # PowerShell data files, so it parses THESE TWO BLOCKS line by line: keep
  # each version as `'<version>' = @{` followed by `Url = '...'` and
  # `Sha256 = '...'` on their own lines.
  PwshWindows = @{
    Key      = 'PWSH__VERSION'
    Platform = 'windows'
    Versions = @{
      '7.6.11' = @{
        Url    = 'https://github.com/PowerShell/PowerShell/releases/download/v7.6.11/PowerShell-7.6.11-win-x64.zip'
        Sha256 = '6be9b24d7675e053209e4c7a388f01524d95c8eb083523b45ee40523d91a463a'
      }
    }
  }
  PwshLinux = @{
    Key      = 'PWSH__VERSION'
    Platform = 'linux'
    Versions = @{
      '7.6.11' = @{
        Url    = 'https://github.com/PowerShell/PowerShell/releases/download/v7.6.11/powershell-7.6.11-linux-x64.tar.gz'
        Sha256 = '8c0150127a24e1d2058b725d205fde9c64217934f9ff7bb1b5e14ccc68a2d798'
      }
    }
  }

  # Git for Windows, portable self-extracting archive (git/install.ps1).
  # Extracted with its own -y -o<dir> switches. A PortableGit already in
  # <InstallDir>/git at another version is replaced by this one; a git
  # installed some other way is left alone (the status shows DRIFT).
  # Version = the asset's numbering: git 2.56.1.windows.2 -> 2.56.1.2.
  # Windows only: Linux git comes from apt.
  PortableGit = @{
    Key      = 'GIT__VERSION'
    Platform = 'windows'
    Versions = @{
      '2.56.1.2' = @{
        Url    = 'https://github.com/git-for-windows/git/releases/download/v2.56.1.windows.2/PortableGit-2.56.1.2-64-bit.7z.exe'
        Sha256 = '61c3b2828a05e801c8b0f70abfd6df3d8af8c25dfd117d96aadb28f6f326f391'
      }
    }
  }

  # mise itself (mise/install.ps1). The version applies on both OSes: a new
  # Windows machine gets this zip; an existing mise on either OS is moved to
  # it with `mise self-update <version>` (verifies the release signature,
  # so any version works there, listed or not); a new Linux machine runs
  # mise.run with MISE_VERSION=v<version> (checks SHASUMS256.txt). Url/Sha256
  # are the Windows x64 zip.
  Mise = @{
    Key         = 'MISE__VERSION'
    SelfUpdates = $true
    Versions = @{
      '2026.12.9' = @{
        Url    = 'https://github.com/jdx/mise/releases/download/v2026.12.9/mise-v2026.12.9-windows-x64.zip'
        Sha256 = '5d4c9f31c490fbee0cd7490927d3da95005c2783969faf6b55321c0c636340a6'
      }
    }
  }

  # JetBrainsMono Nerd Font (fonts/install.ps1, only while the Regular face
  # is not installed).
  NerdFont = @{
    Key      = 'FONTS__VERSION'
    Versions = @{
      '3.5.1' = @{
        Url    = 'https://github.com/ryanoasis/nerd-fonts/releases/download/v3.5.1/JetBrainsMono.zip'
        Sha256 = 'fab782a66f7d3019da64f6572db9fc5d3a4bcb19f9fa13e2d8a62e3693d6396e'
      }
    }
  }

  # WinLibs GCC + MinGW-w64 (https://winlibs.com, listed on mingw-w64.org's
  # downloads page). The C/C++ compiler for Rust's x86_64-pc-windows-gnu
  # toolchain (crates with C code: ring, rquickjs, ...). MSVCRT build, NOT
  # UCRT: the windows-gnu target links against msvcrt, and mixing runtimes
  # breaks the link. posix threads, SEH, without the LLVM/Clang extras.
  WinLibs = @{
    Key      = 'RUST__WINLIBS_VERSION'
    Platform = 'windows'
    Versions = @{
      '16.2.0-mingw-w64msvcrt-14.0.0-r3' = @{
        Url    = 'https://github.com/brechtsanders/winlibs_mingw/releases/download/16.2.0posix-23.1.3-14.0.0-msvcrt-r3/winlibs-x86_64-posix-seh-gcc-16.2.0-mingw-w64msvcrt-14.0.0-r3.zip'
        Sha256 = '62af32ea58acdea1318ea5dd8eb7017eaee694dd40b269d52a59c769dcfefb82'
      }
    }
  }

  # Visual Studio Build Tools, FIXED-VERSION bootstrapper (rust/install.ps1,
  # only when RUST__BUILD_TOOLS picks MSVC and it must be installed). LTSC
  # channel: only fixes, longer support. Taken from the "Fixed-version
  # Bootstrappers" table of learn.microsoft.com/visualstudio/releases/2026/
  # release-history; the 64-hex segment of each URL is the file's SHA-256
  # (checked on 18.11.6), and the file's ProductVersion reads "18.11.6 LTSC".
  # The bootstrapper downloads its signed payloads from Microsoft at install
  # time; its Authenticode signature is checked as well.
  MsvcBuildTools = @{
    Key      = 'RUST__MSVC_VERSION'
    Platform = 'windows'
    Versions = @{
      '18.11.6' = @{
        Url    = 'https://download.visualstudio.microsoft.com/download/pr/de74b263-d0cb-4b5f-a2d9-5dd359f70ac4/c37050f44beef8cd016bf7007e10933940da3fc76bcb34d9a509fe26faba66cb/vs_BuildTools.exe'
        Sha256 = 'c37050f44beef8cd016bf7007e10933940da3fc76bcb34d9a509fe26faba66cb'
      }
    }
  }
}
