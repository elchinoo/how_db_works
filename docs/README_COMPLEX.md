# Complex Query Walkthrough - README

## 🎯 Overview

This is an advanced demonstration showing how PostgreSQL handles a **real-world query** with filtering, sorting, and limits. Unlike the simple "SELECT 1" demo, this shows:

- **Sequential Scan vs Index Scan** comparison
- **Cost-based optimization** in action
- **ORDER BY optimization** with indexes
- **LIMIT early termination**
- **Buffer usage** and I/O patterns

## 📊 The Query

```sql
SELECT id, nome, email
FROM demo_pessoas
WHERE status = 'ativo'
  AND created_at >= now() - interval '30 days'
ORDER BY created_at DESC
LIMIT 10;
```

This query:
- Filters by status (equality)
- Filters by date range (30 days)
- Sorts by date (descending)
- Returns top 10 results

## 🎬 Two-Part Demonstration

### Part 1: WITHOUT Indexes
Shows the baseline performance with sequential scanning:
- Full table scan
- In-memory sort
- Higher cost and execution time

### Part 2: WITH Indexes
Shows optimized performance with proper indexes:
- Index scan (pre-sorted!)
- No sort operation needed
- Early termination with LIMIT
- 10-15x performance improvement

## 🚀 Quick Start

### 1. Setup Demo Data
```bash
./setup_complex_demo.sh
```

This will:
- Load data into `demo_pessoas` table
- Show table statistics
- Display the initial query plan (without indexes)

### 2. Run the Walkthrough

**Terminal 1** - PostgreSQL client:
```bash
./build/bin/psql -d postgres
```

**Terminal 2** - Debug script:
```bash
# Open the script in an editor
code debug_complex.sh

# Or view it with less
less debug_complex.sh

# Find the backend PID
ps aux | grep postgres | grep idle
```

**Terminal 3** - Instructor guide:
```bash
# Keep this open for quick reference
cat INSTRUCTOR_GUIDE_COMPLEX.txt
```

### 3. Manual Walkthrough

Follow `debug_complex.sh` step by step:
1. Read the comments (explanations)
2. Copy the LLDB commands
3. Paste into LLDB
4. Explain to students what you see
5. Move to next section

## 📚 Supporting Documents

| File | Purpose |
|------|---------|
| `debug_complex.sh` | Main walkthrough script (manual execution) |
| `INSTRUCTOR_GUIDE_COMPLEX.txt` | Quick reference for teaching |
| `VISUAL_COMPARISON.md` | Detailed diagrams and explanations |
| `setup_complex_demo.sh` | Automated setup script |

## 🎓 What Students Will Learn

### Core Concepts

1. **Cost-Based Optimization**
   - PostgreSQL evaluates multiple execution plans
   - Compares estimated costs
   - Chooses the cheapest plan
   - Based on table statistics (ANALYZE)

2. **Index Selection**
   - When to use indexes
   - When sequential scan is better
   - Impact on query performance
   - Index + ORDER BY synergy

3. **Execution Plans**
   - Tree structure of plan nodes
   - Sequential Scan vs Index Scan
   - Sort operations
   - Limit operations

4. **Performance Optimization**
   - Index design principles
   - Query tuning strategies
   - Understanding EXPLAIN output
   - Monitoring buffer usage

### Specific Topics Covered

- ✅ Parse tree structure for complex queries
- ✅ Query tree with WHERE conditions
- ✅ Path generation (seq scan vs index scan)
- ✅ Cost calculation formulas
- ✅ Sort algorithms (top-N heapsort)
- ✅ Index scan execution
- ✅ Early termination with LIMIT
- ✅ Buffer/cache usage patterns

## 🔬 Experiments to Try

After the basic demo, try these variations:

### 1. Different LIMIT Values
```sql
-- Small LIMIT: Index scan likely
LIMIT 10

-- Large LIMIT: Might switch to seq scan
LIMIT 10000
```

### 2. Different WHERE Conditions
```sql
-- High selectivity (few matches): Index scan
WHERE status = 'rare_value'

-- Low selectivity (many matches): Seq scan might be better
WHERE status = 'ativo'  -- 90% of rows
```

### 3. Remove ORDER BY
```sql
-- Without ORDER BY, no sort needed
-- Index still useful for WHERE clause
SELECT id, nome, email
FROM demo_pessoas
WHERE status = 'ativo'
  AND created_at >= now() - interval '30 days'
LIMIT 10;
```

### 4. Composite Index
```sql
-- Even better: both conditions in one index
CREATE INDEX idx_composite ON demo_pessoas(status, created_at DESC);
```

### 5. Covering Index (Index-Only Scan)
```sql
-- All columns in index = no heap access
CREATE INDEX idx_covering ON demo_pessoas(created_at DESC, status, id, nome, email);
```

### 6. Partial Index
```sql
-- Smaller, targeted index
CREATE INDEX idx_partial ON demo_pessoas(created_at DESC)
WHERE status = 'ativo';
```

### 7. Force Planner Choices
```sql
-- Force index usage (for demo)
SET enable_seqscan = off;

-- Force seq scan (for demo)
SET enable_indexscan = off;

-- Reset to normal
RESET ALL;
```

## 📊 Expected Results

### Without Index
```
Plan: Limit → Sort → Seq Scan
Cost: ~1200-1500
Time: 15-30ms
Buffers: ~200 pages
```

### With Index
```
Plan: Limit → Index Scan
Cost: ~10-15
Time: 0.5-2ms
Buffers: ~5 pages
```

### Performance Improvement
- **Cost**: 99% reduction
- **Time**: 10-15x faster
- **I/O**: 97% fewer pages read

## 🎯 Key Breakpoints

