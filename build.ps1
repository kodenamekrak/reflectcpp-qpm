git submodule update --init --recursive

if (Test-Path "ndkpath.txt") {
    $ndkPath = (Get-Content "ndkpath.txt" -TotalCount 1).Trim()
    if ($ndkPath) {
        $env:ANDROID_NDK_HOME = $ndkPath
    }
}
if (-not $env:ANDROID_NDK_HOME) {
    Write-Error "ANDROID_NDK_HOME is not set and ndkpath.txt was not found."
    exit 1
}

if (Test-Path "build/debug_libreflectcpp.so") {
    Move-Item -Force -Path build/debug_libreflectcpp.so -Destination build/libreflectcpp.so
}

& cmake -B build -G Ninja -DCMAKE_CXX_STANDARD=20 -DCMAKE_BUILD_TYPE=RelWithDebInfo `
    -DREFLECTCPP_BUILD_SHARED=ON -DREFLECTCPP_JSON=ON -DREFLECTCPP_TOML=ON -DREFLECTCPP_XML=ON -DREFLECTCPP_YAML=ON -DREFLECTCPP_MSGPACK=ON `
    -DVCPKG_INSTALL_OPTIONS="--allow-unsupported" -DVCPKG_TARGET_TRIPLET=arm64-android -DVCPKG_CHAINLOAD_TOOLCHAIN_FILE="$env:ANDROID_NDK_HOME/build/cmake/android.toolchain.cmake" `
    -DANDROID_ABI=arm64-v8a
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

& cmake --build build
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$strip = Get-ChildItem -Path "$env:ANDROID_NDK_HOME/toolchains/llvm/prebuilt" -Directory |
    ForEach-Object { Get-ChildItem -Path (Join-Path $_.FullName "bin") -Filter "llvm-strip*" -File -ErrorAction SilentlyContinue } |
    Select-Object -First 1 -ExpandProperty FullName
if (-not $strip) {
    Write-Error "Could not locate llvm-strip in $env:ANDROID_NDK_HOME"
    exit 1
}

Move-Item -Force -Path build/libreflectcpp.so -Destination build/debug_libreflectcpp.so
& $strip --strip-all -o build/libreflectcpp.so build/debug_libreflectcpp.so
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$stageDir = "build/qpm_include"
if (Test-Path $stageDir) {
    Remove-Item -Recurse -Force $stageDir
}
New-Item -ItemType Directory -Force $stageDir | Out-Null
Copy-Item -Recurse -Force include/* $stageDir
$vcpkgInclude = "build/vcpkg_installed/arm64-android/include"
foreach ($item in @("toml++", "yaml-cpp", "msgpack", "msgpack.h", "pugixml.hpp", "pugiconfig.hpp")) {
    $src = Join-Path $vcpkgInclude $item
    if (Test-Path $src) {
        Copy-Item -Recurse -Force $src $stageDir
    } else {
        Write-Error "Expected vcpkg header path not found: $src"
        exit 1
    }
}