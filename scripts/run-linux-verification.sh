#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

echo "=== [1/6] Checking libtinyasr.a exported C API symbols ==="
LIB="native/lib/libtinyasr.a"
if [[ ! -f "$LIB" ]]; then
  echo "ERROR: $LIB missing. Run scripts/build-tinyasr.sh first." >&2
  exit 1
fi
SYMBOLS="$(nm -g --defined-only "$LIB")"
REQUIRED_SYMS=(
  tinyasr_version
  tinyasr_load_file
  tinyasr_set_para_file
  tinyasr_free
  tinyasr_chunk_ms
  tinyasr_lang_count
  tinyasr_lang
  tinyasr_set_threads
  tinyasr_set_parallel_for
  tinyasr_session_new
  tinyasr_session_push
  tinyasr_session_finish
  tinyasr_session_lang
  tinyasr_session_set_context
  tinyasr_session_free
  tinyasr_file_new
  tinyasr_file_set_context
  tinyasr_file_push
  tinyasr_file_finish
  tinyasr_file_lang
  tinyasr_file_next
  tinyasr_file_progress
  tinyasr_file_position
  tinyasr_file_free
  tinylid_load
  tinylid_free
  tinylid_num_languages
  tinylid_language
  tinylid_set_threads
  tinylid_set_parallel_for
  tinylid_predict_parallel
  tinylid_detect
  tinylid_set_vad
  tinylid_speech
)
for sym in "${REQUIRED_SYMS[@]}"; do
  if ! grep -q " T ${sym}$" <<<"$SYMBOLS"; then
    echo "ERROR: missing exported symbol: $sym" >&2
    exit 1
  fi
done
echo "Verified all ${#REQUIRED_SYMS[@]} required exported symbols in $LIB."

echo "=== [2/6] Compiling & running C integration test against real models ==="
MODEL_DIR="/tmp/tinyasr-test-models"
mkdir -p "$MODEL_DIR"
for f in en-ru-uk.tzf.gz silero_vad.onnx.gz tinylid.bin.gz tinypar.tpar.gz; do
  if [[ ! -f "$MODEL_DIR/$f" ]]; then
    echo "Downloading $f..."
    curl -fSL -o "$MODEL_DIR/$f.part" "https://huggingface.co/TelegramMessenger/TinyASR/resolve/main/models/$f" \
      || curl -fSL -o "$MODEL_DIR/$f.part" "https://github.com/dkaraush/tinyasr/raw/main/models/$f"
    mv "$MODEL_DIR/$f.part" "$MODEL_DIR/$f"
  fi
done
clang -Wall -Wextra -Werror -O2 \
  -I Sources/CTinyASR/include \
  Sources/CTinyASR/tinyasr_helpers.c \
  Tests/c_integration/test_tinyasr_c_api.c \
  native/lib/libtinyasr.a \
  -lz -lm -lpthread -ldl \
  -o Tests/c_integration/test_tinyasr_c_api
./Tests/c_integration/test_tinyasr_c_api "$MODEL_DIR"
rm -rf "$MODEL_DIR" Tests/c_integration/test_tinyasr_c_api

echo "=== [3/6] Syntax-checking all shell scripts (bash -n) ==="
for shfile in scripts/*.sh; do
  bash -n "$shfile"
  echo "OK: $shfile"
done

echo "=== [4/6] Validating Resources/Info.plist ==="
python3 - <<'PY'
import plistlib
with open("Resources/Info.plist", "rb") as f:
    data = plistlib.load(f)
required = [
    "CFBundleName",
    "CFBundleIdentifier",
    "CFBundleExecutable",
    "CFBundleIconFile",
    "LSMinimumSystemVersion",
    "NSMicrophoneUsageDescription",
]
for k in required:
    assert k in data and data[k], f"Missing Info.plist key: {k}"
print(f"OK: Info.plist valid ({data['CFBundleDisplayName']} v{data['CFBundleShortVersionString']}, min macOS {data['LSMinimumSystemVersion']})")
PY

echo "=== [5/6] Validating Resources/AppIcon-1024.png ==="
python3 - <<'PY'
import struct
with open("Resources/AppIcon-1024.png", "rb") as f:
    sig = f.read(8)
    assert sig == b"\x89PNG\r\n\x1a\n", "Bad PNG signature"
    length, chunk_type = struct.unpack(">I4s", f.read(8))
    assert chunk_type == b"IHDR" and length == 13
    width, height, bit_depth, color_type, comp, flt, interlace = struct.unpack(">IIBBBBB", f.read(13))
    assert (width, height, bit_depth, color_type) == (1024, 1024, 8, 6), (width, height, bit_depth, color_type)
print(f"OK: AppIcon-1024.png valid ({width}x{height}, 8-bit RGBA)")
PY

echo "=== [6/6] Running Swift static audit & remote model filename verification ==="
REMOTE_MODELS="$(gh api repos/dkaraush/tinyasr/contents/models --jq '.[].name')"
REMOTE_MODELS="$REMOTE_MODELS" python3 - <<'PY'
import os
import re
import glob

# 1. Parse C declarations from Sources/CTinyASR/include/*.h
header_text = ""
for h in glob.glob("Sources/CTinyASR/include/*.h"):
    with open(h, "r", encoding="utf-8") as f:
        header_text += f.read() + "\n"

declared = set(re.findall(r"\b((?:tinyasr|tinylid)_[a-z0-9_]+)\s*\(", header_text))
# Also include type names from headers
declared |= set(re.findall(r"\b((?:tinyasr|tinylid)_[a-z0-9_]+)\b", header_text))

swift_files = sorted(glob.glob("Sources/TinyASRStudio/**/*.swift", recursive=True))
test_files = sorted(glob.glob("Tests/TinyASRStudioTests/**/*.swift", recursive=True))
all_swift = swift_files + test_files
assert len(swift_files) >= 15, f"Expected >=15 source Swift files, got {len(swift_files)}"

