# PostgreSQL v17 Query Execution Path - Visual Guide

## 🎯 Overview
This guide accompanies the `debug.sh` script for tracing the complete path of a query through PostgreSQL v17.

## 📊 Complete Query Execution Flow

```
┌─────────────────────────────────────────────────────────────────┐
│                    CLIENT APPLICATION                           │
│                   (psql, app, etc.)                             │
└────────────────────────┬────────────────────────────────────────┘
                         │ SQL Query: "SELECT 1"
                         ▼
┌─────────────────────────────────────────────────────────────────┐
│  STAGE 1: CONNECTION & QUERY RECEPTION                          │
│  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━  │
│  • PostgresMain() - Main backend loop                           │
│  • exec_simple_query() - Entry point for simple queries         │
│  • Receives raw SQL string from client                          │
│                                                                  │
│  Key Variables:                                                  │
│  - query_string: char* (the SQL text)                           │
│  - protocol: Simple Query Protocol                              │
└────────────────────────┬────────────────────────────────────────┘
                         ▼
┌─────────────────────────────────────────────────────────────────┐
│  STAGE 2: PARSING (SQL Text → Parse Tree)                       │
│  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━  │
│  • pg_parse_query() - Main entry point                          │
│  • raw_parser() - Calls Bison-generated parser                  │
│  • gram.y (grammar file) - Defines SQL syntax                   │
│                                                                  │
│  Input:  "SELECT 1"                                             │
│  Output: List of RawStmt nodes (Abstract Syntax Tree)           │
│                                                                  │
│  Parse Tree Structure for "SELECT 1":                           │
│  {RAWSTMT                                                        │
│    :stmt {SELECTSTMT                                            │
│      :targetList ({RESTARGET                                    │
│        :val {A_CONST :val 1}})                                  │
│      :fromClause <>                                             │
│      :whereClause <>}}                                          │
└────────────────────────┬────────────────────────────────────────┘
                         ▼
┌─────────────────────────────────────────────────────────────────┐
│  STAGE 3: ANALYSIS & REWRITE (Parse Tree → Query Tree)          │
│  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━  │
│                                                                  │
│  PART A: Semantic Analysis                                      │
│  • parse_analyze_fixedparams() - Main entry                     │
│  • transformStmt() - Transform parse tree                       │
│  • Semantic checks:                                             │
│    - Type checking                                              │
│    - Name resolution                                            │
│    - Permission checking                                        │
│                                                                  │
│  Query Tree Structure:                                          │
│  {QUERY                                                          │
│    :commandType CMD_SELECT                                      │
│    :targetList ({TARGETENTRY                                    │
│      :expr {CONST :consttype 23 :constvalue 1}})               │
│    :rtable <>  (no tables for SELECT 1)                        │
│    :jointree {FROMEXPR :fromlist <>}}                          │
│                                                                  │
│  PART B: Query Rewriting                                        │
│  • QueryRewrite() - Apply rewrite rules                         │
│  • Handles:                                                     │
│    - View expansion                                             │
│    - Rule system                                                │
│    - RLS (Row Level Security)                                   │
│                                                                  │
│  For "SELECT 1": No rewrite rules apply                         │
└────────────────────────┬────────────────────────────────────────┘
                         ▼
┌─────────────────────────────────────────────────────────────────┐
│  STAGE 4: PLANNING (Query Tree → Execution Plan)                │
│  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━  │
│  • pg_plan_queries() - Plan multiple queries                    │
│  • planner() - Main planning entry                              │
│  • standard_planner() - Cost-based optimizer                    │
│                                                                  │
│  Optimizer Phases:                                              │
│  1. Preprocessing                                               │
│     - Pull up subqueries                                        │
│     - Flatten UNION/INTERSECT                                   │
│     - Simplify expressions                                      │
│                                                                  │
│  2. Path Generation (subquery_planner)                          │
│     - Generate possible access paths                            │
│     - For "SELECT 1": Result path (no table scan)              │
│                                                                  │
│  3. Cost Estimation                                             │
│     - startup_cost: Cost to get first row                       │
│     - total_cost: Cost to get all rows                          │
│     - plan_rows: Expected number of rows                        │
│                                                                  │
│  4. Plan Selection                                              │
│     - Choose cheapest path                                      │
│     - create_plan() builds the plan tree                        │
│                                                                  │
│  Execution Plan for "SELECT 1":                                 │
│  {RESULT                                                         │
│    :startup_cost 0.00                                           │
│    :total_cost 0.01                                             │
│    :plan_rows 1                                                 │
│    :targetlist ({TARGETENTRY :expr {CONST :val 1}})}          │
│                                                                  │
│  Why Result Node?                                               │
│  - No table access needed                                       │
│  - Just evaluates constant expression                           │
│  - Most efficient plan                                          │
└────────────────────────┬────────────────────────────────────────┘
                         ▼
┌─────────────────────────────────────────────────────────────────┐
│  STAGE 5: PORTAL CREATION                                        │
│  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━  │
│  • CreatePortal() - Create execution context                    │
│  • PortalDefineQuery() - Associate query with portal            │
│  • PortalStart() - Initialize executor state                    │
│  • CreateExecutorState() - Allocate executor memory             │
│                                                                  │
│  Portal Structure:                                              │
│  - name: "" (unnamed portal)                                    │
│  - sourceText: "SELECT 1"                                       │
│  - stmts: List of PlannedStmt                                   │
│  - strategy: PORTAL_ONE_SELECT                                  │
│  - queryDesc: Query descriptor for executor                     │
│                                                                  │
│  Memory Context Hierarchy:                                      │
│  TopMemoryContext                                               │
│    └── PortalContext                                            │
│         └── ExecutorState                                       │
└────────────────────────┬────────────────────────────────────────┘
                         ▼
┌─────────────────────────────────────────────────────────────────┐
│  STAGE 6: EXECUTION (Running the Plan)                          │
│  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━  │
│  • ExecutorRun() - Main executor entry                          │
│  • ExecutePlan() - Execution loop                               │
│  • ExecProcNode() - Process plan nodes                          │
│                                                                  │
│  For "SELECT 1" (Result Node):                                  │
│  • ExecResult() - Execute Result node                           │
│    - Evaluates constant expression: 1                           │
│    - Creates TupleTableSlot                                     │
│    - Stores value: Datum with value 1                           │
│                                                                  │
│  Tuple Format:                                                  │
│  ┌──────────────────────┐                                      │
│  │ TupleTableSlot       │                                       │
│  ├──────────────────────┤                                      │
│  │ tts_values[0] = 1    │  ← Our constant                      │
│  │ tts_isnull[0] = false│                                       │
│  └──────────────────────┘                                      │
│                                                                  │
│  Execution Flow:                                                │
│  1. Initialize node (ExecInitResult)                            │
│  2. Fetch tuple (ExecProcNode → ExecResult)                     │
│  3. Evaluate target list expression                             │
│  4. Return tuple slot                                           │
│  5. Mark as done (no more tuples)                               │
└────────────────────────┬────────────────────────────────────────┘
                         ▼
┌─────────────────────────────────────────────────────────────────┐
│  STAGE 7: RESULT FORMATTING (Sending to Client)                 │
│  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━  │
│  • printtup_startup() - Initialize output                       │
│  • printtup() - Format and send each tuple                      │
│  • pq_beginmessage() - Start protocol message                   │
│  • pq_sendint() - Send integer value                            │
│  • pq_endmessage() - Finish message                             │
│  • pq_flush() - Flush to socket                                 │
│                                                                  │
│  PostgreSQL Protocol Format:                                    │
│  ┌─────────────────────────────────────┐                       │
│  │ 'D' - DataRow message               │                       │
│  ├─────────────────────────────────────┤                       │
│  │ Length: 4 bytes                     │                       │
│  │ Column count: 1                     │                       │
│  │ Column 0 length: 1                  │                       │
│  │ Column 0 data: '1'                  │                       │
│  └─────────────────────────────────────┘                       │
│                                                                  │
│  What the client sees:                                          │
│   ?column?                                                      │
│  ──────────                                                     │
│          1                                                      │
└────────────────────────┬────────────────────────────────────────┘
                         ▼
┌─────────────────────────────────────────────────────────────────┐
│  STAGE 8: CLEANUP                                               │
│  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━  │
│  • ExecutorFinish() - Finish execution                          │
│    - Flush any pending data                                     │
│    - Process AFTER triggers (if any)                            │
│                                                                  │
│  • ExecutorEnd() - Cleanup executor state                       │
│    - Free executor memory                                       │
│    - Close relations                                            │
│    - Release resources                                          │
│                                                                  │
│  • PortalDrop() - Remove portal                                 │
│    - Free portal memory                                         │
│    - Clean up query descriptor                                  │
│                                                                  │
│  • FreeQueryDesc() - Free query descriptor                      │
│                                                                  │
│  Memory is reclaimed, ready for next query!                     │
└────────────────────────┬────────────────────────────────────────┘
                         ▼
┌─────────────────────────────────────────────────────────────────┐
│                    BACK TO CLIENT                               │
│             (Ready for next command)                            │
└─────────────────────────────────────────────────────────────────┘
```

