
<div align="center">

## GrapheneOS for Pixel 4 (flame) - Unofficial Build Guide

![GrapheneOS-Logo-Scaled.png](images/GrapheneOS-Logo-Scaled.png)

**Status:** Living Document | **Device:** End-of-Life

</div>

⚠️ Important Disclaimer

- **This was a personal project. Experimenting**

<br>

- **Pixel 4/4 XL (flame/coral) are end-of-life devices**
- No firmware, vendor blob, or bootloader security updates
- GrapheneOS upstream no longer supports these devices
- This guide is **purely for personal experimentation and learning**
- You are responsible for maintaining your own builds and security
- See the Build Guide and Shell Script for details, (in this repo).

## What This Guide Covers

Build a reproducible, signed GrapheneOS-derived ROM for Pixel 4 with:

- ✅ Custom factory images (fastboot flashable)
- ✅ OTA update packages (sideloadable)
- ✅ Your own signing keys (APK + AVB)
- ✅ Locked bootloader with custom AVB key
- ✅ Reproducible builds via commit pinning

## System Requirements

| Component | Requirement |
|-----------|-------------|
| **Host OS** | Debian stable (bookworm) or newer |
| **Storage** | 250-400GB free space |
| **RAM** | 32GB recommended (16GB minimum) |
| **CPU** | 8+ cores recommended |
| **Time** | First build: 4-8 hours (depending on hardware) |

## Build Process Overview

### Phase 1: Environment Setup
1. Install build dependencies (Java 17, repo tool, build-essential)
2. Configure ccache for faster rebuilds
3. Set up workspace directories

### Phase 2: Source Preparation
4. Choose Android base (Android 13 recommended)
5. Initialize repo with GrapheneOS manifest
6. Add Pixel 4 device/kernel repos via local manifest
7. Sync ~200GB of source code

### Phase 3: Vendor Blobs
8. Download official Pixel 4 factory images
9. Extract proprietary vendor blobs into source tree

### Phase 4: Key Generation
10. Generate APK signing keys (releasekey, platform, shared, etc.)
11. Generate AVB key for verified boot (4096-bit RSA)
12. Extract AVB public key for bootloader

### Phase 5: Building
13. Configure build environment (`lunch aosp_flame-user`)
14. Build target-files package and OTA tools
15. Sign target-files with your keys
16. Generate OTA package
17. Generate factory images package

### Phase 6: Installation
18. Unlock bootloader (⚠️ wipes data)
19. Flash custom AVB public key
20. Flash factory images
21. Lock bootloader with your custom key

### Phase 7: Maintenance
22. Build incremental OTAs for updates
23. Sideload OTAs via recovery

## Key Concepts

### Forking Strategy
- **DO NOT** fork all GrapheneOS repos
- Maintain your own manifest with pinned commits
- Fork only repos you modify (device, kernel, vendor scripts)
- Pin every project to immutable commits for reproducibility

### Signing Keys
- **APK keys:** Sign system apps and packages
- **AVB key:** Enables bootloader locking with your custom key
- **Critical:** Back up keys securely offline - losing them means no compatible updates

### Device Support
- **Codenames:** flame (Pixel 4), coral (Pixel 4 XL)
- **Shared tree:** `device/google/coral`
- **Kernel:** `kernel/google/coral`
- **Vendor blobs:** `vendor/google_devices/flame` and `vendor/google_devices/coral`

## Quick Start Commands

```bash
# 1. Install dependencies
sudo apt update
sudo apt install -y openjdk-17-jdk git curl python3 rsync zip unzip bc \
  build-essential ccache libxml2-utils xsltproc lz4 zstd jq gnupg

# 2. Install repo tool
mkdir -p "$HOME/bin"
curl -o "$HOME/bin/repo" https://storage.googleapis.com/git-repo-downloads/repo
chmod a+x "$HOME/bin/repo"
export PATH="$HOME/bin:$PATH"

# 3. Create workspace
mkdir -p ~/grapheneos-pixel4/{src,keys}
cd ~/grapheneos-pixel4/src

# 4. Initialize repo (replace TODO_GOS_BRANCH with actual branch, e.g., "13")
repo init -u https://github.com/GrapheneOS/platform_manifest -b TODO_GOS_BRANCH

# 5. Add Pixel 4 device repos (create local manifest - see full guide)
mkdir -p .repo/local_manifests
# Edit .repo/local_manifests/pixel4.xml with device/kernel repos

# 6. Sync sources
repo sync -c -j$(nproc) --force-sync --no-clone-bundle --prune

# 7. Extract vendor blobs (after downloading factory images)
cd device/google/coral
./extract-files.sh -n -i /path/to/flame-factory-image.zip
cd -

# 8. Generate keys
mkdir -p ../keys
for k in releasekey platform shared media networkstack bluetooth sdk_sandbox; do
  development/tools/make_key "../keys/$k" "CN=$k, O=Personal Build, C=US"
done
openssl genrsa -out "../keys/avb.pem" 4096
python3 external/avb/avbtool extract_public_key \
  --key "../keys/avb.pem" --output "../keys/avb_pkmd.bin"

# 9. Build
source build/envsetup.sh
lunch aosp_flame-user
m -j$(nproc) target-files-package otatools

# 10. Sign and package (see full guide for complete commands)
