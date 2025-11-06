# PostgreSQL Query Path - Quick Cheat Sheet

## 🚀 Setup Sequence
```bash
# 1. Build PostgreSQL (if not done)
./runbook.sh

# 2. Start PostgreSQL
./build/bin/pg_ctl -D pgdata start

# 3. Terminal 1: Connect psql
./build/bin/psql -d postgres

# 4. Terminal 2: Run debug script
./debug.sh
# Enter PID when prompted

# 5. In psql (Terminal 1): Execute query
SELECT 1;
```

## 📊 The 8 Stages (Quick Reference)

| # | Stage | Key Function | Purpose |
|---|-------|--------------|---------|
| 1 | **Connection** | `exec_simple_query()` | Receive SQL from client |
| 2 | **Parsing** | `pg_parse_query()` | SQL → Parse Tree |
| 3 | **Analysis** | `parse_analyze()` | Parse Tree → Query Tree |
| 3b | **Rewrite** | `QueryRewrite()` | Apply rules/views |
| 4 | **Planning** | `standard_planner()` | Query Tree → Plan Tree |
| 5 | **Portal** | `PortalStart()` | Initialize execution |
| 6 | **Execution** | `ExecutorRun()` | Execute plan, get results |
| 7 | **Formatting** | `printtup()` | Format & send to client |
| 8 | **Cleanup** | `ExecutorFinish/End()` | Free resources |

## 🔍 Key Breakpoints

```lldb
# Entry point
br set -n exec_simple_query

# Parser
br set -n pg_parse_query
br set -n raw_parser

# Analyzer
br set -n parse_analyze_fixedparams
br set -n transformStmt

# Rewriter
br set -n QueryRewrite

# Planner
br set -n pg_plan_queries
br set -n standard_planner
br set -n subquery_planner

# Executor
br set -n PortalStart
br set -n ExecutorRun
br set -n ExecutePlan
br set -n ExecResult

# Output
br set -n printtup

# Cleanup
br set -n ExecutorFinish
br set -n ExecutorEnd
```

## 💡 Essential LLDB Commands

```lldb
# Navigation
cont                    # Continue execution
next                    # Next line (step over)
step                    # Step into function
finish                  # Run until function returns
bt                      # Show call stack
up / down               # Move up/down stack frames

# Inspection
p variable_name         # Print variable
p *pointer              # Dereference pointer
frame info              # Current frame details
frame variable          # Show all local variables
source list             # Show source code

# PostgreSQL-specific
p query_string                              # Show SQL
p (char*)nodeToString((Node*)parse_tree)   # Print parse tree
p (char*)nodeToString((Node*)query)        # Print query tree
p (char*)nodeToString((Node*)plan)         # Print plan

# Breakpoints
br list                 # List all breakpoints
br delete <N>          # Delete breakpoint N
br disable <N>         # Disable breakpoint N
br enable <N>          # Enable breakpoint N

# Exit
quit                   # Exit LLDB (detach from process)
```

## 🎯 Important Variables at Each Stage

### Stage 1: exec_simple_query
- `query_string` - The SQL text
- `parsetree_list` - Result of parsing

### Stage 2: pg_parse_query
- `query_string` - Input SQL
- `raw_parsetree_list` - Output parse trees

### Stage 3: Analysis/Rewrite
- `parsetree` - Input RawStmt
- `query` - Output Query node
- `querytree_list` - After rewrite

### Stage 4: Planning
- `parse` - Input Query
- `result` - Output PlannedStmt
- `root->parse` - PlannerInfo has original query

### Stage 5: Portal
- `portal` - Portal structure
- `portal->sourceText` - Original SQL

### Stage 6: Execution
- `queryDesc` - Query descriptor
- `estate` - Executor state
- `planstate` - Plan state tree
- `slot` - Tuple slot (result)

### Stage 7: Output
- `slot` - Tuple being formatted
- `self` - Destination info

## 🔧 Useful SQL for Demo

