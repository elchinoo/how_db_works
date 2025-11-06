# Visual Comparison: Sequential Scan vs Index Scan

## Query Under Analysis
```sql
SELECT id, nome, email
FROM demo_pessoas
WHERE status = 'ativo'
  AND created_at >= now() - interval '30 days'
ORDER BY created_at DESC
LIMIT 10;
```

## Part 1: WITHOUT INDEX (Sequential Scan)

```
┌────────────────────────────────────────────────────────────────┐
│                      EXECUTION PLAN                             │
└────────────────────────────────────────────────────────────────┘

Limit  (cost=1234.56..1234.58 rows=10)
  │
  └─► Sort  (cost=1234.56..1289.67 rows=22000)
       │     Sort Key: created_at DESC
       │     Sort Method: top-N heapsort
       │
       └─► Seq Scan on demo_pessoas  (cost=0.00..890.00 rows=22000)
            │     Filter: ((status = 'ativo'::text) AND 
            │              (created_at >= (now() - '30 days'::interval)))
            │     Rows Removed by Filter: 3000
            │
            └─► [READS ENTIRE TABLE]
```

### Visual Flow

```
┌─────────────────────────────────────────────────────────────────┐
│ 1. SEQUENTIAL SCAN                                              │
│    ┌───────────────────────────────────────────────────────┐   │
│    │  Table: demo_pessoas                                  │   │
│    │  ┌──────┬──────┬──────┬──────┬──────┬──────┬──────┐  │   │
│    │  │ Row1 │ Row2 │ Row3 │ Row4 │ Row5 │ ...  │ RowN │  │   │
│    │  └──────┴──────┴──────┴──────┴──────┴──────┴──────┘  │   │
│    │  └── Scan EVERY row, apply WHERE filter ──┘          │   │
│    └───────────────────────────────────────────────────────┘   │
│    ↓ Rows after filter: ~22,000                                │
└─────────────────────────────────────────────────────────────────┘
                              ↓
┌─────────────────────────────────────────────────────────────────┐
│ 2. SORT (In Memory or Disk)                                     │
│    ┌───────────────────────────────────────────────────────┐   │
│    │  Sort Buffer (work_mem)                               │   │
│    │  ┌──────────────────────────────────────────────┐     │   │
│    │  │  All 22,000 rows                             │     │   │
│    │  │  Sorted by created_at DESC                   │     │   │
│    │  │  Using quicksort/heapsort algorithm          │     │   │
│    │  └──────────────────────────────────────────────┘     │   │
│    └───────────────────────────────────────────────────────┘   │
│    ↓ Top-N heapsort optimization keeps only top 10             │
└─────────────────────────────────────────────────────────────────┘
                              ↓
┌─────────────────────────────────────────────────────────────────┐
│ 3. LIMIT                                                         │
│    ┌───────────────────────────────────────────────────────┐   │
│    │  Return top 10 rows                                   │   │
│    │  ┌──────┬──────┬──────┬─────┬──────┐                 │   │
│    │  │ Row1 │ Row2 │ Row3 │ ... │ Row10│                 │   │
│    │  └──────┴──────┴──────┴─────┴──────┘                 │   │
│    └───────────────────────────────────────────────────────┘   │
│    ↓ Final result: 10 rows                                     │
└─────────────────────────────────────────────────────────────────┘
```

### Performance Characteristics

| Metric                  | Value                  |
|-------------------------|------------------------|
| Rows Scanned            | 25,000 (entire table) |
| Rows Filtered           | 22,000                |
| Rows Sorted             | 22,000                |
| Rows Returned           | 10                    |
| Buffers Read            | ~200 pages            |
| Sort Method             | top-N heapsort        |
| Estimated Cost          | 1234.56               |
| Execution Time          | ~15-30ms              |

### Why This Plan?

- ❌ No index on `status` or `created_at`
- ❌ Must scan entire table to find matching rows
- ❌ Must sort all matching rows
- ⚠️  Expensive for large tables

---

## Part 2: WITH INDEX (Index Scan)

