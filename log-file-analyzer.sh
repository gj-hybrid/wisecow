#!/usr/bin/env python3
"""Summarise an Apache or Nginx access log (common or combined format)."""
import argparse
import gzip
import re
import sys
from collections import Counter

LINE = re.compile(
    r'^(?P<ip>\S+) \S+ \S+ \[[^\]]+\] '
    r'"(?P<request>(?:[^"\\]|\\.)*)" (?P<status>\d{3}) (?P<size>\d+|-)'
)


def analyze(lines):
    ips, pages, statuses, missing = Counter(), Counter(), Counter(), Counter()
    total = skipped = sent = 0
    for line in lines:
        match = LINE.match(line)
        if not match:
            skipped += 1
            continue
        total += 1
        parts = match["request"].split()
        # "GET /page?x=1 HTTP/1.1" -> "/page"
        page = parts[1].split("?")[0] if len(parts) >= 2 else "(malformed)"
        ips[match["ip"]] += 1
        pages[page] += 1
        statuses[match["status"]] += 1
        if match["status"] == "404":
            missing[page] += 1
        if match["size"] != "-":
            sent += int(match["size"])
    return total, skipped, sent, ips, pages, statuses, missing


def section(title, counter, top):
    rows = [f"  {count:>7}  {name}" for name, count in counter.most_common(top)]
    return ["", title, "-" * len(title), *(rows or ["  none"])]


def report(total, skipped, sent, ips, pages, statuses, missing, top):
    errors = sum(n for code, n in statuses.items() if code[0] in "45")
    out = [
        "LOG ANALYSIS REPORT",
        "===================",
        f"Requests analysed : {total}",
        f"Lines skipped     : {skipped}",
        f"Unique IPs        : {len(ips)}",
        f"Data sent         : {sent / 1024:.1f} KiB",
        f"404 errors        : {statuses['404']}",
        f"Error rate (4xx/5xx): {100 * errors / total if total else 0:.1f}%",
    ]
    out += section("Status codes", statuses, None)
    out += section(f"Top {top} requested pages", pages, top)
    out += section(f"Top {top} IP addresses", ips, top)
    out += section(f"Top {top} missing pages (404)", missing, top)
    return "\n".join(out)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("logfile", help="log file, .gz file, or - for standard input")
    parser.add_argument("--top", type=int, default=5, help="rows per list")
    parser.add_argument("--output", help="also save the report to this file")
    args = parser.parse_args()

    try:
        if args.logfile == "-":
            result = analyze(sys.stdin)
        else:
            opener = gzip.open if args.logfile.endswith(".gz") else open
            with opener(args.logfile, "rt", errors="replace") as handle:
                result = analyze(handle)
    except OSError as error:
        sys.exit(f"Cannot read log: {error}")

    text = report(*result, args.top)
    print(text)
    if args.output:
        with open(args.output, "w") as handle:
            handle.write(text + "\n")


if __name__ == "__main__":
    main()