## 🔑 Key Files to Know

### Parser & Grammar
- `src/backend/parser/parser.c` - Main parser entry point
- `src/backend/parser/gram.y` - Bison grammar (SQL syntax rules)
- `src/backend/parser/scan.l` - Flex lexer (tokenization)

### Analyzer
- `src/backend/parser/analyze.c` - Semantic analysis
- `src/backend/parser/parse_target.c` - Target list transformation
- `src/backend/parser/parse_expr.c` - Expression transformation

### Rewriter
- `src/backend/rewrite/rewriteHandler.c` - Query rewrite system

### Planner/Optimizer
- `src/backend/optimizer/plan/planner.c` - Main planner
- `src/backend/optimizer/path/pathnode.c` - Path generation
- `src/backend/optimizer/path/costsize.c` - Cost estimation
- `src/backend/optimizer/plan/createplan.c` - Plan creation

### Executor
- `src/backend/executor/execMain.c` - Executor main loop
- `src/backend/executor/execProcnode.c` - Node dispatcher
- `src/backend/executor/nodeResult.c` - Result node execution
- `src/backend/executor/execExpr.c` - Expression evaluation

### Protocol & Output
- `src/backend/tcop/postgres.c` - Main backend loop
- `src/backend/tcop/pquery.c` - Portal execution
- `src/backend/tcop/dest.c` - Output destination
- `src/backend/libpq/pqformat.c` - Protocol formatting