```
┌────────────────────────────────────────────────────────────────┐
│                      EXECUTION PLAN                             │
└────────────────────────────────────────────────────────────────┘

Limit  (cost=0.29..12.34 rows=10)
  │
  └─► Index Scan using idx_demo_pessoas_created_at on demo_pessoas
           (cost=0.29..2678.45 rows=22000)
        │     Index Cond: (created_at >= (now() - '30 days'::interval))
        │     Filter: (status = 'ativo'::text)
        │     Rows Removed by Filter: 3
        │
        └─► [SCANS INDEX IN ORDER]
```

### Visual Flow

```
┌─────────────────────────────────────────────────────────────────┐
│ INDEX: idx_demo_pessoas_created_at (created_at DESC)            │
│                                                                  │
│  Index Structure (B-Tree, sorted DESC):                         │
│  ┌────────────────────────────────────────────────────────┐    │
│  │ 2025-11-06  →  Row Pointer (TID: page 45, offset 12)  │    │
│  │ 2025-11-05  →  Row Pointer (TID: page 44, offset 3)   │    │
│  │ 2025-11-04  →  Row Pointer (TID: page 43, offset 7)   │    │
│  │ 2025-11-03  →  Row Pointer (TID: page 42, offset 15)  │    │
│  │    ...                                                 │    │
│  │ 2025-10-07  →  Row Pointer (TID: page 12, offset 8)   │ ◄─┐│
│  │ 2025-10-06  ──► [STOPS HERE - 30 days ago]            │   ││
│  │    ...                                                 │   ││
│  └────────────────────────────────────────────────────────┘   ││
│                                                                ││
│  ┌─ Execution Flow ─────────────────────────────────────────┐ ││
│  │ 1. Start at top of index (most recent date)             │ ││
│  │ 2. Scan downward in DESC order                          │ ││
│  │ 3. For each entry >= 30 days ago:                       │ ││
│  │    a. Follow pointer to heap (table row)                │ ││
│  │    b. Check filter: status = 'ativo'                    │ ││
│  │    c. If matches, count toward LIMIT                    │ ││
│  │ 4. STOP after finding 10 matching rows                  │ ││
│  │ 5. Early termination! Don't scan rest of index          │ ││
│  └─────────────────────────────────────────────────────────┘ ││
│                                                                ││
└────────────────────────────────────────────────────────────────┘│
                                                                  │
┌─────────────────────────────────────────────────────────────────┤
│ TABLE: demo_pessoas                                             │
│                                                                  │
│  Only accesses specific pages pointed to by index:              │
│  ┌────────┬────────┬────────┬────────┬────────┬────────┐       │
│  │ Page 1 │ Page 2 │  ...   │Page 42 │Page 43 │Page 45 │       │
│  └────────┴────────┴────────┴────────┴────────┴────────┘       │
│     ↑ Not read     ↑ Not read    ↑ Read  ↑ Read  ↑ Read        │
│                                                                  │
│  Heap Fetches: Only ~13 rows (10 matches + 3 filtered)          │
└──────────────────────────────────────────────────────────────────┘
                              ↓
┌─────────────────────────────────────────────────────────────────┐
│ RESULT                                                           │
│    ┌───────────────────────────────────────────────────────┐   │
│    │  10 rows (already in correct order!)                  │   │
│    │  ┌──────┬──────┬──────┬─────┬──────┐                 │   │
│    │  │ Row1 │ Row2 │ Row3 │ ... │ Row10│                 │   │
│    │  └──────┴──────┴──────┴─────┴──────┘                 │   │
│    └───────────────────────────────────────────────────────┘   │
│    ↓ Final result: 10 rows (NO SORT NEEDED!)                   │
└─────────────────────────────────────────────────────────────────┘
```

### Performance Characteristics

| Metric                  | Value                  |
|-------------------------|------------------------|
| Rows Scanned (index)    | ~13 entries            |
| Rows Fetched (heap)     | ~13 rows               |
| Rows Filtered           | 3                      |
| Rows Sorted             | 0 (already sorted!)    |
| Rows Returned           | 10                     |
| Buffers Read            | ~5 pages               |
| Sort Method             | None                   |
| Estimated Cost          | 12.34                  |
| Execution Time          | ~0.5-2ms               |

### Why This Plan?

- ✅ Index on `created_at DESC` matches ORDER BY
- ✅ Index pre-sorted in required order
- ✅ Can scan index and stop early (LIMIT)
- ✅ Only accesses necessary rows
- ✅ No sort operation needed!

---

## Side-by-Side Comparison