```sql
-- Basic
SELECT 1;

-- With expression
SELECT 1 + 1 AS result;

-- With function
SELECT now();

-- Simple table query (if you created tables)
SELECT * FROM pg_class LIMIT 1;

-- Show the plan without debugging
EXPLAIN SELECT 1;
EXPLAIN (VERBOSE) SELECT 1;
EXPLAIN (ANALYZE, BUFFERS) SELECT 1;

-- Enable statistics logging
SET log_parser_stats = on;
SET log_planner_stats = on;
SET log_executor_stats = on;
SELECT 1;  -- Check logs for timing

-- Show configuration
SHOW log_statement;
SHOW log_min_duration_statement;
```

## 📁 Key Source Files

```
src/backend/
├── tcop/
│   ├── postgres.c          # exec_simple_query()
│   └── pquery.c            # Portal functions
├── parser/
│   ├── parser.c            # pg_parse_query()
│   ├── analyze.c           # parse_analyze()
│   └── gram.y              # SQL grammar
├── rewrite/
│   └── rewriteHandler.c    # QueryRewrite()
├── optimizer/
│   ├── plan/planner.c      # standard_planner()
│   └── path/costsize.c     # Cost estimation
└── executor/
    ├── execMain.c          # ExecutorRun()
    ├── execProcnode.c      # Node dispatcher
    └── nodeResult.c        # Result node (for SELECT 1)
```

## 🎨 Visual Representations

### Data Structure Evolution
```
"SELECT 1"
    ↓ Parser
RawStmt → SelectStmt
    ↓ Analyzer
Query (commandType=SELECT)
    ↓ Planner
PlannedStmt → Result (planTree)
    ↓ Executor
TupleTableSlot (value=1)
    ↓ Output
Protocol message → Client
```

### Memory Context Hierarchy
```
TopMemoryContext
└── MessageContext
    └── PortalContext
        └── ExecutorState
            └── Per-tuple context
```

## 🎓 Key Concepts to Explain

1. **Three Trees**: Parse → Query → Plan
2. **Why Analysis?**: Type checking, name resolution
3. **Why Rewrite?**: Views, rules, RLS
4. **Why Optimize?**: Cost-based plan selection
5. **Result Node**: Simplest node, no table access
6. **Portal**: Execution context (like a cursor)
7. **Tuple Slot**: Row holder in executor
8. **Protocol**: Binary format for efficiency

## ⚡ Quick Demo Script

```bash
# Minimal demo (5 minutes)
1. Show process: ps aux | grep postgres
2. Attach LLDB: lldb -p <PID>
3. Break at entry: br set -n exec_simple_query
4. Continue: cont
5. Run query: SELECT 1;
6. Show stack: bt
7. Show query: p query_string
8. Continue: cont

# Full demo (30 minutes)
Run: ./debug.sh
Follow the stages
Show key variables at each breakpoint
```

## 🐛 Quick Troubleshooting

| Problem | Solution |
|---------|----------|
| LLDB won't attach | Try `sudo lldb -p <PID>` |
| Breakpoint skipped | Check function name: `br list` |
| Can't see variables | Recompile with `-O0 -g3` |
| Query hangs | Press Ctrl+C, type `cont` |
| Lost in code | Type `bt` to see where you are |
| Symbols missing | Check: `dwarfdump build/bin/postgres \| head` |

## 📝 Presentation Checklist

- [ ] PostgreSQL compiled with debug symbols
- [ ] PostgreSQL server running
- [ ] psql connected in one terminal
- [ ] Script ready to run
- [ ] Backup slides/screenshots ready
- [ ] Whiteboard markers for drawing
- [ ] Practiced once before presenting
- [ ] Have example queries ready
- [ ] Know the 8 stages by heart

## 🎬 Timing Guide (60 min presentation)

- Introduction (5 min)
- Setup & attach debugger (5 min)
- Stage 1-2: Connection & Parsing (10 min)
- Stage 3: Analysis & Rewrite (10 min)
- Stage 4: Planning (15 min) ← Most complex
- Stage 5-8: Execution & Cleanup (10 min)
- Q&A and experiments (5 min)

---

**Pro Tip**: Keep this sheet visible during your presentation!
