#!/usr/bin/env python3
"""Check a pq-tls-audit report against the format rules of references/report.md.

Called by check-report.sh. Python 3 standard library only.
"""
import os
import re
import sys

NOT_CHECKED = [
    "Whether a status is true. The script does not repeat a measurement.",
    "Whether a trap applies to its row, and whether a row has the trap that its rule requires.",
    "Whether each CLASSICAL or NO-TLS row has a line in 'What to change'.",
    "Whether the evidence ID that a row cites supports the status of that row.",
    "Whether the exact output line of a measured row is real.",
    "Whether the final group in a log or capture cell is an ML-KEM group. MEASURED-PQ only looks for the text ML-KEM in the cell.",
    "The sort order of the 'What to change' lines by trap ID and entry point.",
    "The text of each 'Not checked' line, other than the key phrases that the script names.",
    "Whether an UNKNOWN hop names the test that would decide it (a HANDSHAKE-FAILS hop has no such test).",
    "Whether a row that gives CLASSICAL for a failed hop has the note or the trap. HANDSHAKE-STATUS finds only the row that has one of them.",
    "Whether the scope is complete: each Region, project and provider that the user named.",
    "That the agent used read-only commands only (rules 1 to 12 of SKILL.md).",
    "Whether a Cloud Run row is sorted by image name.",
    "Whether the CLASSICAL or NO-TLS row that makes an EDGE-NOT-YOURS line P1 is a row of the origin of that endpoint. "
    "P1-ROW accepts each such row of the report.",
    "Whether an endpoint is an IP address in a form other than dotted IPv4 or IPv6 with colons. ADDRESS-LINE reads the cell text only.",
    "The value of the Certificate cell. CERT-CELL only finds an empty cell.",
    "Whether the report has no account data. check.sh scans the fixtures for IP addresses and account IDs.",
]

RULES = [
    ("HEADER", "title line, header lines in order, a date in YYYY-MM-DD, a mode: hostnames-only or provider names with +"),
    ("VERSION", "the line '- Skill version: X.Y.Z' is present; it equals the version in SKILL.md"),
    ("SECTIONS", "the required sections are present, in order, with no extra section"),
    ("COLUMNS", "each table has the column names of report.md, a separator line, and rows with that many cells"),
    ("EMPTY", "an empty table keeps its two header lines and says 'none' below them; an empty list says 'none'; "
              "a table with rows does not"),
    ("STATUS", "the status is PQ, CLASSICAL, NO-TLS, UNKNOWN or N/A"),
    ("EVIDENCE-TYPE", "the evidence type is measured, config, docs or -"),
    ("EVIDENCE-TYPE-STATUS", "UNKNOWN and N/A have '-'; the other statuses do not; a row with the trap HANDSHAKE-FAILS has measured"),
    ("HANDSHAKE-STATUS", "the trap HANDSHAKE-FAILS and the note 'the handshake fails, traffic does not flow' go together, and the status is UNKNOWN, never CLASSICAL"),
    ("EVIDENCE-CELL", "the Evidence cell is not empty; a docs row cites an ID; a measured row starts with a test letter, log: or capture:"),
    ("EVIDENCE-ID", "each evidence ID that a row cites has a line in evidence.md"),
    ("MEASURED-PQ", "a measured PQ row shows an ML-KEM group in its evidence"),
    ("EGRESS-PQ", "a PQ status in hop 3 needs the evidence type measured"),
    ("CLOUDRUN-IMAGE", "a Cloud Run row names an image, and one image has one row for each 'To' value"),
    ("TLS12-CELL", "the cell 'TLS 1.2 accepted' is yes, no or not tested"),
    ("CERT-CELL", "the Certificate cell is not empty"),
    ("TRAPS-CELL", "the Traps cell is '-' or known trap IDs with commas between them"),
    ("SORT", "the rows of a table are sorted by provider, then by entry point name"),
    ("SUMMARY", "the counts of the summary table equal the counts of the rows"),
    ("CHANGE-FORMAT", "each 'What to change' line is 'N. [Px] trap - entry point - change', numbered in order"),
    ("CHANGE-ORDER", "the 'What to change' lines are sorted by priority"),
    ("CHANGE-TRAP", "the trap of a line is 'no trap' or a known trap ID"),
    ("CHANGE-NOTRAP", "a line with 'no trap' names a row, and that row has no trap in its Traps cell"),
    ("P1-FIX", "a P1 line names a change; it does not say 'Record the risk' or that no setting changes the hop"),
    ("P1-TRAP", "a P1 line does not use a trap that has no P1 priority"),
    ("P1-ROW", "a P1 line names a row in a name cell, and that row is CLASSICAL or NO-TLS (or UNKNOWN with the trap "
               "HANDSHAKE-FAILS); for EDGE-NOT-YOURS, a different row of the report can be the CLASSICAL or NO-TLS row"),
    ("MODE-HOSTNAMES", "in hostnames-only mode: no hop 2 row, no config evidence, and the 'No cloud access' line"),
    ("DOCS-ONLY", "a Cloudflare or Azure row with docs evidence needs the line 'docs only' for that provider"),
    ("BACKEND-PQ-CONFIG", "a hop 2 row is not PQ with the evidence type config"),
    ("ADDRESS-LINE", "a measured row with a test letter and a hostname needs the two sentences 'Each test reached one "
                     "address of the hostname. If a hostname has more than one address, the other addresses were not tested.'"),
    ("NOT-CHECKED-FIXED", "'Not checked' has the line 'This skill does not cover:' and ends with the share warning"),
    ("NO-OFFER", "the report does not offer to apply the changes"),
]