```
┌─────────────────────────────┬─────────────────────────────┐
│     WITHOUT INDEX           │       WITH INDEX            │
│     (Sequential Scan)       │       (Index Scan)          │
├─────────────────────────────┼─────────────────────────────┤
│                             │                             │
│  1. Read ENTIRE table       │  1. Read index (sorted)     │
│     └─► 25,000 rows         │     └─► ~13 entries         │
│                             │                             │
│  2. Apply filters           │  2. Follow index pointers   │
│     └─► 22,000 match        │     └─► ~13 heap fetches    │
│                             │                             │
│  3. Sort 22,000 rows        │  3. Apply remaining filter  │
│     └─► In memory/disk      │     └─► 10 matches          │
│                             │                             │
│  4. Take top 10             │  4. Return (already sorted!)│
│     └─► Final result        │     └─► Final result        │
│                             │                             │
├─────────────────────────────┼─────────────────────────────┤
│ Cost: 1234.56               │ Cost: 12.34                 │
│ Time: ~15-30ms              │ Time: ~0.5-2ms              │
│ Buffers: ~200 pages         │ Buffers: ~5 pages           │
├─────────────────────────────┼─────────────────────────────┤
│ ❌ Full table scan          │ ✅ Direct access            │
│ ❌ Must sort                │ ✅ Pre-sorted               │
│ ❌ High I/O                 │ ✅ Low I/O                  │
│ ❌ Slow for large tables    │ ✅ Fast for any size        │
└─────────────────────────────┴─────────────────────────────┘

SPEEDUP: ~10-15x faster with index!
```

---

## Cost Analysis Breakdown

### Sequential Scan Total Cost: 1234.56

```
Seq Scan Cost:                           890.00
  = seq_page_cost × pages                (1.0 × 200 = 200)
  + cpu_tuple_cost × tuples              (0.01 × 25000 = 250)
  + cpu_operator_cost × predicates       (0.0025 × 50000 = 125)
  + ...                                  (≈ 315)

Sort Cost:                               344.56
  = Sort startup                         (100)
  + Sort per-tuple cost                  (0.01 × 22000 = 220)
  + Comparison cost                      (≈ 24.56)

Total: 890.00 + 344.56 = 1234.56
```

### Index Scan Total Cost: 12.34

```
Index Scan Cost:                         12.34
  = Index startup                        0.29
  + Index entries read                   (0.0025 × 13 = 0.03)
  + Heap fetches                         (0.01 × 13 = 0.13)
  + cpu_operator_cost × filters          (0.0025 × 13 = 0.03)
  + Early termination benefit            (huge savings!)
  + ...                                  (≈ 11.86)

Sort Cost:                               0
  (Not needed - index already sorted!)

Total: 12.34
```

### Cost Savings

```
Without Index:  1234.56
With Index:       12.34
─────────────────────────
Savings:        1222.22  (99% reduction!)
```

---

## Index Structure Visualization

### B-Tree Index on `created_at DESC`

```
                     ┌──────────────┐
                     │  Root Node   │
                     │  2025-08-01  │
                     └───────┬──────┘
                             │
            ┌────────────────┴────────────────┐
            ↓                                 ↓
     ┌──────────────┐                  ┌──────────────┐
     │ Branch Node  │                  │ Branch Node  │
     │  2025-10-01  │                  │  2025-06-01  │
     └──────┬───────┘                  └──────┬───────┘
            │                                 │
      ┌─────┴─────┐                     ┌─────┴─────┐
      ↓           ↓                     ↓           ↓
┌──────────┐ ┌──────────┐        ┌──────────┐ ┌──────────┐
│Leaf Node │ │Leaf Node │        │Leaf Node │ │Leaf Node │
├──────────┤ ├──────────┤        ├──────────┤ ├──────────┤
│2025-11-06│ │2025-10-20│        │2025-07-15│ │2025-05-10│
│  → TID1  │ │  → TID50 │        │  → TID89 │ │  → TID120│
├──────────┤ ├──────────┤        ├──────────┤ ├──────────┤
│2025-11-05│ │2025-10-19│        │2025-07-14│ │2025-05-09│
│  → TID2  │ │  → TID51 │        │  → TID90 │ │  → TID121│
├──────────┤ ├──────────┤        ├──────────┤ ├──────────┤
│   ...    │ │   ...    │        │   ...    │ │   ...    │
└──────────┘ └──────────┘        └──────────┘ └──────────┘
     ↑                                             ↑
     └─── Scan starts here (most recent)          │
          Scans forward until condition fails ────┘
          Stops early when LIMIT reached
```

