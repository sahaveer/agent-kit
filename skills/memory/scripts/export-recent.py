"""Read-only export of recent claude-mem memory for consolidation / health checks.

Usage:
  python -I export-recent.py <db> <days> <out.md> [max_chars]   -> writes compact markdown, prints record count
  python -I export-recent.py <db> --stats                       -> prints JSON with newest observation/session times
"""
import json
import sqlite3
import sys
import time


def to_sec(v):
    if v is None:
        return None
    v = float(v)
    return v / 1000.0 if v > 1e12 else v


def trim(s, n):
    if not s:
        return ""
    s = " ".join(str(s).split())
    return s if len(s) <= n else s[: n - 3] + "..."


def facts_text(raw):
    if not raw:
        return ""
    try:
        val = json.loads(raw)
        if isinstance(val, list):
            return "; ".join(trim(x, 160) for x in val[:6])
    except (ValueError, TypeError):
        pass
    return trim(raw, 400)


def main():
    db = sys.argv[1]
    con = sqlite3.connect(f"file:{db}?mode=ro", uri=True)
    cur = con.cursor()

    if len(sys.argv) > 2 and sys.argv[2] == "--stats":
        obs = cur.execute("select max(created_at_epoch) from observations").fetchone()[0]
        ses = cur.execute("select max(started_at_epoch) from sdk_sessions").fetchone()[0]
        print(json.dumps({"newest_observation": to_sec(obs), "newest_session": to_sec(ses), "now": time.time()}))
        return

    days = float(sys.argv[2])
    out = sys.argv[3]
    max_chars = int(sys.argv[4]) if len(sys.argv) > 4 else 60000
    cutoff = time.time() - days * 86400

    # created_at_epoch may be seconds or milliseconds; compare in both units.
    obs = cur.execute(
        "select created_at, project, type, title, subtitle, facts, narrative, created_at_epoch from observations "
        "where (created_at_epoch > 1e12 and created_at_epoch >= ?) or (created_at_epoch <= 1e12 and created_at_epoch >= ?) "
        "order by created_at_epoch",
        (cutoff * 1000, cutoff),
    ).fetchall()
    sums = cur.execute(
        "select created_at, project, request, learned, completed, next_steps, created_at_epoch from session_summaries "
        "where (created_at_epoch > 1e12 and created_at_epoch >= ?) or (created_at_epoch <= 1e12 and created_at_epoch >= ?) "
        "order by created_at_epoch",
        (cutoff * 1000, cutoff),
    ).fetchall()

    lines = [f"# claude-mem export: last {days:g} days ({len(obs)} observations, {len(sums)} session summaries)", ""]
    lines.append("## Session summaries")
    for created, project, request, learned, completed, nxt, _ in sums:
        lines.append(f"- [{str(created)[:10]}] {project}: request={trim(request, 200)} | learned={trim(learned, 300)} "
                     f"| completed={trim(completed, 200)} | next={trim(nxt, 150)}")
    lines.append("")
    lines.append("## Observations")
    for created, project, typ, title, subtitle, facts, narrative, _ in obs:
        lines.append(f"- [{str(created)[:10]}] {project} ({typ}) {trim(title, 120)} - {trim(subtitle, 160)}")
        ft = facts_text(facts)
        if ft:
            lines.append(f"  facts: {ft}")
        elif narrative:
            lines.append(f"  note: {trim(narrative, 300)}")

    text = "\n".join(lines)
    if len(text) > max_chars:
        text = text[:max_chars] + "\n\n(truncated to stay within budget)"
    with open(out, "w", encoding="utf-8") as fh:
        fh.write(text + "\n")
    print(len(obs) + len(sums))


if __name__ == "__main__":
    main()