SECTIONS = [
    "Summary",
    "Hop 1: client to edge",
    "Hop 2: edge to backend",
    "Hop 3: service to service",
    "What to change",
    "Not checked",
]
COLUMNS = {
    "Summary": ["Hop type", "PQ", "CLASSICAL", "NO-TLS", "UNKNOWN", "N/A"],
    "Hop 1: client to edge": ["Provider", "Entry point", "Endpoint", "TLS policy", "Status", "Evidence type",
                              "Evidence", "TLS 1.2 accepted", "Certificate", "Traps"],
    "Hop 2: edge to backend": ["Provider", "Entry point", "Backend", "Backend protocol", "Status",
                               "Evidence type", "Evidence", "Traps"],
    "Hop 3: service to service": ["Provider", "From", "To", "Status", "Evidence type", "Evidence", "Traps"],
}
HEADER_KEYS = ["Skill version", "Date (UTC)", "Mode", "Scope", "OpenSSL"]
# Mode: "hostnames-only", or one or more of these names in this order, joined with "+".
MODE_PARTS = ["gcp", "aws", "azure", "cloudflare", "kubernetes", "proxies"]


def mode_ok(mode):
    if mode == "hostnames-only":
        return True
    parts = mode.split("+")
    if not parts or any(p not in MODE_PARTS for p in parts) or len(set(parts)) != len(parts):
        return False
    return parts == [p for p in MODE_PARTS if p in parts]


def is_separator(cells):
    return bool(cells) and all(re.match(r"^:?-{3,}:?$", c) for c in cells)
FAIL_NOTE = "the handshake fails, traffic does not flow"
STATUSES = ["PQ", "CLASSICAL", "NO-TLS", "UNKNOWN", "N/A"]
KINDS = ["measured", "config", "docs", "-"]
HOP_TYPES = {"Hop 1: client to edge": "client-edge", "Hop 2: edge to backend": "edge-backend",
             "Hop 3: service to service": "service-service"}
SHARE_LINE = "This report contains account IDs and hostnames. Remove them before you share it."
ADDRESS_LINE = ("Each test reached one address of the hostname. "
                "If a hostname has more than one address, the other addresses were not tested.")
# The cells that name an entry point, an endpoint or a workload. P1-ROW looks for the entry point in these cells.
NAME_COLUMNS = ["Entry point", "Endpoint", "Backend", "From", "To"]
# The cell that names the target of a test, for each hop table.
TARGET_COLUMN = {"Hop 1: client to edge": "Endpoint", "Hop 2: edge to backend": "Backend",
                 "Hop 3: service to service": "To"}
IPV4_RE = re.compile(r"^\d{1,3}(\.\d{1,3}){3}(:\d+)?$")
IPV6_RE = re.compile(r"^\[?[0-9a-f]*:[0-9a-f]*:[0-9a-f:.]*\]?(:\d+)?$", re.I)
OFFER_RE = re.compile(r"\b(shall i|should i|want me to|would you like|do you want me|i can apply|i will apply|"
                      r"let me know if you want)\b", re.I)


