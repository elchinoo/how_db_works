╔══════════════════════════════════════════════════════════════════════════════╗
║                                                                              ║
║     VISUAL COMPARISON: THREE INDEX STRATEGIES                                ║
║     Query: SELECT ... WHERE nome LIKE 'Tiago%' AND status = 'ativo'         ║
║            ORDER BY created_at DESC LIMIT 10                                 ║
║                                                                              ║
╚══════════════════════════════════════════════════════════════════════════════╝

═══════════════════════════════════════════════════════════════════════════════
PART 1: NO INDEXES - THE BASELINE
═══════════════════════════════════════════════════════════════════════════════

Available Indexes:
  • demo_pessoas_pkey (id) PRIMARY KEY

Query Execution Plan:
┌─────────────────────────────────────────────────────────────────────┐
│ Limit  (cost=145.67..145.69 rows=10 width=86)                      │
│   Output: id, nome, email                                           │
│   └─► Sort  (cost=125.45..128.67 rows=1289 width=86)              │
│         Output: id, nome, email, created_at                         │
│         Sort Key: created_at DESC                                   │
│         Sort Method: quicksort  Memory: 125kB                       │
│         └─► Seq Scan on demo_pessoas                               │
│               Output: id, nome, email, status, created_at           │
│               Filter: (nome ~~ 'Tiago%') AND (status = 'ativo')    │
│               Rows Removed by Filter: 850                           │
│               Buffers: shared hit=50                                │
└─────────────────────────────────────────────────────────────────────┘

Execution Flow:
   ┌─────────────┐
   │ Full Table  │  Read ALL rows from disk/buffer
   │    Scan     │  Apply filters during scan
   │  (1000 rows)│  Keep ~150 matching rows
   └──────┬──────┘
          │
   ┌──────▼──────┐
   │    Sort     │  Sort all 150 rows by created_at DESC
   │ (150 rows)  │  Uses memory or temp disk
   └──────┬──────┘
          │
   ┌──────▼──────┐
   │   Limit     │  Take first 10 after sort
   │  (10 rows)  │
   └─────────────┘

Performance Metrics:
  Startup Cost:    125.45  ← Cost before first row
  Total Cost:      145.67  ← Cost for all rows
  Rows Scanned:    1000    ← Had to check every row
  Rows Filtered:   850     ← Threw away most rows
  Rows Sorted:     150     ← All matching rows must be sorted
  Rows Returned:   10      ← Final result
  Buffers:         50      ← Pages read from buffer cache
  Planning Time:   0.234 ms
  Execution Time:  8.567 ms

Problems:
  ❌ Must scan entire table
  ❌ Most rows don't match filters
  ❌ Must sort all matching rows
  ❌ Can't use LIMIT to stop early
  ❌ High I/O cost

Why This Plan?
  "I have no index to help with nome or status.
   The table isn't huge, so I'll just scan it.
   I must sort because no index provides created_at ordering.
   This is honest work, but not optimal."
   
                                    — PostgreSQL Query Planner

═══════════════════════════════════════════════════════════════════════════════
PART 2: INDEX ON NOME - "WHY DIDN'T IT USE MY INDEX?"
═══════════════════════════════════════════════════════════════════════════════

Available Indexes:
  • demo_pessoas_pkey (id) PRIMARY KEY
  • idx_demo_pessoas_nome (nome) ← NEW!

Query Execution Plan (Option A - Still Seq Scan):
┌─────────────────────────────────────────────────────────────────────┐
│ Limit  (cost=145.67..145.69 rows=10 width=86)                      │
│   └─► Sort  (cost=125.45..128.67 rows=1289 width=86)              │
│         Sort Key: created_at DESC                                   │
│         └─► Seq Scan on demo_pessoas                               │
│               Filter: (nome ~~ 'Tiago%') AND (status = 'ativo')    │
└─────────────────────────────────────────────────────────────────────┘

Query Execution Plan (Option B - Uses Index):
┌─────────────────────────────────────────────────────────────────────┐
│ Limit  (cost=85.23..85.25 rows=10 width=86)                        │
│   Output: id, nome, email                                           │
│   └─► Sort  (cost=75.42..78.67 rows=150 width=86)                 │
│         Output: id, nome, email, created_at                         │
│         Sort Key: created_at DESC                                   │
│         Sort Method: quicksort  Memory: 45kB                        │
│         └─► Index Scan using idx_demo_pessoas_nome                 │
│               Output: id, nome, email, status, created_at           │
│               Index Cond: (nome ~~ 'Tiago%')                        │
│               Filter: (status = 'ativo')                            │
│               Rows Removed by Filter: 20                            │
│               Buffers: shared hit=45                                │
└─────────────────────────────────────────────────────────────────────┘