### Index Scan Process

1. **Navigate to starting point** (most recent date)
   - Follow root → branch → leaf
   - Cost: ~3-4 page reads

2. **Scan leaf pages sequentially**
   - Already sorted DESC
   - Check: `created_at >= now() - 30 days`
   - For each match: fetch heap tuple, check filter

3. **Early termination**
   - Stop after 10 qualifying rows
   - Don't scan remaining index entries
   - Huge savings!

---

## Buffer Usage Comparison

### Without Index (Sequential Scan)

```
Buffers: shared hit=195 read=5
         ↑               ↑
         │               └─ Pages read from disk
         └─ Pages found in shared_buffers (cache)

Total pages accessed: 200
Table size: ~200 pages (most of table)
```

### With Index (Index Scan)

```
Buffers: shared hit=4 read=1
         ↑             ↑
         │             └─ 1 page from disk (index)
         └─ 4 pages from cache (index + heap)

Total pages accessed: 5
  - Index pages: 3
  - Heap pages: 2
```

### Buffer Savings

```
Pages Read Ratio:  5 / 200 = 2.5% (97.5% reduction!)
```

---

## When Would Sequential Scan Be Better?

### Scenario 1: Small Table
```sql
-- Table has only 100 rows
-- Sequential scan is faster than index overhead
```

### Scenario 2: Low Selectivity
```sql
-- Query returns 80% of rows
WHERE status = 'ativo'  -- 80% of rows are 'ativo'

-- Index scan would do:
--   1. Read index entries: 20,000
--   2. Fetch heap tuples: 20,000
--   3. Random I/O is expensive
-- 
-- Sequential scan would do:
--   1. Read table once: 25,000 rows
--   2. Sequential I/O is fast
```

### Scenario 3: Outdated Statistics
```sql
-- ANALYZE not run recently
-- Planner thinks table is small or selectivity is low
-- Solution: Run ANALYZE!
```

### PostgreSQL's Decision Process

```
if (estimated_cost_seqscan < estimated_cost_indexscan) {
    use_sequential_scan();
} else {
    use_index_scan();
}
```

---

## Additional Index Optimization Ideas

### 1. Composite Index (Even Better!)
```sql
CREATE INDEX idx_compound ON demo_pessoas(status, created_at DESC);

-- Benefits:
--   ✅ Both WHERE conditions use index
--   ✅ Even fewer heap fetches
--   ✅ Better selectivity
```

### 2. Covering Index (Index-Only Scan)
```sql
CREATE INDEX idx_covering ON demo_pessoas(created_at DESC, status, id, nome, email);

-- Benefits:
--   ✅ ALL columns in index
--   ✅ No heap access needed!
--   ✅ Fastest possible scan
--   ⚠️  Larger index size
```

### 3. Partial Index (Smaller, Targeted)
```sql
CREATE INDEX idx_partial ON demo_pessoas(created_at DESC)
WHERE status = 'ativo';

-- Benefits:
--   ✅ Smaller index (only 'ativo' rows)
--   ✅ Faster scans
--   ✅ Less maintenance overhead
--   ⚠️  Only for status = 'ativo' queries
```

---

## Summary: Key Takeaways

1. **Indexes Transform Performance**
   - 99% cost reduction (1234.56 → 12.34)
   - 10-15x execution time improvement
   - 97.5% fewer pages read

2. **Index + ORDER BY Synergy**
   - Index sorted DESC matches ORDER BY
   - Eliminates expensive sort operation
   - Pre-sorted data is free!

3. **LIMIT Enables Early Termination**
   - With index: stop after 10 matches
   - Without index: must scan and sort all
   - Huge benefit for "top N" queries

4. **Cost-Based Optimization Works**
   - PostgreSQL evaluates multiple plans
   - Chooses cheapest based on statistics
   - Run ANALYZE to keep stats current!

5. **Not All Queries Benefit**
   - Small tables: overhead not worth it
   - Low selectivity: seq scan faster
   - Know your data and access patterns

---

**Use these visuals on slides or draw them on whiteboard during presentation!**