class Report:
    def __init__(self, path):
        self.path = path
        self.out = []

    def bad(self, line, rule, text):
        self.out.append("%s:%s: %s: %s" % (self.path, line if line else 1, rule, text))


def is_none_row(cells):
    """True for a table row that only says 'none': the first cell is 'none', each other cell is 'none', '-' or empty."""
    return bool(cells) and cells[0].lower() == "none" and all(c.lower() in ("none", "-", "") for c in cells)


def is_ip_address(cell):
    """True if the cell is an IP address with no hostname. A port after the address is permitted."""
    c = cell.strip("`").strip()
    return bool(IPV4_RE.match(c) or IPV6_RE.match(c))


def names_entry(row, entry):
    """True if a name cell of the row has the entry point as a full name, not as a part of a longer name."""
    pat = re.compile(r"(?<![a-z0-9._-])" + re.escape(entry.casefold()) + r"(?![a-z0-9_-])(?!\.[a-z0-9])")
    return any(pat.search(row[c].casefold()) for c in NAME_COLUMNS if c in row)


def split_row(line):
    s = line.strip()
    if s.startswith("|"):
        s = s[1:]
    if s.endswith("|"):
        s = s[:-1]
    return [c.strip() for c in s.split("|")]


def load_evidence_ids(skill_dir):
    ids = set()
    with open(os.path.join(skill_dir, "references", "evidence.md"), encoding="utf-8") as f:
        for ln in f:
            m = re.match(r"^\| (D\d+) \|", ln)
            if m:
                ids.add(m.group(1))
    return ids


def load_traps(skill_dir):
    """Return {trap id: set of priorities} from the trap tables of the reference files."""
    traps = {}
    refdir = os.path.join(skill_dir, "references")
    for name in sorted(os.listdir(refdir)):
        if not name.endswith(".md"):
            continue
        with open(os.path.join(refdir, name), encoding="utf-8") as f:
            for ln in f:
                cells = split_row(ln) if ln.startswith("|") else []
                if len(cells) != 3:
                    continue
                m = re.match(r"^`([A-Z][A-Z0-9-]+)`$", cells[0])
                prio = set(re.findall(r"P[123]", cells[2]))
                if m and prio:
                    traps.setdefault(m.group(1), set()).update(prio)
    return traps


def load_version(skill_dir):
    with open(os.path.join(skill_dir, "SKILL.md"), encoding="utf-8") as f:
        for ln in f:
            m = re.match(r'^Version: (\S+)$', ln.rstrip("\n"))
            if m:
                return m.group(1)
    return None


def parse(lines):
    """Return title info, header lines, and sections: name -> dict(start, lines)."""
    sections = []
    header = []
    title = None
    cur = None
    for i, ln in enumerate(lines, 1):
        raw = ln.rstrip("\n")
        if raw.startswith("# ") and title is None and cur is None:
            title = (i, raw[2:].strip())
            continue
        if raw.startswith("## "):
            cur = {"name": raw[3:].strip(), "line": i, "body": []}
            sections.append(cur)
            continue
        if cur is None:
            header.append((i, raw))
        else:
            cur["body"].append((i, raw))
    return title, header, sections


def parse_blocks(body):
    """Split a section body into a table (header, rows) and other non-empty lines."""
    table = None
    other = []
    for i, raw in body:
        if raw.startswith("|"):
            if table is None:
                table = {"line": i, "header": split_row(raw), "rows": [], "sep": False}
            elif not table["sep"]:
                table["sep"] = True
                if not is_separator(split_row(raw)):
                    table["badsep"] = i
            else:
                table["rows"].append((i, split_row(raw)))
        elif raw.strip():
            other.append((i, raw.strip()))
    return table, other


