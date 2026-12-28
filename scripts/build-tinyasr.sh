#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TINYASR_REPO="https://github.com/dkaraush/tinyasr.git"
TINYASR_COMMIT="39021c5372df3d311c9968583c60331e03ab097b"
SRC_DIR="$ROOT_DIR/native/tinyasr"
LIB_DIR="$ROOT_DIR/native/lib"
HEADER_DIR="$ROOT_DIR/Sources/CTinyASR/include"
UNIVERSAL=0

for arg in "$@"; do
  case "$arg" in
    --universal)
      UNIVERSAL=1
      ;;
    --help|-h)
      echo "Usage: $0 [--universal]"
      echo "  Clones dkaraush/tinyasr (pinned commit, sparse without 1.36 GB models)"
      echo "  and builds native/lib/libtinyasr.a with --features c-api."
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

command -v git >/dev/null 2>&1 || { echo "Error: git is required." >&2; exit 1; }
command -v cargo >/dev/null 2>&1 || { echo "Error: cargo (Rust) is required. Install via https://rustup.rs" >&2; exit 1; }

mkdir -p "$ROOT_DIR/native" "$LIB_DIR" "$HEADER_DIR"

if [[ ! -d "$SRC_DIR/.git" ]]; then
  echo "==> Sparse-cloning dkaraush/tinyasr (skipping models/)..."
  git clone --filter=blob:none --no-checkout --sparse "$TINYASR_REPO" "$SRC_DIR"
  git -C "$SRC_DIR" sparse-checkout set Cargo.toml LICENSE README.md src include
  git -C "$SRC_DIR" checkout "$TINYASR_COMMIT"
else
  CURRENT_COMMIT="$(git -C "$SRC_DIR" rev-parse HEAD 2>/dev/null || echo "")"
  if [[ "$CURRENT_COMMIT" != "$TINYASR_COMMIT" ]]; then
    echo "==> Updating dkaraush/tinyasr to pinned commit $TINYASR_COMMIT..."
    git -C "$SRC_DIR" sparse-checkout set Cargo.toml LICENSE README.md src include
    git -C "$SRC_DIR" fetch --depth 1 origin "$TINYASR_COMMIT" || git -C "$SRC_DIR" fetch origin
    git -C "$SRC_DIR" checkout "$TINYASR_COMMIT"
  else
    echo "==> Using existing dkaraush/tinyasr checkout at $TINYASR_COMMIT"
  fi
fi

if [[ "$UNIVERSAL" -eq 1 ]]; then
  if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "Error: --universal builds require macOS (lipo)." >&2
    exit 1
  fi
  echo "==> Building universal macOS static library (arm64 + x86_64)..."
  rustup target add aarch64-apple-darwin x86_64-apple-darwin
  (cd "$SRC_DIR" && cargo build --release --features c-api --target aarch64-apple-darwin)
  (cd "$SRC_DIR" && cargo build --release --features c-api --target x86_64-apple-darwin)
  lipo -create \
    "$SRC_DIR/target/aarch64-apple-darwin/release/libtinyasr.a" \
    "$SRC_DIR/target/x86_64-apple-darwin/release/libtinyasr.a" \
    -output "$LIB_DIR/libtinyasr.a"
else
  echo "==> Building libtinyasr.a for host ($(uname -s)/$(uname -m))..."
  cargo build --manifest-path "$SRC_DIR/Cargo.toml" --release --features c-api
  cp "$SRC_DIR/target/release/libtinyasr.a" "$LIB_DIR/libtinyasr.a"
fi

echo "==> Syncing C API headers into Sources/CTinyASR/include/..."
cp "$SRC_DIR/include/tinyasr.h" "$HEADER_DIR/tinyasr.h"
cp "$SRC_DIR/include/tinylid.h" "$HEADER_DIR/tinylid.h"

echo "==> Done: $LIB_DIR/libtinyasr.a ($(du -h "$LIB_DIR/libtinyasr.a" | cut -f1))"
