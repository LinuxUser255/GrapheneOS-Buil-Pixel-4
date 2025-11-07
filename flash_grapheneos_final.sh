#!/bin/bash

# GrapheneOS Flashing Script for Pixel 4 (flame) - Final Version
# This script uses the complete super.img with all partitions

set -e  # Exit on error

echo "GrapheneOS Flashing Script for Pixel 4 (flame) - Final"
echo "======================================================="
echo ""

# Check if we're in the right directory
if [ ! -d "flame-factory" ]; then
    echo "Error: flame-factory directory not found!"
    exit 1
fi

# Check for required files
if [ ! -f "flame-factory/super.img" ]; then
    echo "Error: super.img not found! Please run lpmake first."
    exit 1
fi

echo "Checking for connected device..."
DEVICE=$(fastboot devices | head -n1 | awk '{print $1}')

if [ -z "$DEVICE" ]; then
    echo "No device detected in fastboot mode!"
    echo "Please boot into fastboot mode (Power + Volume Down)"
    exit 1
fi

echo "Device detected: $DEVICE"
echo ""
echo "WARNING: This will ERASE ALL DATA on your device!"
echo "Press Ctrl+C to cancel, or Enter to continue..."
read

cd flame-factory

echo "Starting flash process..."
echo ""

# Set active slot to A
echo "[1/7] Setting active slot to A..."
fastboot set_active a

# Flash boot images to both slots
echo "[2/7] Flashing boot.img..."
fastboot flash boot boot.img

# Flash dtbo images
echo "[3/7] Flashing dtbo.img..."
fastboot flash dtbo dtbo.img

# Flash vbmeta images
echo "[4/7] Flashing vbmeta.img..."
fastboot flash vbmeta vbmeta.img

# Flash the complete super partition with all system images
echo "[5/7] Flashing super.img (this contains system, system_ext, and product)..."
echo "This will take several minutes..."
fastboot flash super super.img

# Wipe userdata
echo "[6/7] Wiping userdata..."
fastboot -w

# Reboot
echo "[7/7] Rebooting device..."
fastboot reboot

echo ""
echo "======================================================="
echo "GrapheneOS installation complete!"
echo "Your device is now rebooting into GrapheneOS."
echo "The first boot may take several minutes."
echo "======================================================="