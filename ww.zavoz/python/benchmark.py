"""Сравнение пяти запросов на отдельном стенде с полным снимком Olist."""
import argparse
import json
import os
import re
from pathlib import Path
from statistics import median

import psycopg
from psycopg import sql

ROOT = Path(__file__).resolve().parents[1]
INDEXES = {
    3: "orders_purchased_at_idx",
    5: "order_items_seller_idx",
    6: "geo_zip_idx",
    7: "payments_method_amount_idx",
    8: "reviews_score_answered_idx",
}


def explain(connection, statement):
    payload = connection.execute(
        "EXPLAIN (ANALYZE, BUFFERS, TIMING OFF, SUMMARY ON, FORMAT JSON) " + statement
    ).fetchone()[0]
    return payload[0]


def measure(connection, queries, repeats):
    results = {}
    for number in INDEXES:
        statement = queries[number]
        explain(connection, statement)  # Прогрев одинаковый для обеих фаз.
        plans = [explain(connection, statement) for _ in range(repeats)]
        results[number] = {
            "execution_ms": [plan["Execution Time"] for plan in plans],
            "median_plan": sorted(plans, key=lambda plan: plan["Execution Time"])[repeats // 2],
        }
    return results


def scans(plan):
    result = []
    if "Scan" in plan["Node Type"] and ("Relation Name" in plan or "Index Name" in plan):
        relation = plan.get("Relation Name", plan.get("Index Name"))
        item = f"{plan['Node Type']} ({relation})"
        if "Index Name" in plan and "Relation Name" in plan:
            item += f" [{plan['Index Name']}]"
        result.append(item)
    for child in plan.get("Plans", []):
        result.extend(scans(child))
    return list(dict.fromkeys(result))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=ROOT / "docs" / "benchmark")
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    source = (ROOT / "sql" / "queries.sql").read_text(encoding="utf-8")
    sections = re.split(r"(?m)^-- [1-8]\. ", source)[1:]
    queries = {number: "\n".join(section.splitlines()[1:]).strip()
               for number, section in enumerate(sections, start=1)}
    ddl = (ROOT / "sql" / "indexes.sql").read_text(encoding="utf-8")
    repeats = 7
    with psycopg.connect(os.environ.get("OLIST_DSN", ""), autocommit=True, prepare_threshold=None) as conn:
        with conn.transaction(force_rollback=True):
            version = conn.execute("SELECT version()").fetchone()[0]
            shared_buffers = conn.execute("SHOW shared_buffers").fetchone()[0]
            checksum = conn.execute(
                "SELECT archive_sha256 FROM control.import_runs ORDER BY run_id DESC LIMIT 1"
            ).fetchone()
            if checksum is None:
                raise RuntimeError("Сначала загрузите снимок Olist.")
            conn.execute("SET LOCAL jit = off")
            conn.execute("SET LOCAL max_parallel_workers_per_gather = 0")
            for name in INDEXES.values():
                conn.execute(sql.SQL("DROP INDEX IF EXISTS {}").format(sql.Identifier("market", name)))
            before = measure(conn, queries, repeats)
            conn.execute(ddl)
            after = measure(conn, queries, repeats)
        # Транзакция откатила только экспериментальные изменения схемы.
    result = {"postgres": version, "shared_buffers": shared_buffers,
              "snapshot_sha256": checksum[0], "repeats": repeats,
              "before": before, "after": after}
    (args.out / "plans.json").write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    lines = [
        f"PostgreSQL: {version}. Shared buffers: {shared_buffers}.",
        f"\nSHA-256 архива: `{checksum[0]}`.",
        "\n| Запрос | Индекс | До, мс | После, мс | Shared hit/read до → после | Сканы до → после |",
        "|---|---|---:|---:|---|---|",
    ]
    for number, index in INDEXES.items():
        old, new = before[number], after[number]
        old_root, new_root = old["median_plan"]["Plan"], new["median_plan"]["Plan"]
        block_counts = " → ".join(
            f"{plan.get('Shared Hit Blocks', 0)}/{plan.get('Shared Read Blocks', 0)}"
            for plan in (old_root, new_root)
        )
        scan_changes = " → ".join(", ".join(scans(root)) for root in (old_root, new_root))
        line = (f"| {number} | `{index}` | {median(old['execution_ms']):.3f} | "
                f"{median(new['execution_ms']):.3f} | {block_counts} | "
                f"{scan_changes} |")
        lines.append(line)
    (args.out / "results.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("\n".join(lines))


if __name__ == "__main__":
    main()