missing_c_syms = set()
bad_markers = []

def strip_comments_and_strings(src: str) -> str:
    out = []
    i, n = 0, len(src)
    while i < n:
        c = src[i]
        if c == '/' and i + 1 < n and src[i + 1] == '/':
            while i < n and src[i] != '\n':
                i += 1
        elif c == '/' and i + 1 < n and src[i + 1] == '*':
            i += 2
            while i + 1 < n and not (src[i] == '*' and src[i + 1] == '/'):
                if src[i] == '\n':
                    out.append('\n')
                i += 1
            i += 2
        elif c == '"' and i + 2 < n and src[i + 1] == '"' and src[i + 2] == '"':
            i += 3
            while i + 2 < n and not (src[i] == '"' and src[i + 1] == '"' and src[i + 2] == '"'):
                if src[i] == '\n':
                    out.append('\n')
                i += 1
            i += 3
        elif c == '"':
            i += 1
            while i < n and src[i] != '"':
                if src[i] == '\\':
                    i += 2
                else:
                    i += 1
            i += 1
        else:
            out.append(c)
            i += 1
    return ''.join(out)

for path in all_swift:
    with open(path, "r", encoding="utf-8") as f:
        src = f.read()

    # Check unresolved markers
    for pat in [r"\bTODO\b", r"\bFIXME\b", r"\bfatalError\s*\(", r"\bunimplemented\b"]:
        for m in re.finditer(pat, src):
            line = src.count("\n", 0, m.start()) + 1
            bad_markers.append(f"{path}:{line}: matches {pat}")

    # Check brace/paren/bracket balance
    cleaned = strip_comments_and_strings(src)
    stack = []
    pairs = {'{': '}', '(': ')', '[': ']'}
    for ch in cleaned:
        if ch in pairs:
            stack.append(pairs[ch])
        elif ch in pairs.values():
            if not stack or stack[-1] != ch:
                raise AssertionError(f"Unbalanced delimiter '{ch}' in {path}")
            stack.pop()
    if stack:
        raise AssertionError(f"Unclosed delimiters {stack} in {path}")

    # Check every tinyasr_* / tinylid_* reference in code (excluding string keys like "tinyasr.hotkeyPreset")
    for m in re.finditer(r"\b((?:tinyasr|tinylid)_[a-z0-9_]+)\b", cleaned):
        sym = m.group(1)
        if sym not in declared:
            missing_c_syms.add((path, sym))

assert not missing_c_syms, f"Undeclared C symbols referenced in Swift: {missing_c_syms}"
assert not bad_markers, f"Found disallowed markers: {bad_markers}"
print(f"OK: {len(swift_files)} Swift source files + {len(test_files)} test files passed balance, marker, and C-API audits.")

# 2. Verify every pack file & CoreAsset remoteFile matches dkaraush/tinyasr/models/
remote_set = set(os.environ["REMOTE_MODELS"].split())
with open("Sources/TinyASRStudio/Engine/ModelCatalog.swift", "r", encoding="utf-8") as f:
    catalog_src = f.read()

core_files = re.findall(r'case \.\w+: return "([^"]+\.gz)"', catalog_src)
pack_files = [f"{name}.gz" for name in re.findall(r'file:\s*"([^"]+\.tzf)"', catalog_src)]

assert len(core_files) == 3, f"Expected 3 core assets, got {core_files}"
assert len(pack_files) == 37, f"Expected 37 language packs, got {len(pack_files)}"

missing_remote = [f for f in core_files + pack_files if f not in remote_set]
assert not missing_remote, f"Files missing from dkaraush/tinyasr/models/: {missing_remote}"
print(f"OK: All 3 core assets and all 37 regional packs verified against dkaraush/tinyasr/models/.")
PY

echo "ALL LINUX VERIFICATION CHECKS PASSED!"
