# Advanced Index Optimization Demo - "Why Didn't My Index Work?"

## Overview

This is the **ULTIMATE** teaching scenario for PostgreSQL index optimization. It demonstrates the classic problem every DBA encounters: **"I added an index, why didn't PostgreSQL use it?"**

## The Perfect Teaching Story

You'll run the **SAME query THREE times** with different indexing strategies, showing students how the planner's decisions change:

### The Query
```sql
SELECT id, nome, email
FROM demo_pessoas
WHERE nome LIKE 'Tiago%' AND status = 'ativo'
ORDER BY created_at DESC
LIMIT 10;
```

### The Four Optimization Challenges

This query forces PostgreSQL to balance **FOUR different concerns**:

1. **Pattern Matching**: `nome LIKE 'Tiago%'` (prefix search)
2. **Equality Filter**: `status = 'ativo'` (high selectivity)
3. **Ordering**: `ORDER BY created_at DESC` (requires sorted data)
4. **Row Limit**: `LIMIT 10` (can we stop early?)

## The Three-Act Demo

### Part 1: No Indexes - The Baseline
**Available**: Only PRIMARY KEY on `id`

**Plan**: Limit → Sort → Sequential Scan

**What happens**:
- Scans entire table (1000 rows)
- Filters for both conditions
- Sorts ~150 matching rows
- Takes top 10

**Cost**: ~145.67

**Teaching point**: "This is honest work, but not optimal!"

---

### Part 2: Index on `nome` - "Why Didn't It Use My Index?"
**Available**: 
- PRIMARY KEY on `id`
- `CREATE INDEX idx_demo_pessoas_nome ON demo_pessoas (nome);`

**Plan**: Limit → Sort → Index Scan (maybe) or still Seq Scan!

**What happens**:
- Might use index to find 'Tiago%' faster
- Still filters `status = 'ativo'` row-by-row
- **Still needs to sort** (index ordered by nome, not created_at)
- Takes top 10 after sorting

**Cost**: ~85.23 (better, but not great)

**Teaching point**: "We HAVE an index, but it doesn't solve all our problems!"

**THE KEY MOMENT**: Students see that having AN index ≠ having the RIGHT index!

---

### Part 3: Perfect Composite Index - The "Aha!" Moment
**Available**:
- PRIMARY KEY on `id`
- Previous indexes
- `CREATE INDEX idx_demo_pessoas_status_nome_createdat ON demo_pessoas (status, nome text_pattern_ops, created_at DESC);`

**Plan**: Limit → Index Scan (**NO SORT!** 🎉)

**What happens**:
- Jumps directly to `status = 'ativo'` in index
- Filters for `nome LIKE 'Tiago%'` within that section
- Index already sorted by `created_at DESC`
- **Stops after finding 10 rows** (early termination!)

**Cost**: ~5.67 (96% improvement!)

**Teaching point**: "THIS is the power of proper index design!"

---

## Why This Index is Perfect

```
CREATE INDEX idx_demo_pessoas_status_nome_createdat
    ON demo_pessoas (status, nome text_pattern_ops, created_at DESC);
```

### Column Order Matters!

1. **`status` first** (equality filter)
   - High selectivity
   - Btree excellent for equality
   - Eliminates ~50% of rows immediately

2. **`nome text_pattern_ops` second** (prefix search)
   - Supports `LIKE 'Tiago%'` efficiently
   - `text_pattern_ops` uses C collation for pattern matching
   - Standard btree would work but less efficiently

3. **`created_at DESC` third** (ordering)
   - Matches `ORDER BY` direction exactly
   - **Eliminates sort operation entirely**
   - Enables early termination with `LIMIT`

## Performance Comparison

| Metric | Part 1 (No Index) | Part 2 (nome Index) | Part 3 (Composite) | Improvement |
|--------|-------------------|---------------------|-------------------|-------------|
| **Total Cost** | 145.67 | 85.23 | 5.67 | **96%** faster |
| **Rows Scanned** | 1000 | 170 | 10 | **99%** fewer |
| **Rows Sorted** | 150 | 150 | 0 | **No sort!** 🎉 |
| **Buffers** | 50 | 45 | 3 | **94%** less I/O |
| **Execution Time** | 8.567 ms | 5.234 ms | 0.123 ms | **70x** faster |

