"""Line-based prompt app for tests: asks name and confirmation, prints a coloured result, exit 0/1."""
import sys
name = input("Your name: ").strip()
ok = input(f"Create account for {name}? [y/N] ").strip().lower()
if ok == "y":
    print(f"\033[32mCreated account {name}\033[0m")
    sys.exit(0)
print("\033[31mAborted\033[0m")
sys.exit(1)
