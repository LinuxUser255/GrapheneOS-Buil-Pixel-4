#!/bin/bash
# Safe Build Wrapper for GrapheneOS
# Prevents terminal hanging and blank screen issues

set -e  # Exit on error
set -o pipefail  # Pipe failures cause script to exit

# Disable git prompts and pagers
export GIT_TERMINAL_PROMPT=0
export GIT_PAGER=cat
export PAGER=cat

# Function to run commands with timeout
safe_run() {
    echo ">>> Running: $@"
    timeout --preserve-status 300 "$@" || {
        echo "Command timed out or failed: $@"
        return 1
    }
}

# Main build steps
echo "=== GrapheneOS Build Wrapper ==="
echo "Working directory: $(pwd)"

case "${1:-}" in
    "setup")
        echo "Setting up build environment..."
        source build/envsetup.sh
        lunch aosp_flame-user
        ;;
    
    "extract-vendor")
        echo "Extracting vendor blobs..."
        if [ -z "$2" ]; then
            echo "Usage: $0 extract-vendor /path/to/factory-image.zip"
            exit 1
        fi
        cd device/google/coral
        ./extract-files.sh -n -i "$2"
        cd -
        ;;
    
    "build")
        echo "Starting build..."
        source build/envsetup.sh
        lunch aosp_flame-user
        # Build with explicit output to prevent hanging
        m -j$(nproc) target-files-package otatools 2>&1 | tee build.log
        ;;
    
    "check")
        echo "Checking build status..."
        ls -la out/target/product/flame/ 2>/dev/null || echo "No build output yet"
        ;;
    
    *)
        echo "GrapheneOS Safe Build Script"
        echo "Usage:"
        echo "  $0 setup          - Setup build environment"
        echo "  $0 extract-vendor /path/to/factory.zip - Extract vendor blobs"
        echo "  $0 build          - Start the build"
        echo "  $0 check          - Check build status"
        ;;
esac