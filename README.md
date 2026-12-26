# S3TC reimplementation

C source of `s3tc.lib`.

## Build

```powershell
tools\setup_toolchain.ps1   # once: Visual C++ 6.0 SP3 from the Internet Archive
.\build.ps1                 # Original\s3tc.lib
```

## Use

The header is `s3_intrf.h`. There are two ways to get the library:

- Add this repository as a submodule and build it.
- Extract `s3tc.zip` from a release: it has `s3tc.lib` and the header.