def check(path, skill_dir, evidence_ids, traps, skill_version, match_version):
    r = Report(path)
    with open(path, encoding="utf-8") as f:
        lines = f.readlines()
    title, header, sections = parse(lines)
    text = "".join(lines)

    # Header
    if title is None or title[1] != "Post-quantum TLS audit report":
        r.bad(title[0] if title else 1, "HEADER", "the title must be '# Post-quantum TLS audit report'")
    hvals = {}
    order = []
    for i, raw in header:
        m = re.match(r"^- ([^:]+): ?(.*)$", raw)
        if m:
            hvals[m.group(1)] = (i, m.group(2).strip())
            order.append(m.group(1))
    version_ok = "Skill version" in hvals and re.match(r"^\d+\.\d+\.\d+$", hvals["Skill version"][1])
    if not version_ok:
        r.bad(hvals["Skill version"][0] if "Skill version" in hvals else 1, "VERSION",
              "the line '- Skill version: X.Y.Z' is missing or has a wrong value")
    elif match_version and skill_version and hvals["Skill version"][1] != skill_version:
        r.bad(hvals["Skill version"][0], "VERSION",
              "version %s differs from SKILL.md version %s" % (hvals["Skill version"][1], skill_version))
    for key in HEADER_KEYS[1:]:
        if key not in hvals or not hvals[key][1]:
            r.bad(1, "HEADER", "the line '- %s:' is missing or empty" % key)
    if all(k in hvals for k in HEADER_KEYS) and order[:5] != HEADER_KEYS:
        r.bad(1, "HEADER", "the header lines are not in the order of report.md")
    if "Date (UTC)" in hvals and not re.match(r"^\d{4}-\d{2}-\d{2}$", hvals["Date (UTC)"][1]):
        r.bad(hvals["Date (UTC)"][0], "HEADER", "the date is not YYYY-MM-DD")
    mode = hvals.get("Mode", (1, ""))[1]
    if "Mode" in hvals and not mode_ok(mode):
        r.bad(hvals["Mode"][0], "HEADER", "mode '%s' is not hostnames-only or a list of %s in this order with '+'"
              % (mode, ", ".join(MODE_PARTS)))

    # Sections
    names = [s["name"] for s in sections]
    for need in SECTIONS:
        if need not in names:
            r.bad(1, "SECTIONS", "section '%s' is missing" % need)
    for s in sections:
        if s["name"] not in SECTIONS:
            r.bad(s["line"], "SECTIONS", "section '%s' is not in report.md" % s["name"])
    if [n for n in names if n in SECTIONS] != [n for n in SECTIONS if n in names]:
        r.bad(1, "SECTIONS", "the sections are not in the order of report.md")
    by_name = {s["name"]: s for s in sections}

    # Tables
    tables = {}
    rows_of = {}
    for name in COLUMNS:
        sec = by_name.get(name)
        if sec is None:
            continue
        table, other = parse_blocks(sec["body"])
        if table is None:
            r.bad(sec["line"], "COLUMNS", "section '%s' has no table" % name)
            continue
        if table.get("badsep"):
            r.bad(table["badsep"], "COLUMNS", "the second line of the table of '%s' is not a separator line" % name)
        if table["header"] != COLUMNS[name]:
            r.bad(table["line"], "COLUMNS", "table of '%s' has wrong column names" % name)
            continue
        good = []
        n_data = 0
        # A row that only says 'none' is the same as the line 'none' below the table. Each other row is a data row.
        has_none = any(o[1].lower() == "none" for o in other)
        for i, cells in table["rows"]:
            if name != "Summary" and is_none_row(cells):
                has_none = True
                continue
            n_data += 1
            if len(cells) != len(COLUMNS[name]):
                r.bad(i, "COLUMNS", "row has %d cells, the table has %d" % (len(cells), len(COLUMNS[name])))
            else:
                good.append((i, dict(zip(COLUMNS[name], cells))))
        tables[name] = table
        rows_of[name] = good
        if name != "Summary":
            if not n_data and not has_none:
                r.bad(table["line"], "EMPTY", "empty table of '%s' must say 'none'" % name)
            if n_data and has_none:
                r.bad(table["line"], "EMPTY", "table of '%s' has rows and also says 'none'" % name)

    # Rows
    docs_providers = set()
    tested_hostname = False
    images = {}
    for name in ("Hop 1: client to edge", "Hop 2: edge to backend", "Hop 3: service to service"):
        rows = rows_of.get(name, [])
        prev = None
        for i, row in rows:
            status = row["Status"] = row["Status"].strip("`")
            kind = row["Evidence type"] = row["Evidence type"].strip("`") or row["Evidence type"]
            ev = row["Evidence"]
            if status not in STATUSES:
                r.bad(i, "STATUS", "status '%s' is not allowed" % status)
            if kind not in KINDS:
                r.bad(i, "EVIDENCE-TYPE", "evidence type '%s' is not allowed" % kind)
            if status in STATUSES and kind in KINDS:
                failed = "HANDSHAKE-FAILS" in row["Traps"]
                if failed:
                    if kind != "measured":
                        r.bad(i, "EVIDENCE-TYPE-STATUS", "a HANDSHAKE-FAILS row has evidence type measured, not '%s'" % kind)
                elif (status in ("UNKNOWN", "N/A")) != (kind == "-"):
                    r.bad(i, "EVIDENCE-TYPE-STATUS", "status %s does not go with evidence type '%s'" % (status, kind))
            note = FAIL_NOTE in ev.casefold()
            if ("HANDSHAKE-FAILS" in row["Traps"]) != note:
                r.bad(i, "HANDSHAKE-STATUS", "the trap HANDSHAKE-FAILS and the note '%s' go together" % FAIL_NOTE)
            if (note or "HANDSHAKE-FAILS" in row["Traps"]) and status != "UNKNOWN":
                r.bad(i, "HANDSHAKE-STATUS", "a hop where the handshake fails is UNKNOWN, not %s" % status)
            if not ev:
                r.bad(i, "EVIDENCE-CELL", "the Evidence cell is empty")
            cited = re.findall(r"\bD\d+\b", ev)
            for ident in cited:
                if ident not in evidence_ids:
                    r.bad(i, "EVIDENCE-ID", "evidence ID %s has no line in evidence.md" % ident)
            if kind == "docs" and not cited:
                r.bad(i, "EVIDENCE-CELL", "a docs row must cite an evidence ID")
            if kind == "measured":
                if not re.match(r"^`*(A2|A|B|C|D|log|capture):", ev):
                    r.bad(i, "EVIDENCE-CELL",
                          "a measured row must start with a test letter, 'log' or 'capture', and a colon")
                if status == "PQ" and not re.search(r"ML-?KEM", ev, re.I):
                    r.bad(i, "MEASURED-PQ", "a measured PQ row shows no ML-KEM group")
            if (kind == "measured" and re.match(r"^`*(A2|A|B|C|D):", ev)
                    and not is_ip_address(row[TARGET_COLUMN[name]])):
                tested_hostname = True
            if name == "Hop 2: edge to backend" and status == "PQ" and kind == "config":
                r.bad(i, "BACKEND-PQ-CONFIG",
                      "a backend hop is not PQ from a setting; the origin selects the group (proxies.md, kubernetes.md)")
            if name == "Hop 3: service to service" and status == "PQ" and kind != "measured":
                r.bad(i, "EGRESS-PQ", "egress PQ needs a handshake record (evidence type measured), not '%s'" % kind)
            if "TLS 1.2 accepted" in row and row["TLS 1.2 accepted"].strip("`") not in ("yes", "no", "not tested"):
                r.bad(i, "TLS12-CELL", "'TLS 1.2 accepted' is '%s'" % row["TLS 1.2 accepted"])
            if "Certificate" in row and not row["Certificate"]:
                r.bad(i, "CERT-CELL", "the Certificate cell is empty")
            tcell = row["Traps"]
            if tcell != "-":
                for t in [x.strip().strip("`") for x in tcell.split(",")]:
                    if t not in traps:
                        r.bad(i, "TRAPS-CELL", "trap '%s' is not defined in the reference files" % t)
            key = (row["Provider"].casefold(), (row.get("Entry point") or row.get("From", "")).casefold())
            if prev is not None and key < prev:
                r.bad(i, "SORT", "row is not in order by provider, then entry point")
            prev = key
            prov = row["Provider"].casefold()
            if (prov.startswith("cloudflare") or prov.startswith("azure")) and (
                    kind == "docs" or "from docs" in ev.casefold()):
                docs_providers.add("Cloudflare" if prov.startswith("cloudflare") else "Azure")
            if name == "Hop 3: service to service" and row["From"].casefold().startswith("cloud run"):
                # egress.md: "Cloud Run image `IMAGE`: service NAME, job NAME". The first backtick text is the image.
                imgs = re.findall(r"`([^`]+)`", row["From"])[:1]
                if not imgs:
                    r.bad(i, "CLOUDRUN-IMAGE", "a Cloud Run row names no image in backticks")
                # One image has one row for each destination: a pair that the user names is a row (report.md).
                for img in imgs:
                    pair = (img, row["To"].casefold())
                    if pair in images:
                        r.bad(i, "CLOUDRUN-IMAGE", "image %s with the same 'To' cell already has a row at line %d"
                              % (img, images[pair]))
                    else:
                        images[pair] = i

    # Summary
    srows = rows_of.get("Summary", [])
    seen = {}
    for i, row in srows:
        seen[row["Hop type"]] = (i, row)
    for name, hop in HOP_TYPES.items():
        if hop not in seen:
            if "Summary" in tables:
                r.bad(tables["Summary"]["line"], "SUMMARY", "no row for %s" % hop)
            continue
        i, row = seen[hop]
        counts = dict((s, 0) for s in STATUSES)
        for _, hrow in rows_of.get(name, []):
            if hrow["Status"] in counts:
                counts[hrow["Status"]] += 1
        for s in STATUSES:
            if row[s] != str(counts[s]):
                r.bad(i, "SUMMARY", "%s %s is %s, the rows count %d" % (hop, s, row[s], counts[s]))

    # What to change
    changes = []
    sec = by_name.get("What to change")
    if sec is not None:
        items = [(i, raw.strip()) for i, raw in sec["body"] if raw.strip()]
        if len(items) == 1 and items[0][1].lower() == "none":
            pass
        elif not items:
            r.bad(sec["line"], "EMPTY", "empty list of 'What to change' must say 'none'")
        else:
            expect = 1
            lastp = 0
            for i, raw in items:
                m = re.match(r"^(\d+)\. \[(P[123])\] (.+?) - (.+?) - (.+)$", raw)
                if not m:
                    r.bad(i, "CHANGE-FORMAT", "line is not 'N. [Px] trap - entry point - change'")
                    expect += 1
                    continue
                num, prio, trap, entry, change = int(m.group(1)), m.group(2), m.group(3), m.group(4), m.group(5)
                if num != expect:
                    r.bad(i, "CHANGE-FORMAT", "line number is %d, expected %d" % (num, expect))
                expect = num + 1
                p = int(prio[1])
                if p < lastp:
                    r.bad(i, "CHANGE-ORDER", "%s line after a lower priority line" % prio)
                lastp = max(lastp, p)
                trap = trap.strip("`")
                if trap != "no trap" and trap not in traps:
                    r.bad(i, "CHANGE-TRAP", "trap '%s' is not 'no trap' or a known trap ID" % trap)
                changes.append((i, prio, trap, entry.strip("`"), change))
    for i, prio, trap, entry, change in changes:
        if trap == "no trap" and entry.lower() != "all endpoints":
            named = [row for name in HOP_TYPES for _, row in rows_of.get(name, []) if names_entry(row, entry)]
            if not named:
                r.bad(i, "CHANGE-NOTRAP", "'no trap' line: entry point '%s' is in no name cell of a row" % entry)
            elif all(row["Traps"] != "-" for row in named):
                r.bad(i, "CHANGE-NOTRAP", "'no trap' line, but the row of '%s' has a trap: write its trap ID" % entry)
        if prio != "P1":
            continue
        words = re.findall(r"[A-Za-z0-9_`=-]+", change)
        if (len(words) < 3 or change.lower().startswith("record the risk")
                or re.search(r"\bno setting\b", change, re.I) or change.lower().rstrip(".") in ("none", "no change")):
            r.bad(i, "P1-FIX", "a P1 line must name a change that the user can make")
        if trap in traps and "P1" not in traps[trap]:
            r.bad(i, "P1-TRAP", "trap %s has no P1 priority (%s)" % (trap, "/".join(sorted(traps[trap]))))
        if entry.lower() != "all endpoints":
            statuses = []
            others = []
            for name in HOP_TYPES:
                for _, row in rows_of.get(name, []):
                    if names_entry(row, entry):
                        failed = row["Status"] == "UNKNOWN" and trap == "HANDSHAKE-FAILS" and "HANDSHAKE-FAILS" in row["Traps"]
                        statuses.append("CLASSICAL" if failed else row["Status"])
                    else:
                        others.append(row["Status"])
            # EDGE-NOT-YOURS is P1 also when a row of the origin is CLASSICAL or NO-TLS (openssl-tests.md).
            # That row has the name of the origin, not the name of the tested endpoint.
            if trap == "EDGE-NOT-YOURS":
                statuses_p1 = statuses + others
            else:
                statuses_p1 = statuses
            if not statuses:
                r.bad(i, "P1-ROW", "entry point '%s' is in no name cell of a row" % entry)
            elif not any(s in ("CLASSICAL", "NO-TLS") for s in statuses_p1):
                r.bad(i, "P1-ROW", "entry point '%s' has no CLASSICAL or NO-TLS row" % entry)

    # Mode rules
    nc = by_name.get("Not checked")
    nc_lines = [raw.strip() for _, raw in nc["body"] if raw.strip()] if nc else []
    nc_text = "\n".join(nc_lines)
    nc_flat = " ".join(nc_text.split())
    if mode == "hostnames-only":
        if rows_of.get("Hop 2: edge to backend"):
            r.bad(by_name["Hop 2: edge to backend"]["line"], "MODE-HOSTNAMES", "hostnames-only mode has no hop 2 row")
        for name in HOP_TYPES:
            for i, row in rows_of.get(name, []):
                if row["Evidence type"] == "config":
                    r.bad(i, "MODE-HOSTNAMES", "hostnames-only mode has no cloud access, so no config evidence")
        if nc and "No cloud access." not in nc_text:
            r.bad(nc["line"], "MODE-HOSTNAMES", "'Not checked' needs the line 'No cloud access. ...'")
    for prov in sorted(docs_providers):
        if nc and ("%s: docs only" % prov) not in nc_text:
            r.bad(nc["line"], "DOCS-ONLY", "'Not checked' needs '%s: docs only'" % prov)
    if nc and tested_hostname and ADDRESS_LINE not in nc_flat:
        r.bad(nc["line"], "ADDRESS-LINE",
              "a row has a test of a hostname, so 'Not checked' needs the two sentences '%s'" % ADDRESS_LINE)
    if nc:
        if "This skill does not cover:" not in nc_text:
            r.bad(nc["line"], "NOT-CHECKED-FIXED", "'Not checked' has no 'This skill does not cover:' line")
        if not nc_lines or nc_lines[-1].lstrip("- ").strip() != SHARE_LINE:
            r.bad(nc["line"], "NOT-CHECKED-FIXED", "the last line must be the share warning")

    # Offers
    for i, raw in enumerate(lines, 1):
        if OFFER_RE.search(raw):
            r.bad(i, "NO-OFFER", "the report offers to apply the changes")
    return r.out