Execution Flow (Option B):
   ┌──────────────┐
   │ Index Scan   │  Use index to find nome LIKE 'Tiago%'
   │  on 'nome'   │  Still need to filter by status
   │  (~170 rows) │  Fewer rows than seq scan!
   └──────┬───────┘
          │
   ┌──────▼───────┐
   │    Sort      │  Still must sort by created_at
   │  (150 rows)  │  Index doesn't help with ordering
   └──────┬───────┘
          │
   ┌──────▼───────┐
   │   Limit      │  Take first 10 after sort
   │  (10 rows)   │
   └──────────────┘

Performance Metrics (Option B):
  Startup Cost:    75.42   ← Better than Part 1!
  Total Cost:      85.23   ← ~42% improvement
  Rows Scanned:    170     ← Much fewer (index helped!)
  Rows Filtered:   20      ← But still filtering status
  Rows Sorted:     150     ← Still sorting all matches
  Rows Returned:   10
  Buffers:         45      ← Less I/O
  Planning Time:   0.345 ms
  Execution Time:  5.234 ms  ← Faster!

Comparison with Part 1:
  Cost:        145.67 → 85.23  (42% reduction)
  Rows Read:   1000 → 170      (83% reduction)
  Time:        8.567 → 5.234   (39% faster)

Problems Still Exist:
  ⚠️  Still must sort all matching rows
  ⚠️  Index ordered by nome, not created_at
  ⚠️  Filter on status still applied row-by-row
  ⚠️  Can't leverage LIMIT for early termination
  ✅  Better than Part 1, but not optimal

Why This Plan?
  "I have an index on nome, which helps me find 'Tiago%' faster.
   But I still need to check status on each row.
   And the index doesn't help with ORDER BY created_at.
   So I still need to sort. Better than nothing, but not great."
   
                                    — PostgreSQL Query Planner

Teaching Moment: 🎓
  "See? We ADDED AN INDEX, but PostgreSQL still isn't happy!
   This is the classic DBA experience:
     'I created an index... why is it still slow?'
   
   The answer: We need the RIGHT index, not just ANY index!"

═══════════════════════════════════════════════════════════════════════════════
PART 3: PERFECT COMPOSITE INDEX
═══════════════════════════════════════════════════════════════════════════════

Available Indexes:
  • demo_pessoas_pkey (id) PRIMARY KEY
  • idx_demo_pessoas_nome (nome)
  • idx_demo_pessoas_status_nome_createdat (status, nome text_pattern_ops, created_at DESC) ← PERFECT!

Query Execution Plan:
┌─────────────────────────────────────────────────────────────────────┐
│ Limit  (cost=0.29..5.67 rows=10 width=86)                          │
│   Output: id, nome, email                                           │
│   └─► Index Scan using idx_demo_pessoas_status_nome_createdat      │
│         Output: id, nome, email                                     │
│         Index Cond: (status = 'ativo') AND (nome ~~ 'Tiago%')      │
│         Rows Removed by Index Filter: 0                             │
│         Buffers: shared hit=3                                       │
└─────────────────────────────────────────────────────────────────────┘

Execution Flow:
   ┌─────────────────┐
   │  Index Scan     │  Navigate directly to status='ativo'
   │                 │  Then filter nome LIKE 'Tiago%'
   │  1. status=     │  Already ordered by created_at DESC
   │  2. nome LIKE   │  Stop after finding 10 rows! ⚡
   │  3. ordered     │
   │  4. LIMIT       │
   │                 │
   │  (10 rows)      │  Read only what we need!
   └─────────────────┘
           │
   ┌───────▼─────────┐
   │     Result      │  10 rows, perfectly ordered
   │   (10 rows)     │  No sort needed!
   └─────────────────┘

Performance Metrics:
  Startup Cost:    0.29    ← Almost nothing!
  Total Cost:      5.67    ← 96% better than Part 1!
  Rows Scanned:    10      ← Only what we need!
  Rows Filtered:   0       ← Index does all filtering
  Rows Sorted:     0       ← NO SORT NEEDED! 🎉
  Rows Returned:   10
  Buffers:         3       ← Minimal I/O!
  Planning Time:   0.456 ms
  Execution Time:  0.123 ms  ← 70x faster than Part 1!

