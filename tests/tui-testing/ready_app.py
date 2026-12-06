"""Tiny full-screen-ish app for the documented tmux recipe: Ready -> input -> Saved."""
import sys, time
print("Ready", flush=True)
line = sys.stdin.readline().strip()
print(f"Saved {line}", flush=True)
time.sleep(30)