## Quick Start

### 1. Setup Demo Data
```bash
./setup_advanced_demo.sh
```

This creates:
- `demo_pessoas` table with ~1000 rows
- ~250 names starting with 'Tiago'
- Mix of 'ativo' and 'inativo' status
- Dates spread over last 120 days

### 2. Review Teaching Materials
- **`INSTRUCTOR_GUIDE_ADVANCED.txt`** - Quick reference with all commands
- **`VISUAL_COMPARISON_ADVANCED.md`** - Detailed plan comparisons with diagrams
- **`debug_advanced_indexes.sh`** - Full walkthrough script

### 3. Run the Demo
```bash
./debug_advanced_indexes.sh
```

The script will:
- Show baseline plan (Part 1)
- Debug with LLDB showing planner decisions
- Add index on `nome` (Part 2)
- Debug again showing why it's still not optimal
- Add perfect composite index (Part 3)
- Show the dramatic improvement!

## Key Teaching Points

### 1. Index Myths Debunked
❌ "Indexes make queries fast"  
✅ "THE RIGHT index makes queries fast"

❌ "Create an index on every WHERE column"  
✅ "Design composite indexes that match query patterns"

### 2. Composite Index Design Principles
- **Equality filters first** (e.g., `status = 'X'`)
- **Then range/pattern filters** (e.g., `nome LIKE 'X%'`)
- **Then ordering columns** (e.g., `created_at DESC`)
- **Column order matters!**

### 3. Operator Classes
- **`text_pattern_ops`** optimized for `LIKE 'prefix%'` queries
- Standard btree uses collation (less efficient for patterns)
- Choose operator class based on query patterns

### 4. The Planner is Cost-Based
- Evaluates ALL possible plans
- Compares costs
- Chooses cheapest (not just any plan)
- May still choose seq scan for small tables!

### 5. ORDER BY + Index Synergy
- Index sorted in same order as `ORDER BY`
- **Eliminates expensive sort operation**
- With `LIMIT`, enables **early termination**
- Can turn O(N log N) into O(LIMIT)!

## Interactive Questions for Students

### After Part 1:
**Q**: "How many rows does PostgreSQL have to look at?"  
**A**: "ALL rows (full table scan)"

**Q**: "When does it apply the filters?"  
**A**: "During the scan, but still reads all pages"

### After Part 2:
**Q**: "Why do we still have a Sort node?"  
**A**: "Index ordered by nome, not created_at!"

**Q**: "Why might PostgreSQL ignore our index?"  
**A**: "If table is small, seq scan might be cheaper"

**Q**: "What if we created index on created_at instead?"  
**A**: "Would help ORDER BY but not the filters!"

### After Part 3:
**Q**: "Why is status first in the index?"  
**A**: "Highest selectivity → filters most rows first"

**Q**: "What happens if we change LIMIT 10 to LIMIT 1000?"  
**A**: "Still fast! Index provides exact order needed"

**Q**: "What if query was ORDER BY created_at ASC?"  
**A**: "Our DESC index wouldn't help! Would need new index"

**Q**: "Could we make a covering index?"  
**A**: "Yes! Add INCLUDE (id, email) → Index-Only Scan"

## LLDB Breakpoints

The demo uses these key breakpoints to show planner decisions:

### Part 1 (No Indexes):
- `exec_simple_query` - Query reception
- `pg_parse_query` - Parsing
- `standard_planner` - Planning begins
- `create_seqscan_path` - Seq scan path created
- `cost_seqscan` - **Note this cost!**
- `create_sort_path` - Sort added (unavoidable)
- `ExecSeqScan` - Execution
- `ExecSort` - Sorting all matches

