"""Lock the current Windows workstation via the user32.dll LockWorkStation API.

Usage: python lock_workstation.py

Advantages over rundll32 / Add-Type / COM approaches:
- No LOLBin executable launched, no runtime .NET compilation, no COM instantiation.
- Works in sandboxed agent environments where those paths are blocked.
- Caller must be running in the interactive user session (same SessionId as explorer.exe).
"""

import ctypes
import sys


def main():
    if sys.platform != "win32":
        print("ERROR: This script only runs on Windows.")
        return 1

    try:
        ctypes.windll.user32.LockWorkStation()
        print("LockWorkStation API invoked successfully.")
        return 0
    except Exception as exc:
        print(f"ERROR: Failed to lock workstation: {exc}")
        return 1


if __name__ == "__main__":
    sys.exit(main())