These are the important breakpoints in the walkthrough:

### Planning Phase
```lldb
br set -n standard_planner        # Main planner entry
br set -n create_seqscan_path     # Seq scan path generation
br set -n cost_seqscan            # Seq scan costing
br set -n create_index_paths      # Index path generation
br set -n cost_index              # Index scan costing
br set -n create_sort_path        # Sort path (ORDER BY)
```

### Execution Phase
```lldb
br set -n ExecutorRun             # Executor start
br set -n ExecSeqScan             # Sequential scan execution
br set -n ExecIndexScan           # Index scan execution
br set -n ExecSort                # Sort execution
```

## 💡 Teaching Tips

### Before Starting
1. Show EXPLAIN output first (without debugging)
2. Draw the execution plan on whiteboard
3. Explain cost units (not time!)
4. Discuss when indexes help vs hurt

### During Demo
1. Pause after each stage for questions
2. Compare values between Part 1 and Part 2
3. Show actual cost differences
4. Explain why planner chose each plan

### Key Points to Emphasize
1. **Cost-based**: PostgreSQL evaluates options
2. **Statistics matter**: Run ANALYZE regularly
3. **Index design**: Match query patterns
4. **Trade-offs**: Indexes help reads, slow writes
5. **Not magic**: Understand your workload

### Common Questions

**Q: Why doesn't PostgreSQL always use indexes?**
A: Sometimes seq scan is actually faster (small tables, low selectivity)

**Q: How does PostgreSQL know which plan is cheaper?**
A: Uses statistics from ANALYZE to estimate costs

**Q: What if the estimate is wrong?**
A: Run ANALYZE, increase statistics target, or use planner hints

**Q: Do indexes slow down writes?**
A: Yes, but usually worth it for read-heavy workloads

**Q: How many indexes should I create?**
A: Only what you need. Each index has overhead.

## 🐛 Troubleshooting

### Index Not Being Used

**Problem**: Created index but still seeing seq scan

**Solutions**:
```sql
-- Update statistics
ANALYZE demo_pessoas;

-- Check if index is valid
SELECT * FROM pg_indexes WHERE tablename = 'demo_pessoas';

-- Force index (for testing only!)
SET enable_seqscan = off;
```

### Can't See Cost Differences

**Problem**: Costs are similar between plans

**Solutions**:
- Ensure table has enough data (>10,000 rows)
- Check statistics are up to date
- Verify indexes exist and are valid
- Increase `default_statistics_target` if needed

### Breakpoint Not Hit

**Problem**: LLDB breakpoint doesn't trigger

**Solutions**:
```lldb
# Try regex pattern
br set -r ".*seqscan.*"

# List all breakpoints
br list

# Check function exists
image lookup -n create_seqscan_path
```

### Different Plan Than Expected

**Problem**: PostgreSQL chooses unexpected plan

**Solutions**:
- This is normal! Cost estimates vary
- Explain why (table size, data distribution)
- Show with EXPLAIN (ANALYZE, BUFFERS)
- Good teaching moment!

## 📈 Timing Guide

For a **90-minute session**:

| Time | Activity |
|------|----------|
| 00-10 | Setup, intro, show data |
| 10-20 | Parse tree analysis |
| 20-40 | Part 1: Planning without index |
| 40-50 | Part 1: Execution |
| 50-60 | Create indexes, show new plan |
| 60-75 | Part 2: Planning with index |
| 75-85 | Part 2: Execution |
| 85-90 | Summary, Q&A |

## 🔗 Related Topics

After this demo, consider covering:

- **Bitmap Index Scans** (combining multiple indexes)
- **Parallel Query Execution** (using multiple CPUs)
- **Partition Pruning** (for partitioned tables)
- **JIT Compilation** (for complex expressions)
- **Adaptive Query Optimization** (planner feedback)
- **Index Skip Scan** (PostgreSQL 17+)
- **Incremental Sort** (PostgreSQL 13+)

## 📝 Checklist Before Presenting

- [ ] PostgreSQL compiled with debug symbols (-O0 -g3)
- [ ] Demo data loaded (run setup_complex_demo.sh)
- [ ] Table has sufficient rows for meaningful comparison
- [ ] EXPLAIN output reviewed and understood
- [ ] Backup screenshots prepared (in case LLDB fails)
- [ ] Whiteboard markers ready for diagrams
- [ ] INSTRUCTOR_GUIDE_COMPLEX.txt printed or on second screen
- [ ] Practiced the demo at least once
- [ ] Know the expected costs and times
- [ ] Prepared answers for common questions

## 🎬 Demo Checklist

- [ ] Terminal 1: psql connected
- [ ] Terminal 2: LLDB attached to backend
- [ ] Terminal 3: Instructor guide visible
- [ ] Whiteboard: Draw execution plan
- [ ] Start Part 1 (without index)
- [ ] Complete Part 1 walkthrough
- [ ] Create indexes
- [ ] Start Part 2 (with index)
- [ ] Complete Part 2 walkthrough
- [ ] Show side-by-side comparison
- [ ] Q&A and experiments

## 📖 Additional Resources

- **PostgreSQL EXPLAIN Documentation**: https://www.postgresql.org/docs/current/using-explain.html
- **Cost Parameters**: https://www.postgresql.org/docs/current/runtime-config-query.html
- **Index Types**: https://www.postgresql.org/docs/current/indexes-types.html
- **Query Tuning**: https://wiki.postgresql.org/wiki/Performance_Optimization

---

**Good luck with your presentation!** 🎓

This demo really shows the power of PostgreSQL's query optimizer and the dramatic impact of proper indexing. Your students will love seeing the ~99% cost reduction in real-time!