## 🎓 Teaching Points for Students

### 1. Why So Many Stages?
- **Separation of Concerns**: Each stage has a specific responsibility
- **Optimization Opportunity**: More stages = more places to optimize
- **Extensibility**: Easy to add features at each stage
- **Debugging**: Clear boundaries make debugging easier

### 2. Parse Tree vs Query Tree vs Plan Tree
- **Parse Tree**: Raw syntax structure (what the SQL says)
- **Query Tree**: Semantic structure (what the SQL means)
- **Plan Tree**: Execution structure (how to execute the SQL)

### 3. Why Result Node for "SELECT 1"?
- No table access needed
- Most efficient: just evaluate constant
- Shows optimizer intelligence (doesn't do unnecessary work)

### 4. Cost-Based Optimization
- Even "SELECT 1" goes through the optimizer
- Costs are in arbitrary units (not time)
- startup_cost vs total_cost distinction
- For complex queries: compares many possible plans

### 5. Memory Management
- PostgreSQL uses memory contexts (palloc/pfree)
- Hierarchical cleanup (parent context frees children)
- Portal context lives for query duration
- Prevents memory leaks

### 6. Protocol Messages
- Binary protocol for efficiency
- Message types: 'Q' (Query), 'D' (DataRow), 'C' (Complete)
- Length-prefixed for parsing
- Extensible for new features

## 🧪 Experiment Ideas

### 1. Compare Different Queries
Try these after "SELECT 1":
- `SELECT 1 + 1` - Expression evaluation
- `SELECT * FROM pg_class LIMIT 1` - Table scan
- `SELECT COUNT(*) FROM pg_class` - Aggregation
- `SELECT * FROM pg_class WHERE relname = 'pg_class'` - Index scan

### 2. Watch Plan Changes
- `SET enable_seqscan = off;` - Force different plan choices
- `SET work_mem = '1MB';` - Affect sort/hash operations
- `EXPLAIN (VERBOSE, COSTS) SELECT ...` - See plan without executing

### 3. Track Memory Usage
Add breakpoints in:
- `AllocSetAlloc()` - Memory allocation
- `MemoryContextCreate()` - Context creation
- `MemoryContextDelete()` - Context cleanup

### 4. Examine Data Structures
Use LLDB to print:
```lldb
p *(Query*)query
p *(PlannedStmt*)plannedstmt
p *(EState*)estate
p *(TupleTableSlot*)slot
```

### 5. Time Each Stage
Add timing code or use:
```sql
SET log_parser_stats = on;
SET log_planner_stats = on;
SET log_executor_stats = on;
```

## 📚 Further Reading

- **PostgreSQL Internals** (Suzuki Hironobu)
- **The Internals of PostgreSQL** (http://www.interdb.jp/pg/)
- **PostgreSQL Source Code** (well-commented!)
- **pg_stat_statements** - Query performance analysis
- **auto_explain** - Log plans automatically

## 🎯 Quick Reference Commands

### Starting the Debug Session
```bash
# Terminal 1: Start PostgreSQL
./runbook.sh

# Terminal 2: Connect to PostgreSQL
./build/bin/psql -d postgres

# Terminal 3: Run debug script
./debug.sh
```

### Useful LLDB Commands
```lldb
bt              # Backtrace (call stack)
frame info      # Current frame info
frame variable  # Show local variables
p expr          # Print expression
finish          # Execute until function returns
next            # Step over (next line)
step            # Step into function
cont            # Continue execution
br list         # List breakpoints
br delete       # Delete breakpoints
```

### Useful SQL Commands
```sql
-- Show query plan
EXPLAIN SELECT 1;

-- Show detailed plan
EXPLAIN (ANALYZE, VERBOSE, BUFFERS) SELECT 1;

-- Show execution statistics
SET log_parser_stats = on;
SET log_planner_stats = on;
SET log_executor_stats = on;

-- Check current settings
SHOW all;
```

## 🎬 Presentation Tips

1. **Start Simple**: Begin with "SELECT 1" to show the full path
2. **Build Complexity**: Progress to more complex queries
3. **Visual Aids**: Draw the stage diagram on a whiteboard
4. **Interactive**: Let students suggest queries to trace
5. **Timing**: Budget 45-60 minutes for full walkthrough
6. **Backup Plan**: Have screenshots in case LLDB acts up
7. **Questions**: Pause between stages for questions
8. **Compare**: Show differences with other databases (MySQL, SQLite)

## 🐛 Troubleshooting

### LLDB Won't Attach
- Check SIP (System Integrity Protection) on macOS
- Run with sudo: `sudo lldb -p <PID>`
- Ensure debug symbols: `dwarfdump build/bin/postgres | head`

### Breakpoint Not Hit
- Check function name: `br set -n function_name`
- Try regex: `br set -r ".*exec_simple.*"`
- Verify compilation: `nm build/bin/postgres | grep function_name`

### Query Hangs
- Press Ctrl+C in LLDB
- Type `cont` to continue
- Or `quit` to exit

### Can't See Variables
- Ensure -g3 -O0 flags (check runbook.sh)
- Disable optimization: `CFLAGS='-O0 -g3'`
- Recompile if needed

---

**Good luck with your presentation!** 🎓
