#!/usr/bin/env bash
set -euo pipefail

: "${UPSTREAM_TAG:?UPSTREAM_TAG is required}"

if [[ ! "$UPSTREAM_TAG" =~ ^rust-v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Unsupported upstream tag: $UPSTREAM_TAG" >&2
    exit 1
fi

script_dir="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
repo_root="$(CDPATH= cd -- "$script_dir/../.." && pwd)"
target="i686-unknown-linux-musl"
tool_root="${RUNNER_TEMP:-$repo_root/.tmp}/codex-i386-tools"
target_dir="${CARGO_TARGET_DIR:-$repo_root/codex-rs/target}"
out_dir="${OUT_DIR:-$repo_root/dist}"
zig="${ZIG:-$(command -v zig)}"
cc="$script_dir/i686-linux-musl-gcc"
cxx="$script_dir/i686-linux-musl-g++"
atomic_shim="$tool_root/i686-atomic-shim.o"

cargo_version="$(sed -n -E 's/^version = "([^"]+)"/\1/p' "$repo_root/codex-rs/Cargo.toml" | head -n 1)"
if [[ "rust-v$cargo_version" != "$UPSTREAM_TAG" ]]; then
    echo "Cargo version $cargo_version does not match $UPSTREAM_TAG" >&2
    exit 1
fi

mkdir -p "$tool_root" "$out_dir"
"$zig" cc -target x86-linux-musl -O2 -c \
    "$script_dir/i686-atomic-shim.c" \
    -o "$atomic_shim"

export CODEX_I386_ZIG="$zig"
export CODEX_I386_ATOMIC_SHIM="$atomic_shim"
export CC_i686_unknown_linux_musl="$cc"
export CXX_i686_unknown_linux_musl="$cxx"
export CC_I686_UNKNOWN_LINUX_MUSL="$cc"
export CXX_I686_UNKNOWN_LINUX_MUSL="$cxx"
export CARGO_TARGET_I686_UNKNOWN_LINUX_MUSL_LINKER="$cc"
export CARGO_TARGET_I686_UNKNOWN_LINUX_MUSL_RUSTFLAGS="-C target-feature=+crt-static"
export CARGO_TARGET_DIR="$target_dir"
export CARGO_PROFILE_RELEASE_DEBUG=none
export CARGO_PROFILE_RELEASE_STRIP=symbols
export CARGO_PROFILE_RELEASE_OPT_LEVEL=z
export CARGO_PROFILE_RELEASE_LTO=fat
export CARGO_PROFILE_RELEASE_CODEGEN_UNITS=1
export CARGO_PROFILE_RELEASE_PANIC=abort
export AWS_LC_SYS_NO_JITTER_ENTROPY=1
export AWS_LC_SYS_NO_JITTER_ENTROPY_I686_UNKNOWN_LINUX_MUSL=1

rustup target add "$target"

cd "$repo_root/codex-rs"
cargo build --release --target "$target" -p codex-cli --bin codex
if [[ "$(uname -s)" == Linux ]]; then
    cargo test --locked --target "$target" -p codex-linux-sandbox \
        x86_network_seccomp_bypass_succeeds
fi

binary="$target_dir/$target/release/codex"
binary_description="$(file "$binary")"
printf '%s\n' "$binary_description"
printf '%s\n' "$binary_description" | grep -q 'ELF 32-bit LSB'
printf '%s\n' "$binary_description" | grep -Eq 'Intel (80386|i386)'
printf '%s\n' "$binary_description" | grep -q 'statically linked'

stage_root="$out_dir/stage"
stage="$stage_root/codex-linux-i386-musl"
rm -rf "$stage_root"
mkdir -p "$stage"
install -m 0755 "$binary" "$stage/codex"
printf 'upstream_tag=%s\ntarget=%s\ndistribution=Alpine Linux 3.24\nprofile=release,opt-level=z,lto=fat,codegen-units=1,panic=abort,strip=symbols\nrustc=%s\nzig=%s\n' \
    "$UPSTREAM_TAG" \
    "$target" \
    "$(rustc --version)" \
    "$($zig version)" \
    > "$stage/I386-BUILD.txt"

archive="$out_dir/codex-${UPSTREAM_TAG}-i386-alpine-3.24.tar.gz"
rm -f "$archive" "$archive.sha256"
tar -C "$stage_root" -czf "$archive" codex-linux-i386-musl
(
    cd "$out_dir"
    sha256sum "$(basename "$archive")" > "$(basename "$archive").sha256"
)
rm -rf "$stage_root"