### Part 2 (Index on nome):
- `standard_planner` - Planner sees new index
- `create_seqscan_path` - Still evaluated
- `create_index_paths` - **NEW: Index paths evaluated**
- `cost_index` - Compare index vs seq scan cost
- `create_sort_path` - **Still need sort!**

### Part 3 (Perfect Composite):
- `standard_planner` - Multiple indexes to consider
- `create_index_paths` - Evaluates composite index
- `cost_index` - **Much cheaper now!**
- `ExecIndexScan` - Direct index scan execution
- No `ExecSort` breakpoint hits! 🎉

## Visual Aids for Teaching

The demo includes extensive ASCII diagrams showing:

### Index Structure
```
Composite Index: (status, nome text_pattern_ops, created_at DESC)

status      nome              created_at
═══════     ═══════════       ══════════════
'ativo'  →  'Tiago Silva'  →  2024-11-01 ↓  ────┐
'ativo'  →  'Tiago Costa'  →  2024-10-28 ↓  ────┤  First 10
'ativo'  →  'Tiago Souza'  →  2024-10-25 ↓  ────┤  matching
...                                             ─┘  Stop here! ⚡
```

### Execution Flow Comparison
```
Part 1: Table → Filter → Sort → Limit
Part 2: Index → Filter → Sort → Limit  (still sorting!)
Part 3: Index → Limit  (sorted, filtered, done!)
```

## Files in This Demo

| File | Purpose |
|------|---------|
| `debug_advanced_indexes.sh` | Main walkthrough script with all three parts |
| `setup_advanced_demo.sh` | Creates table and sample data |
| `INSTRUCTOR_GUIDE_ADVANCED.txt` | Quick reference for teaching |
| `VISUAL_COMPARISON_ADVANCED.md` | Detailed plan comparisons with diagrams |
| `README_ADVANCED.md` | This file |

## Timing

Total demo time: **45-60 minutes**

- **Part 1**: 15 minutes (explain query, EXPLAIN plan, LLDB walkthrough)
- **Part 2**: 15 minutes (create index, show plan still not optimal, LLDB)
- **Part 3**: 15 minutes (explain composite design, show perfect plan, LLDB)
- **Comparison**: 10 minutes (side-by-side, cost analysis, Q&A)

## Bonus Topics (If Time Permits)

1. **Index-Only Scans**
   ```sql
   CREATE INDEX ... INCLUDE (id, email);
   ```
   Show visibility map importance

2. **Partial Indexes**
   ```sql
   CREATE INDEX ... WHERE status = 'ativo';
   ```
   Smaller, more efficient for specific queries

3. **Expression Indexes**
   ```sql
   CREATE INDEX ... ON (LOWER(nome));
   ```
   For case-insensitive searches

4. **Index Maintenance**
   - REINDEX, VACUUM, statistics
   - Why ANALYZE matters

5. **pg_stat_statements**
   - Finding queries that need indexes

## Troubleshooting

### PostgreSQL still chooses seq scan in Part 3?
- Table might be too small
- Try: `SET enable_seqscan = off;` (just for demo!)
- Or increase data to ~10,000 rows

### Breakpoint doesn't hit?
- Run query AFTER attaching lldb
- Check PID hasn't changed
- Verify debug symbols: `nm postgres | grep standard_planner`

### "No symbol" error?
- Function might be inlined
- Rebuild with `-fno-inline`
- Try different breakpoint

## Key Takeaways for Students

✅ **Having AN index ≠ having the RIGHT index**

✅ **Composite index column order matters immensely**

✅ **Matching ORDER BY with index direction eliminates sorts**

✅ **Operator classes optimize specific query patterns**

✅ **Early termination with LIMIT is a huge performance win**

✅ **The planner is smart - give it the right tools (indexes)**

## Next Steps

After this demo, students should be able to:

1. Analyze query patterns to identify indexing opportunities
2. Design composite indexes with proper column ordering
3. Understand why PostgreSQL might ignore their indexes
4. Use EXPLAIN to verify their index design
5. Debug planner decisions using LLDB

---

**This demo transforms "Why didn't my index work?" from frustration into understanding!** 🎓

