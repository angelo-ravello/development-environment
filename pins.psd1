# Downloads this repo pins outside mise: an exact version, the URL of that
# version's asset and its SHA-256. Install-PinnedZip (lib/common.ps1)
# refuses a file whose hash differs, so a replaced or tampered asset never
# gets extracted. Read with Get-Pin -Name <key>.
#
# To bump one: pick the new release, download the asset, check its hash
# against the one the publisher shows (GitHub lists a sha256 digest per
# release asset), then update Version, Url and Sha256 together.
@{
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