Comparison with Part 1 and Part 2:
                    Part 1      Part 2      Part 3      Improvement
  Total Cost:       145.67      85.23       5.67        96% faster
  Rows Read:        1000        170         10          99% fewer
  Buffers:          50          45          3           94% less I/O
  Has Sort:         YES         YES         NO          🎉
  Execution:        8.567ms     5.234ms     0.123ms     70x faster

Index Structure:
┌────────────────────────────────────────────────────────────────────┐
│  Composite Index: (status, nome text_pattern_ops, created_at DESC) │
├────────────────────────────────────────────────────────────────────┤
│                                                                     │
│  status      nome              created_at                           │
│  ═══════     ═══════════       ══════════════                       │
│  'ativo'  →  'Tiago Silva'  →  2024-11-01 ↓  ────┐                │
│  'ativo'  →  'Tiago Costa'  →  2024-10-28 ↓  ────┤  First 10      │
│  'ativo'  →  'Tiago Souza'  →  2024-10-25 ↓  ────┤  matching      │
│  'ativo'  →  'Tiago...'     →  2024-10-... ↓ ────┤  rows          │
│   ...          ...              ...              ─┘  Stop here! ⚡  │
│  'ativo'  →  'Maria...'     →  ...                                 │
│  'inativo'→  ...            →  ...                                 │
│                                                                     │
│  ↑           ↑                  ↑                                   │
│  │           │                  │                                   │
│  │           │                  └─ Matches ORDER BY DESC           │
│  │           └──────────────────── Supports LIKE 'Tiago%'          │
│  └──────────────────────────────── Equality filter first           │
└────────────────────────────────────────────────────────────────────┘

Why This Index is Perfect:
  1️⃣  status first (equality filter)
      • Jump directly to status='ativo' section
      • Skip all 'inativo' rows entirely
      • Btree perfect for equality

  2️⃣  nome text_pattern_ops second (prefix search)
      • Within 'ativo' section, find 'Tiago%'
      • text_pattern_ops optimized for LIKE 'prefix%'
      • Regular btree would work but less efficiently

  3️⃣  created_at DESC third (ordering)
      • Index naturally sorted this way
      • Matches ORDER BY exactly
      • NO SORT OPERATION NEEDED!

  4️⃣  LIMIT 10 works perfectly
      • Index walked in correct order
      • Can stop after finding 10 matches
      • Early termination = huge win!

Why This Plan?
  "Excellent! I have idx_demo_pessoas_status_nome_createdat.
   
   First, I'll navigate to status='ativo' in the index.
   Then check for nome LIKE 'Tiago%' within that section.
   The index is already sorted by created_at DESC.
   I'll walk the index and stop after 10 rows.
   
   No table scan. No sort. Minimal I/O. Perfect!"
   
                                    — PostgreSQL Query Planner

═══════════════════════════════════════════════════════════════════════════════
SIDE-BY-SIDE COMPARISON
═══════════════════════════════════════════════════════════════════════════════

┌─────────────────────┬──────────────┬──────────────┬──────────────┐
│ Metric              │ Part 1       │ Part 2       │ Part 3       │
│                     │ (No Index)   │ (nome Index) │ (Composite)  │
├─────────────────────┼──────────────┼──────────────┼──────────────┤
│ Plan                │ Limit        │ Limit        │ Limit        │
│                     │  → Sort      │  → Sort      │  → IndexScan │
│                     │    → SeqScan │    → IdxScan │              │
├─────────────────────┼──────────────┼──────────────┼──────────────┤
│ Startup Cost        │ 125.45       │ 75.42        │ 0.29         │
│ Total Cost          │ 145.67       │ 85.23        │ 5.67         │
│ Cost Reduction      │ baseline     │ 42%          │ 96%          │
├─────────────────────┼──────────────┼──────────────┼──────────────┤
│ Rows Scanned        │ 1000         │ 170          │ 10           │
│ Rows Filtered       │ 850          │ 20           │ 0            │
│ Rows Sorted         │ 150          │ 150          │ 0            │
│ Rows Returned       │ 10           │ 10           │ 10           │
├─────────────────────┼──────────────┼──────────────┼──────────────┤
│ Sort Operation?     │ YES ❌       │ YES ⚠️       │ NO ✅        │
│ Early Termination?  │ NO ❌        │ NO ⚠️        │ YES ✅       │
├─────────────────────┼──────────────┼──────────────┼──────────────┤
│ Buffers (pages)     │ 50           │ 45           │ 3            │
│ Planning Time       │ 0.234 ms     │ 0.345 ms     │ 0.456 ms     │
│ Execution Time      │ 8.567 ms     │ 5.234 ms     │ 0.123 ms     │
├─────────────────────┼──────────────┼──────────────┼──────────────┤
│ Speed vs Part 1     │ 1x           │ 1.6x faster  │ 70x faster   │
└─────────────────────┴──────────────┴──────────────┴──────────────┘

