"""
Prints the Collector's JSON log lines as short, readable lines.

collector/run.sh pipes the Collector's output through this script. Each JSON
line becomes "time LEVEL message", followed by the component and the error when
the line has them. Lines that are not JSON are printed unchanged.
"""
import json
import sys


def format_line(line: str) -> str:
    try:
        entry = json.loads(line)
    except ValueError:
        return line
    if not isinstance(entry, dict):
        return line
    time = str(entry.get("ts", ""))[11:19]
    level = str(entry.get("level", "")).upper()
    parts = [f"{time} {level:<5} {entry.get('msg', '')}"]
    for key in ("otelcol.component.id", "error"):
        if entry.get(key):
            parts.append(f"{key}={entry[key]}")
    return "  ".join(parts)


def main() -> None:
    try:
        for raw in sys.stdin:
            print(format_line(raw.rstrip("\n")), flush=True)
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