def main(argv):
    skill_dir = None
    match_version = True
    files = []
    args = list(argv)
    here = os.path.dirname(os.path.abspath(__file__))
    while args:
        a = args.pop(0)
        if a == "--skill-dir" and args:
            skill_dir = args.pop(0)
        elif a == "--no-version-match":
            match_version = False
        elif a == "--list-rules":
            print("Checked:")
            for rid, text in RULES:
                print("  %-22s %s" % (rid, text))
            print("Not checked:")
            for text in NOT_CHECKED:
                print("  - " + text)
            return 0
        elif a in ("-h", "--help"):
            print("Usage: check-report.sh [--skill-dir DIR] [--no-version-match] [--list-rules] REPORT...")
            return 0
        elif a.startswith("-") and a != "-":
            print("check-report: unknown option %s" % a, file=sys.stderr)
            return 2
        else:
            files.append(a)
    if not files:
        print("check-report: no report file given.", file=sys.stderr)
        return 2
    if skill_dir is None:
        skill_dir = os.path.join(here, "..", "skills", "pq-tls-audit")
    try:
        evidence_ids = load_evidence_ids(skill_dir)
        traps = load_traps(skill_dir)
        skill_version = load_version(skill_dir)
    except OSError as e:
        print("check-report: cannot read the skill directory: %s" % e, file=sys.stderr)
        return 2
    bad = 0
    for path in files:
        try:
            out = check(path, skill_dir, evidence_ids, traps, skill_version, match_version)
        except OSError as e:
            print("check-report: cannot read %s: %s" % (path, e), file=sys.stderr)
            return 2
        for line in out:
            print(line)
        bad += len(out)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