Visual Cost Comparison:
  Part 1: ██████████████████████████████████████████ 145.67
  Part 2: ████████████████████                       85.23
  Part 3: █                                          5.67

═══════════════════════════════════════════════════════════════════════════════
THE "AHA!" MOMENT VISUALIZATION
═══════════════════════════════════════════════════════════════════════════════

Before (Part 1 & 2):
  ┌───────────────────────────────────────────────┐
  │ "I need to find Tiago rows with status=ativo" │
  │ "then sort by date and take 10"               │
  └───────────────────────────────────────────────┘
          │
          ▼
  ┌───────────────────────────────────────────────┐
  │  Read table (or partial via nome index)       │
  │  Filter for nome AND status                   │
  │  Collect ~150 matching rows                   │
  │  Sort all 150 by created_at DESC              │
  │  Take first 10                                │
  └───────────────────────────────────────────────┘
      Much work! Many steps! Sorting required!

After (Part 3):
  ┌───────────────────────────────────────────────┐
  │ "I need Tiago rows with status=ativo"         │
  │ "sorted by date DESC, limited to 10"          │
  └───────────────────────────────────────────────┘
          │
          ▼
  ┌───────────────────────────────────────────────┐
  │  Walk composite index:                        │
  │    1. Jump to status='ativo' ──────┐          │
  │    2. Scan for 'Tiago%' ───────────┤          │
  │    3. Already ordered by date DESC │          │
  │    4. Count 1... 2... 3... 10 ─────┘          │
  │    5. STOP! ⚡                                 │
  └───────────────────────────────────────────────┘
      Direct! Minimal work! No sorting! Perfect!

═══════════════════════════════════════════════════════════════════════════════
KEY TEACHING POINTS
═══════════════════════════════════════════════════════════════════════════════

1. INDEX DESIGN IS CRUCIAL
   ❌ "I'll just create indexes on all WHERE columns"
   ✅ "I'll design composite indexes matching my query patterns"

2. COLUMN ORDER IN COMPOSITE INDEXES MATTERS
   • Most selective (equality) filters first
   • Then range/pattern filters
   • Then ordering columns
   • Wrong order = useless index!

3. OPERATOR CLASSES MATTER
   • text_pattern_ops for LIKE 'prefix%'
   • Default btree for other comparisons
   • Choose based on access patterns

4. ORDER BY + INDEX = MAGIC
   • Index sorted same direction as ORDER BY
   • Eliminates expensive sort operation
   • With LIMIT, enables early termination
   • Can turn O(N log N) into O(LIMIT)!

5. THE PLANNER KNOWS BEST
   • Evaluates all possible plans
   • Chooses based on cost estimates
   • Trust it (usually!)
   • But sometimes need to guide with better indexes

═══════════════════════════════════════════════════════════════════════════════
QUESTIONS FOR STUDENTS
═══════════════════════════════════════════════════════════════════════════════

Q1: "In Part 2, why does PostgreSQL still sort after using the index?"
A1: "The index is ordered by 'nome', not by 'created_at'.
     We need rows sorted by created_at DESC, so sort is unavoidable."

Q2: "Why is 'status' first in the composite index, not 'nome'?"
A2: "status = 'ativo' is an equality filter with high selectivity.
     It eliminates ~50% of rows immediately.
     Starting with nome would require checking status on more rows."

Q3: "What if our query was ORDER BY created_at ASC instead of DESC?"
A3: "Our index wouldn't help! It's sorted DESC.
     We'd either need a new index with created_at ASC,
     or PostgreSQL would sort, losing the optimization."

Q4: "Could we make this even faster with an Index-Only Scan?"
A4: "Yes! Add INCLUDE (id, email) to the index:
     CREATE INDEX ... (status, nome text_pattern_ops, created_at DESC)
         INCLUDE (id, email);
     Then PostgreSQL doesn't need to touch the table at all!"

Q5: "When would Part 1's seq scan actually be the best choice?"
A5: "On very small tables (few pages), seq scan is cheaper than index overhead.
     Or if the query needs most/all rows anyway, seq scan is more efficient."

═══════════════════════════════════════════════════════════════════════════════
