#!/bin/bash
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: scripts/check.sh [extra-swiftc-flags...]

Build and run NBAScoreTracker/Verification/ReviewRegressions.swift unoptimized (-Onone).
Refuses any -O / optimized compiler flag so runtime precondition checks are never stripped.
EOF
}

reject_if_optimized() {
    local arg="$1"
    local normalized="$arg"

    case "$normalized" in
        -Xswiftc=*|-Xfrontend=*|-Xcc=*)
            normalized="${normalized#*=}"
            ;;
    esac

    case "$normalized" in
        -Onone)
            return 0
            ;;
        -O|-O*|--optimize|--optimize=*|-optimize|--release|-assert-config|-assert-config=*)
            echo "ERROR: refusing to run regression checks with optimization flag '$arg'." >&2
            echo "ReviewRegressions.swift relies on unoptimized runtime precondition checks; run without -O / optimized flags." >&2
            exit 2
            ;;
    esac
}

extra_flags=()
if (( $# > 0 )); then
    for arg in "$@"; do
        case "$arg" in
            -h|--help)
                usage
                exit 0
                ;;
        esac
        reject_if_optimized "$arg"
        extra_flags+=("$arg")
    done
fi

for env_var in SWIFTC_FLAGS SWIFT_FLAGS OTHER_SWIFT_FLAGS; do
    env_val="${!env_var:-}"
    if [[ -n "$env_val" ]]; then
        read -r -a env_flags <<< "$env_val"
        if (( ${#env_flags[@]} > 0 )); then
            for flag in "${env_flags[@]}"; do
                reject_if_optimized "$flag"
            done
        fi
    fi
done

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
app_src="$repo_root/NBAScoreTracker/NBAScoreTracker"
regression_src="$repo_root/NBAScoreTracker/Verification/ReviewRegressions.swift"

if [[ ! -d "$app_src/Models" || ! -d "$app_src/Services" ]]; then
    echo "ERROR: expected Models/ and Services/ directories under $app_src." >&2
    exit 1
fi

if [[ ! -f "$regression_src" ]]; then
    echo "ERROR: missing regression source at $regression_src." >&2
    exit 1
fi

# Collect model and service sources dynamically so new files are picked up automatically.
# UpdateManager (Sparkle SPM package) and LaunchAtLoginManager (SMAppService UI wrapper)
# are app-shell services not linked by the standalone swiftc runner.
sources=()
while IFS= read -r file; do
    case "$(basename "$file")" in
        LaunchAtLoginManager.swift|UpdateManager.swift)
            continue
            ;;
    esac
    sources+=("$file")
done < <(find "$app_src/Models" "$app_src/Services" -type f -name '*.swift' | LC_ALL=C sort)

if (( ${#sources[@]} == 0 )); then
    echo "ERROR: no Swift sources found under $app_src/Models or $app_src/Services." >&2
    exit 1
fi
sources+=("$regression_src")

if ! command -v xcrun >/dev/null 2>&1; then
    echo "ERROR: xcrun not found; macOS with Xcode command line tools is required to build and run regressions." >&2
    exit 1
fi

module_cache_dir="${NBA_SWIFT_MODULE_CACHE:-/tmp/nba-swift-module-cache}"
work_dir="$(mktemp -d "${TMPDIR:-/tmp}/nba-review-regressions.XXXXXX")"
cleanup() {
    rm -rf "$work_dir"
}
trap cleanup EXIT

binary="$work_dir/nba-review-regressions"

cmd=(
    xcrun swiftc
    -parse-as-library
    -module-cache-path "$module_cache_dir"
)
if (( ${#extra_flags[@]} > 0 )); then
    cmd+=("${extra_flags[@]}")
fi
cmd+=(
    -Onone
    "${sources[@]}"
    -o "$binary"
)

"${cmd[@]}"
"$binary"
